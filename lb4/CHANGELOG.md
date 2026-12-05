# Changelog

Усі суттєві зміни пакета `vacancy_registry` документуються у цьому файлі.

## [1.0.0] - 2026-12-01

### Додано
- Канонічну модульну архітектуру пакета з публічним фасадом `lib/vacancy_registry.dart` та реалізацією в `lib/src/`.
- Ручну серіалізацію та десеріалізацію `toJson` / `fromJson` для `Vacancy` та `CompanyProfile` із явною перевіркою типів.
- Файлове JSON-сховище `VacancyFileStorage` із побудовою шляхів через `p.join` (`package:path`).
- Потокове читання та імпорт великих CSV/текстових файлів через `openRead()` + `utf8.decoder` + `LineSplitter()`.
- Мережевий клієнт `RemotiveApiClient` до відкритого Remotive REST API з гарантованим закриттям `http.Client` у `finally` та обробкою 3 рівнів відмов (`NetworkApiException`, `HttpStatusApiException`, `ResponseFormatApiException`).
- Консольний застосунок `bin/cli.dart` (`VacancyCliRunner` на `package:args`) з командами `list`, `import`, `fetch`, опціями фільтрації, довідкою `--help` і виводом помилок у `stderr`.
- HTTP-сервіс `bin/server.dart` (`VacancyHttpService` на `shelf` + `shelf_router`) із middleware логування та маршрутами `GET /items`, `GET /items/<id>`, `POST /items` (плюс аліаси `/vacancies`).
- Набір із 16 модульних тестів у `test/` із підміною мережевого клієнта через `MockClient` та ізольованими тимчасовими директоріями.
- Документаційні коментарі `///` для всього публічного API пакета.
