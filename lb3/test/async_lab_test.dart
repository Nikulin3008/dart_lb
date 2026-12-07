import 'dart:async';
import 'dart:isolate';

import 'package:test/test.dart';
import 'package:vacancy_registry/models/recruitment_models.dart';
import 'package:vacancy_registry/repositories/async_repository.dart';
import 'package:vacancy_registry/services/candidate_streams.dart';
import 'package:vacancy_registry/services/heavy_computation.dart';

/// Тестова вакансія з ідентифікатором [id].
Vacancy fixture(String id) => Vacancy(
  id: id,
  company: 'Test',
  position: 'Dev',
  technologyStack: const <String>['Dart'],
  level: const Junior(),
  minSalary: 1,
  maxSalary: 2,
  publishedAt: DateTime(2020),
);

/// Створює вакансію NovaTech через [Vacancy.cached].
Vacancy cachedNova({
  DateTime? publishedAt,
  WorkFormat workFormat = WorkFormat.remote,
  int minSalary = 1800,
}) => Vacancy.cached(
  company: 'NovaTech',
  position: 'Flutter Developer',
  technologyStack: const <String>['Dart', 'Flutter'],
  level: const Middle(),
  minSalary: minSalary,
  maxSalary: 2600,
  publishedAt: publishedAt ?? DateTime(2026, 10),
  workFormat: workFormat,
);

void main() {
  final DateTime now = DateTime(2026, 12, 7);

  group('AsyncRepository', () {
    late AsyncRepository<Vacancy> repository;
    setUp(() {
      repository = AsyncRepository<Vacancy>(delay: Duration.zero);
    });
    test('save та load', () async {
      final Vacancy value = fixture('1');
      await repository.save(value);
      expect(await repository.load('1'), value);
    });
    test('delete', () async {
      await repository.save(fixture('1'));
      await repository.delete('1');
      expect(await repository.load('1'), isNull);
    });
    test('неіснуючий ID повертає null', () async {
      expect(await repository.load('none'), isNull);
    });
    test('getAll повертає всі елементи', () async {
      await repository.save(fixture('1'));
      await repository.save(fixture('2'));
      expect(await repository.getAll(), hasLength(2));
    });
  });
  group('Future та потоки', () {
    test('Future передає помилку', () async {
      expect(() async => Future<void>.error(StateError('x')), throwsStateError);
    });
    test('wait створює ParallelWaitError', () async {
      await expectLater(
        <Future<String>>[
          Future<String>.value('ok'),
          Future<String>.error(StateError('x')),
        ].wait,
        throwsA(isA<ParallelWaitError<Object?, Object?>>()),
      );
    });
    test('watchAll видає події в порядку', () async {
      await expectLater(
        watchAll<int>(<int>[1, 2]),
        emitsInOrder(<Object>[1, 2, emitsDone]),
      );
    });
    test('потік може передати помилку і завершитися', () async {
      final StreamController<int> controller = StreamController<int>();
      final Future<void> expectation = expectLater(
        controller.stream,
        emitsInOrder(<Object>[1, emitsError(isA<StateError>()), emitsDone]),
      );
      controller.add(1);
      controller.addError(StateError('x'));
      await controller.close();
      await expectation;
    });
  });
  test('Isolate.run виконує обчислення', () async {
    expect(await Isolate.run<int>(() => countPrimes(100)), 25);
  });
  test('Isolate.run не змінює глобальну змінну головного ізолята', () async {
    isolateMarker = 0;
    expect(await Isolate.run<int>(() => isolatedPrimeCount(100)), 25);
    expect(isolateMarker, 0);
  });

  group('Vacancy.cached', () {
    setUp(Vacancy.clearCache);

    test('повертає identical екземпляр для тих самих даних', () {
      final Vacancy first = cachedNova();
      final Vacancy second = cachedNova();
      expect(identical(first, second), isTrue);
      expect(Vacancy.cacheSize, 1);
    });
    test('та сама компанія й посада, але інша дата/формат — різні id', () {
      final Vacancy remote = cachedNova();
      final Vacancy hybrid = cachedNova(workFormat: WorkFormat.hybrid);
      final Vacancy later = cachedNova(publishedAt: DateTime(2026, 11));
      expect(<String>{remote.id, hybrid.id, later.id}, hasLength(3));
      expect(Vacancy.cacheSize, 3);
    });
    test('конфліктні дані під тим самим ключем — StateError', () {
      final Vacancy original = cachedNova();
      expect(() => cachedNova(minSalary: 100), throwsStateError);
      expect(identical(cachedNova(), original), isTrue);
    });
    test('cachedFromCsv використовує той самий кеш', () {
      final Vacancy fromCsv = Vacancy.cachedFromCsv(
        'NovaTech,Flutter Developer,Dart|Flutter,Middle,\$1800-\$2600,'
        '2026-10-01,remote',
      );
      expect(identical(fromCsv, cachedNova()), isTrue);
    });
  });

  group('processCsv', () {
    setUp(Vacancy.clearCache);

    test('рахує додані, дублікати й відхилені без тихого перезапису', () {
      final Repository<Vacancy> repo = Repository<Vacancy>();
      final CsvReport report = processCsv(csvRows, repo, now: now);
      expect(report.added, 4);
      expect(report.duplicates, 1);
      expect(report.failed, 3);
      expect(repo.all, hasLength(4));
      expect(repo.where((Vacancy v) => v.company == 'NovaTech'), hasLength(2));
    });
    test('Repository.add не перезаписує існуючий id', () {
      final Repository<Vacancy> repo = Repository<Vacancy>();
      final Vacancy first = fixture('x');
      expect(repo.add(first), isTrue);
      expect(repo.add(fixture('x')), isFalse);
      expect(identical(repo.findById('x'), first), isTrue);
    });
  });

  group('WorkFormat', () {
    test('fromString розпізнає всі три формати', () {
      expect(WorkFormat.fromString('remote'), WorkFormat.remote);
      expect(WorkFormat.fromString(' Office '), WorkFormat.office);
      expect(WorkFormat.fromString('HYBRID'), WorkFormat.hybrid);
      expect(() => WorkFormat.fromString('freelance'), throwsFormatException);
    });
    test('fromCsv зчитує кожен формат із CSV', () {
      for (final WorkFormat format in WorkFormat.values) {
        final Vacancy v = Vacancy.fromCsv(
          'A,Dev,Dart,Junior,\$1-\$2,2026-01-01,${format.name}',
        );
        expect(v.workFormat, format);
        expect(v.id, endsWith('_${format.name}'));
      }
    });
    test('getDescription та isFlexible', () {
      expect(WorkFormat.office.isFlexible, isFalse);
      expect(WorkFormat.remote.isFlexible, isTrue);
      expect(WorkFormat.hybrid.getDescription(), contains('Гібрид'));
    });
  });

  group('CompanyProfile', () {
    test('named обчислює id і проходить validate()', () {
      final CompanyProfile profile = CompanyProfile.named('Pixel Forge');
      expect(profile.id, 'pixel-forge');
      expect(profile.validate(), isEmpty);
      expect(profile.isValid, isTrue);
    });
    test('порожня назва не проходить validate()', () {
      const CompanyProfile profile = CompanyProfile(id: 'x', name: ' ');
      expect(profile.validate(), hasLength(1));
      expect(profile.isValid, isFalse);
    });
    test('owns зв\'язує профіль із вакансіями компанії', () {
      expect(CompanyProfile.named('Test').owns(fixture('1')), isTrue);
      expect(CompanyProfile.named('Other').owns(fixture('1')), isFalse);
    });
    test('зберігається в AsyncRepository', () async {
      final AsyncRepository<CompanyProfile> repo =
          AsyncRepository<CompanyProfile>(delay: Duration.zero);
      await repo.save(CompanyProfile.named('NovaTech'));
      expect((await repo.load('novatech'))?.name, 'NovaTech');
    });
  });

  group('Vacancy.validate', () {
    test('коректна вакансія не має помилок', () {
      expect(fixture('ok').validate(now), isEmpty);
    });
    test('збирає всі порушення', () {
      final Vacancy bad = Vacancy(
        id: 'bad',
        company: '',
        position: 'Dev',
        technologyStack: const <String>[],
        level: const Senior(),
        minSalary: 0,
        maxSalary: -1,
        publishedAt: DateTime(2099),
      );
      expect(bad.validate(now), hasLength(5));
      expect(bad.isValidAt(now), isFalse);
    });
  });

  group('getSalaryMultiplier', () {
    test('коефіцієнти для кожного рівня', () {
      expect(getSalaryMultiplier(const Junior()), 1.0);
      expect(getSalaryMultiplier(const Middle()), 1.5);
      expect(getSalaryMultiplier(const Senior()), 2.5);
    });
    test('salaryScore використовує коефіцієнт рівня', () {
      expect(salaryScore(fixture('1')), 1.5); // (1 + 2) / 2 × 1.0
      expect(salaryScore(cachedNova()), 2200 * 1.5);
    });
  });
}
