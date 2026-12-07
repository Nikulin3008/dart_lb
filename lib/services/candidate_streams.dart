import 'dart:async';

import '../models/recruitment_models.dart';

/// Подія зміни стану вакансії.
class VacancyEvent {
  /// Створює подію типу [type] для вакансії [vacancy].
  const VacancyEvent(this.type, this.vacancy);

  /// Тип події: `created`, `updated` або `deleted`.
  final String type;

  /// Вакансія, якої стосується подія.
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

/// Створює однопідписний контролер, що буферизує події до першої підписки.
StreamController<VacancyEvent> bufferedEvents() =>
    StreamController<VacancyEvent>();
