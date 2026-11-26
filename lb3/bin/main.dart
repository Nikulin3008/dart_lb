import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:vacancy_registry/models/recruitment_models.dart';
import 'package:vacancy_registry/repositories/async_repository.dart';
import 'package:vacancy_registry/services/candidate_streams.dart';
import 'package:vacancy_registry/services/heavy_computation.dart';

Vacancy sample(String id) => Vacancy(
  id: id,
  company: 'NovaTech',
  position: 'Dart Developer',
  technologyStack: <String>['Dart'],
  level: const Middle(),
  minSalary: 1800,
  maxSalary: 2600,
  publishedAt: DateTime(2026),
);
Future<void> task(String name, {bool fail = false}) async {
  await Future<void>.delayed(const Duration(milliseconds: 500));
  if (fail) throw StateError('Помилка операції $name');
}

Future<void> main() async {
  stdout.writeln('=== ЛР №3: Future та async/await ===');
  final AsyncRepository<Vacancy> repository = AsyncRepository<Vacancy>();
  // ignore: unawaited_futures
  repository.save(sample('forgotten'));
  stdout.writeln(
    'Забутий await (синхронне читання): ${repository.containsSynchronously('forgotten') ? 'дані є' : 'даних ще немає'}',
  );
  await Future<void>.delayed(const Duration(milliseconds: 550));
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
  await demonstrateStreams();
  await demonstrateIsolates();
}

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

Future<void> demonstrateStreams() async {
  stdout.writeln('\n=== ЛР №3: потоки даних ===');
  final List<Vacancy> vacancies = <Vacancy>[
    sample('s1'),
    sample('s2'),
    sample('s3'),
  ];
  final Stream<Vacancy> lazy = watchAll<Vacancy>(vacancies);
  stdout.writeln('До підписки на watchAll');
  await for (final Vacancy item in lazy) {
    stdout.writeln('watchAll: ${item.id}');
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
            VacancyEvent('created', vacancies[2]),
          ])
          .where((VacancyEvent event) => event.type == 'created')
          .map((VacancyEvent event) => event.vacancy.id)
          .take(2)
          .toList();
  stdout.writeln('Конвеєр: $pipeline');
}
