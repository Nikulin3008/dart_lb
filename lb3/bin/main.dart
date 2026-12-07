import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:vacancy_registry/models/recruitment_models.dart';
import 'package:vacancy_registry/repositories/async_repository.dart';
import 'package:vacancy_registry/services/candidate_streams.dart';
import 'package:vacancy_registry/services/heavy_computation.dart';

/// Фіксований «поточний» момент для відтворюваної валідації та віку вакансій.
final DateTime referenceNow = DateTime(2026, 12, 7);

/// Створює демонстраційну вакансію з ідентифікатором [id], форматом
/// [workFormat] і рівнем [level].
Vacancy sample(
  String id, {
  WorkFormat workFormat = WorkFormat.remote,
  CandidateLevel level = const Middle(),
}) => Vacancy(
  id: id,
  company: 'NovaTech',
  position: 'Dart Developer',
  technologyStack: const <String>['Dart'],
  level: level,
  minSalary: 1800,
  maxSalary: 2600,
  publishedAt: DateTime(2026),
  workFormat: workFormat,
);

/// Імітує асинхронну операцію тривалістю 500 мс; за [fail] кидає помилку.
Future<void> task(String name, {bool fail = false}) async {
  await Future<void>.delayed(const Duration(milliseconds: 500));
  if (fail) throw StateError('Помилка операції $name');
}

/// Точка входу: модель предметної області + усі кроки ЛР №3.
Future<void> main() async {
  final Repository<Vacancy> registry = demonstrateDomainModel();
  await demonstrateCompanies(registry);
  await demonstrateFutures();
  await demonstrateStreams();
  await demonstrateIsolates();
}

/// Модель ЛР №2 у дії: CSV → кеш → валідація → репозиторій → аналіз.
Repository<Vacancy> demonstrateDomainModel() {
  stdout.writeln('=== Модель предметної області ===');
  Vacancy.clearCache();
  final Repository<Vacancy> registry = Repository<Vacancy>();
  final CsvReport report = processCsv(csvRows, registry, now: referenceNow);
  stdout.writeln(
    'CSV: додано ${report.added}, дублікатів ${report.duplicates}, '
    'відхилено ${report.failed}; у кеші ${Vacancy.cacheSize}',
  );
  for (final String error in report.errors) {
    stdout.writeln('   validate/parse: $error');
  }

  stdout.writeln('--- Аналіз вакансій (getSalaryMultiplier) ---');
  for (final Vacancy vacancy in registry.all) {
    final double multiplier = getSalaryMultiplier(vacancy.level);
    stdout.writeln(
      '${vacancy.id}: ${vacancy.level} ×$multiplier → скоринг '
      '${salaryScore(vacancy).toStringAsFixed(0)} | '
      '${vacancy.publishedAt.daysAgo(referenceNow)} дн. | '
      '${vacancy.workFormat.getDescription()}',
    );
    printSpecialOffers(vacancy);
  }

  stdout.writeln('--- Кеш Vacancy.cached ---');
  final Vacancy first = Vacancy.cached(
    company: 'CloudWay',
    position: 'Backend Developer',
    technologyStack: const <String>['Dart', 'PostgreSQL'],
    level: const Senior(),
    minSalary: 3200,
    maxSalary: 4500,
    publishedAt: DateTime(2026, 9, 28),
    workFormat: WorkFormat.office,
  );
  final Vacancy fromRegistry =
      registry.findById(first.id) ?? (throw StateError('немає ${first.id}'));
  stdout.writeln(
    'Повторний запит повернув той самий екземпляр: '
    '${identical(first, fromRegistry)}; кеш ${Vacancy.cacheSize}',
  );
  try {
    Vacancy.cached(
      company: 'CloudWay',
      position: 'Backend Developer',
      technologyStack: const <String>['Dart'],
      level: const Junior(),
      minSalary: 500,
      maxSalary: 700,
      publishedAt: DateTime(2026, 9, 28),
      workFormat: WorkFormat.office,
    );
  } on StateError catch (error) {
    stdout.writeln('Без тихого перезапису: ${error.message}');
  }

  final List<Vacancy> novaFlutter = registry
      .where((Vacancy v) => v.company == 'NovaTech')
      .toList();
  stdout.writeln(
    'NovaTech/Flutter Developer — окремих вакансій: ${novaFlutter.length} '
    '(${novaFlutter.map((Vacancy v) => v.workFormat.name).join(', ')})',
  );
  for (final WorkFormat format in WorkFormat.values) {
    final int count = registry
        .where((Vacancy v) => v.workFormat == format)
        .length;
    stdout.writeln('Формат ${format.name}: $count');
  }

  final Vacancy v1 = sample('set-1');
  final Vacancy v2 = sample('set-1');
  stdout.writeln(
    'Set з двома рівними за значенням об\'єктами: ${<Vacancy>{v1, v2}.length}',
  );
  return registry;
}

/// [CompanyProfile]: валідація, асинхронне збереження, читання, зв'язок
/// з вакансіями з [registry] та видалення.
Future<void> demonstrateCompanies(Repository<Vacancy> registry) async {
  stdout.writeln('\n=== CompanyProfile + AsyncRepository ===');
  final AsyncRepository<CompanyProfile> companies =
      AsyncRepository<CompanyProfile>(delay: const Duration(milliseconds: 50));
  final List<CompanyProfile> candidates = <CompanyProfile>[
    CompanyProfile.named('NovaTech'),
    CompanyProfile.named('CloudWay'),
    CompanyProfile.named('PixelForge'),
    const CompanyProfile(id: 'ghost', name: '  '),
  ];
  final List<Future<void>> saves = <Future<void>>[];
  for (final CompanyProfile profile in candidates) {
    final List<String> errors = profile.validate();
    if (errors.isEmpty) {
      stdout.writeln('validate(): $profile — OK');
      saves.add(companies.save(profile));
    } else {
      stdout.writeln('validate(): $profile — ${errors.join('; ')}');
    }
  }
  await Future.wait<void>(saves);

  final CompanyProfile? nova = await companies.load(
    CompanyProfile.idFor('NovaTech'),
  );
  stdout.writeln('load(novatech): $nova');
  for (final CompanyProfile profile in await companies.getAll()) {
    final List<Vacancy> owned = registry.where(profile.owns).toList();
    final double total = owned.fold<double>(
      0,
      (double sum, Vacancy v) => sum + salaryScore(v),
    );
    stdout.writeln(
      '${profile.name}: вакансій ${owned.length}, '
      'сумарний скоринг ${total.toStringAsFixed(0)}',
    );
  }
  await companies.delete('pixelforge');
  stdout.writeln(
    'Після delete(pixelforge): ${(await companies.getAll()).length} профілі',
  );
}

/// Future, async/await, Stopwatch, Future.wait, `.wait`, runZonedGuarded.
Future<void> demonstrateFutures() async {
  stdout.writeln('\n=== ЛР №3: Future та async/await ===');
  final AsyncRepository<Vacancy> repository = AsyncRepository<Vacancy>();
  final Vacancy forgotten = sample('forgotten', workFormat: WorkFormat.hybrid);
  stdout.writeln('validate() перед save: ${forgotten.validate(referenceNow)}');
  // ignore: unawaited_futures
  repository.save(forgotten);
  stdout.writeln(
    'Забутий await (синхронне читання): ${repository.containsSynchronously('forgotten') ? 'дані є' : 'даних ще немає'}',
  );
  await Future<void>.delayed(const Duration(milliseconds: 550));
  stdout.writeln(
    'Після очікування: ${repository.containsSynchronously('forgotten') ? 'дані є' : 'даних немає'}',
  );
  final Stopwatch sequential = Stopwatch()..start();
  await task('A');
  await task('B');
  await task('C');
  sequential.stop();
  final Stopwatch concurrent = Stopwatch()..start();
  await Future.wait<void>(<Future<void>>[task('A'), task('B'), task('C')]);
  concurrent.stop();
  stdout.writeln('3 послідовні операції: ${sequential.elapsedMilliseconds} мс');
  stdout.writeln('3 одночасні операції: ${concurrent.elapsedMilliseconds} мс');
  try {
    await Future.wait<void>(<Future<void>>[
      task('ok'),
      task('bad', fail: true),
      task('ok2'),
    ]);
  } catch (error) {
    stdout.writeln('Future.wait перехопив: $error');
  }
  try {
    await <Future<String>>[
      Future<String>.value('успіх'),
      Future<String>.error(StateError('групова помилка')),
      Future<String>.value('ще один успіх'),
    ].wait;
  } on ParallelWaitError<List<String?>, List<AsyncError?>> catch (error) {
    stdout.writeln(
      'ParallelWaitError: values=${error.values}, errors=${error.errors}',
    );
  }
  await runZonedGuarded(
    () async {
      try {
        // ignore: unawaited_futures
        Future<void>.error(StateError('несіймана без await'));
      } catch (_) {
        stdout.writeln('Це не буде виведено');
      }
      await Future<void>.delayed(Duration.zero);
    },
    (Object error, StackTrace stack) =>
        stdout.writeln('Зона перехопила помилку без await: $error'),
  );
}

/// Isolate.run для CPU-задачі та перевірка ізоляції пам'яті.
Future<void> demonstrateIsolates() async {
  stdout.writeln('\n=== ЛР №3: Isolate.run ===');
  const int limit = 1000000;
  final Stopwatch mainWatch = Stopwatch()..start();
  final int mainResult = countPrimes(limit);
  mainWatch.stop();
  isolateMarker = 0;
  final (int isolateResult, int isolateMilliseconds) =
      await Isolate.run<(int, int)>(() => timedIsolatedPrimeCount(limit));
  stdout.writeln(
    'Головний ізолят: $mainResult простих, ${mainWatch.elapsedMilliseconds} мс',
  );
  stdout.writeln(
    'Isolate.run (CPU-обчислення): $isolateResult простих, $isolateMilliseconds мс',
  );
  stdout.writeln(
    'Глобальна змінна після Isolate.run: $isolateMarker (очікується 0)',
  );
}

/// async*, StreamController, cancel, подвійна підписка, broadcast, конвеєр.
Future<void> demonstrateStreams() async {
  stdout.writeln('\n=== ЛР №3: потоки даних ===');
  final List<Vacancy> vacancies = <Vacancy>[
    sample('s1', workFormat: WorkFormat.remote, level: const Junior()),
    sample('s2', workFormat: WorkFormat.office, level: const Middle()),
    sample('s3', workFormat: WorkFormat.hybrid, level: const Senior()),
  ];
  final Stream<Vacancy> lazy = watchAll<Vacancy>(vacancies);
  stdout.writeln('До підписки на watchAll');
  await for (final Vacancy item in lazy) {
    stdout.writeln('watchAll: ${item.id} (${item.workFormat.displayName})');
  }
  final StreamController<VacancyEvent> controller = bufferedEvents();
  controller.add(VacancyEvent('created', vacancies[0]));
  controller.add(VacancyEvent('updated', vacancies[1]));
  controller.add(VacancyEvent('deleted', vacancies[2]));
  final List<String> received = <String>[];
  final StreamSubscription<VacancyEvent> subscription = controller.stream
      .listen((VacancyEvent event) {
        received.add(event.toString());
      });
  await Future<void>.delayed(Duration.zero);
  await subscription.cancel();
  await controller.close();
  stdout.writeln('Буферизовані події: $received');
  try {
    final StreamController<int> failing = StreamController<int>();
    failing.add(1);
    failing.addError(StateError('помилка потоку'));
    unawaited(failing.close());
    await for (final int value in failing.stream) {
      stdout.writeln(value);
    }
  } catch (error) {
    stdout.writeln('await for зупинено: $error');
  }
  final StreamController<int> resilient = StreamController<int>();
  final List<String> continued = <String>[];
  final StreamSubscription<int> resilientSub = resilient.stream.listen(
    (int value) => continued.add('$value'),
    onError: (Object error) => continued.add('error'),
    cancelOnError: false,
  );
  resilient.add(1);
  resilient.addError(StateError('x'));
  resilient.add(2);
  await resilient.close();
  await resilientSub.cancel();
  stdout.writeln('listen продовжив: $continued');
  final StreamController<int> singleController = StreamController<int>();
  final StreamSubscription<int> singleSubscription = singleController.stream
      .listen((_) {});
  try {
    singleController.stream.listen((_) {});
  } on StateError catch (error) {
    stdout.writeln('Помилка подвійної підписки: $error');
  }
  await singleSubscription.cancel();
  await singleController.close();
  final Stream<int> broadcast = Stream<int>.fromIterable(<int>[1])
      .asBroadcastStream();
  final StreamSubscription<int> firstBroadcastSubscription = broadcast.listen(
    (_) {},
  );
  final StreamSubscription<int> secondBroadcastSubscription = broadcast.listen(
    (_) {},
  );
  await firstBroadcastSubscription.cancel();
  await secondBroadcastSubscription.cancel();
  stdout.writeln('Broadcast: дві підписки успішні');
  final List<String> pipeline =
      await Stream<VacancyEvent>.fromIterable(<VacancyEvent>[
            VacancyEvent('created', vacancies[0]),
            VacancyEvent('updated', vacancies[1]),
            VacancyEvent('created', vacancies[1]),
            VacancyEvent('created', vacancies[2]),
            VacancyEvent('created', sample('s4', level: const Senior())),
          ])
          .where((VacancyEvent event) => event.type == 'created')
          .where((VacancyEvent event) => event.vacancy.isValidAt(referenceNow))
          .map(
            (VacancyEvent event) =>
                '${event.vacancy.id}[${event.vacancy.workFormat.name}] '
                '×${getSalaryMultiplier(event.vacancy.level)}',
          )
          .take(3)
          .toList();
  stdout.writeln('Конвеєр (created → valid → скоринг → take(3)): $pipeline');
}
