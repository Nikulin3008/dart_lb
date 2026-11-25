import 'dart:async';

import '../models/recruitment_models.dart';

/// Події зміни стану вакансії.
class VacancyEvent {
  const VacancyEvent(this.type, this.vacancy);
  final String type;
  final Vacancy vacancy;
  @override
  String toString() => '$type:${vacancy.id}';
}

/// Лінивий потік: тіло починає виконуватися лише після підписки.
Stream<T> watchAll<T>(Iterable<T> items) async* {
  // ignore: avoid_print
  print('watchAll почав виконання після підписки');
  for (final T item in items) {
    await Future<void>.delayed(const Duration(milliseconds: 30));
    yield item;
  }
}

StreamController<VacancyEvent> bufferedEvents() =>
    StreamController<VacancyEvent>();
