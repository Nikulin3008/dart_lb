# Vacancy Registry — Лабораторна робота №3

Асинхронне програмування в Dart на базі моделі «Реєстр вакансій» з ЛР №2:
`Future`/`async`/`await`, `Stopwatch`, `Future.wait` vs `.wait`
(`ParallelWaitError`), `runZonedGuarded`, `async*`, `StreamController`,
`StreamSubscription.cancel`, подвійна підписка (`StateError`) vs broadcast,
конвеєр `where → map → take`, `Isolate.run` і модульні тести.

## Структура

| Файл | Призначення |
| --- | --- |
| `lib/models/recruitment_models.dart` | Доменна модель (ЛР №2, доопрацьована) |
| `lib/repositories/async_repository.dart` | `AsyncRepository<T>` з імітованою затримкою |
| `lib/services/candidate_streams.dart` | `VacancyEvent`, `watchAll` (`async*`), `bufferedEvents` |
| `lib/services/heavy_computation.dart` | CPU-задача для `Isolate.run`, `isolateMarker` |
| `bin/main.dart` | Сценарій: модель → компанії → Future → Stream → Isolate |
| `test/async_lab_test.dart` | Модульні тести (27) |

## Виправлення за зауваженнями до ЛР №2

- **Документація API.** Увімкнено `public_member_api_docs`; кожне публічне
  оголошення має `///`-коментар (поля первинних конструкторів
  документуються в заголовку класу, сам конструктор — через `this;` у тілі).
- **`Vacancy.cached`.** Фабрика приймає *сирі поля*, а не готовий об'єкт:
  спершу будується ключ `Vacancy.buildId(...)`, виконується пошук у кеші, і
  лише за промаху створюється новий `Vacancy`. Повторний запит повертає
  `identical` екземпляр. Якщо під тим самим ключем надходять інші дані,
  кидається `StateError` (жодної тихої підміни). `Vacancy.cachedFromCsv`
  розбирає CSV і йде тим самим шляхом.
- **Колізія `id`.** Ідентифікатор тепер `компанія_посада_дата_формат`
  (`novatech_flutter-developer_2026-10-05_hybrid`), тож дві вакансії на одну
  посаду в одній компанії співіснують. `Repository.add` повертає `false` і
  не перезаписує зайнятий `id`; `processCsv` повертає
  `({added, duplicates, failed, errors})`, і дублікати не рахуються як успіх.
- **`WorkFormat`.** CSV містить 7-ме поле формату; `WorkFormat.fromString`
  розпізнає `remote`, `office`, `hybrid` (невідомий — `FormatException`).
  У `bin/main.dart` усі три формати присутні в CSV, у `sample(...)` і в
  потоковому конвеєрі.
- **Мертвий код.** `main()` прибрано з бібліотеки; у `bin/main.dart` реально
  використовуються `CompanyProfile` (валідація → `AsyncRepository.save/load/
  getAll/delete` → зв'язок із вакансіями через `owns`), `validate()` (перед
  збереженням і під час розбору CSV, з виводом помилок),
  `getSalaryMultiplier()` (скоринг `salaryScore`, зведення по компаніях,
  потоковий конвеєр), а також `Repository.where/findById`, `daysAgo`,
  `printSpecialOffers`, `isolatedPrimeCount`.

## Валідація

`Validatable.validate([now])` повертає список помилок. `Vacancy` перевизначає
його детальними повідомленнями (порожні назви/стек, зарплатна вилка, дата в
майбутньому), `CompanyProfile` використовує типову реалізацію домішки.
Момент `now` передається параметром, тому тести детерміновані.

## Перевірка

```powershell
dart pub get
dart format .
dart analyze      # No issues found!
dart test         # All tests passed!
dart run bin/main.dart
```
