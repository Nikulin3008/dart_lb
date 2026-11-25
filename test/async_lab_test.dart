import 'dart:async';
import 'dart:isolate';

import 'package:test/test.dart';
import 'package:vacancy_registry/models/recruitment_models.dart';
import 'package:vacancy_registry/repositories/async_repository.dart';
import 'package:vacancy_registry/services/candidate_streams.dart';
import 'package:vacancy_registry/services/heavy_computation.dart';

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

void main() {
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
}
