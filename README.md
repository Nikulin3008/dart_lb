# Vacancy Registry — Лабораторна робота №2

Консольна програма моделює реєстр вакансій: зчитує CSV-рядки, перетворює
їх на об'єкти, валідує та зберігає в узагальненому репозиторії. У ЛР2
попередню процедурну модель на `Record` замінено об'єктно-орієнтованою
моделлю.

## Архітектурні рішення

### Sealed-ієрархія рівнів

`CandidateLevel` є `sealed` базовим класом, а `Junior`, `Middle` і `Senior`
— його дозволеними реалізаціями. Це описує закриту предметну множину рівнів
і дає компілятору змогу перевіряти вичерпність `switch` без запасної гілки.
Наприклад, обчислення коефіцієнта зарплати не може непомітно пропустити
новий рівень.

Альтернативою був би `enum`: він компактніший, коли кожен рівень має лише
константні дані. Тут обрано `sealed`-ієрархію, оскільки вона залишає кожному
варіанту простір для власних полів або поведінки у майбутньому. Звичайний
абстрактний клас не підходить для цієї гарантії: його можна успадкувати новим
класом поза відомим набором реалізацій, тому `switch` втрачає вичерпність.

### Mixin із обмеженням `on`

`Validatable on Identifiable` додає загальну реалізацію `validate()` лише
сутностям, що мають ідентифікатор. `mixin` обрано, бо це повторно
використовувана поведінка, яка потрібна і `Vacancy`, і `CompanyProfile`, але
не є їхньою базовою сутністю. Обмеження `on Identifiable` робить контракт
явним і дозволяє безпечно звертатися до `id`.

`implements` вимагав би дублювати реалізацію `validate()` у кожному класі, а
`extends` створив би жорстке одиничне успадкування й завадив би класам мати
іншу базову абстракцію. Тому домішка краще відокремлює спільну поведінку від
ієрархії даних.

### Первинні конструктори й CSV

`Vacancy` і `CompanyProfile` застосовують первинні `const`-конструктори Dart
3.13. Поля оголошені безпосередньо в заголовку класу як `final`, що прибирає
дублювання між параметрами конструктора та полями й підкреслює незмінність
сутностей. `Vacancy.fromCsv` один раз викликає приватний `_parseCsv`, який
повертає типізований `Record`; далі перенаправлені конструктори створюють
основний об'єкт без повторного `split` або повторного аналізу зарплати.

### Null safety: `!`, `late` і `dynamic`

У прикладному коді не використовуються `!`, `late` або `dynamic`.

- Замість `!` для груп регулярного виразу використовуються nullable-змінні,
  `int.tryParse` та явна перевірка на `null`. Це не приховує помилку формату
  за потенційним runtime-падінням.
- `late` не потрібен: усі поля ініціалізуються первинними конструкторами, а
  кеш є одразу ініціалізованим `static final` полем.
- `dynamic` не потрібен: межі між компонентами мають конкретні типи,
  включно з `Repository<T extends Identifiable>` і записом парсера CSV.

Для тестів час передається параметром до `Vacancy.isValidAt()` та
`DateTimeFormatting.daysAgo()`; виклик без параметра використовує поточний
час лише як зручний фолбек для консольного застосунку.

## Залежності

Єдина залежність у `pubspec.yaml` — `lints`. Вона підключає рекомендований
набір статичних перевірок Dart; додаткові локальні правила в
`analysis_options.yaml` посилюють типізацію та стиль. Залежностей виконання
немає, оскільки програмі достатньо стандартної бібліотеки Dart.

## Перевірка

```powershell
dart pub get
dart format .
dart analyze
dart fix --apply
dart run bin/main.dart
```

# Vacancy Registry — Лабораторна робота №3

Консольний застосунок розширює об'єктно-орієнтовану модель реєстру вакансій із ЛР №2 асинхронним шаром доступу до даних, потоковою обробкою подій та винесенням важких обчислень у фоновий ізолят.

## Архітектурні рішення

### Асинхронне сховище (`AsyncRepository<T>`)
Операції завантаження (`load`), збереження (`save`) та видалення (`delete`) повертають `Future` з імітацією затримки через `Future.delayed`. В `analysis_options.yaml` увімкнено правила `unawaited_futures` та `discarded_futures`, щоб статичний аналізатор підсвічував виклики асинхронних методів без `await`.

### Групові операції та обробка помилок (`Future.wait` vs `.wait`)
* `Future.wait` реалізує поведінку *fail-fast* і переривається на першому винятку.
* Розширення списку `.wait` дочікується завершення всіх операцій і кидає `ParallelWaitError`, який зберігає як часткові успішні результати (`values`), так і список помилок (`errors`).

### Потоки даних (`async*` та `StreamController`)
* Генератор `watchAll()` є лінивим і починає виконання лише після підписки (`await for` або `listen()`).
* `StreamController` буферизує події, додані до моменту підписки, а підписки зберігаються у `StreamSubscription` та явно скасовуються через `cancel()`.
* Побудовано конвеєр обробки подій предметної області за допомогою `.where()`, `.map()` та `.take()`.

### Паралельні обчислення (`Isolate.run`)
Важке синхронне обчислення простих чисел винесено в окремий ізолят через `Isolate.run`, щоб не блокувати головний цикл подій. Перевірено ізоляцію пам'яті: зміна глобальної змінної у фоновому ізоляті не впливає на головний ізолят.

## Запуск та тестування

```bash
dart analyze
dart test
dart run bin/main.dart
```

# Vacancy Registry — Лабораторна робота №4

Модульний застосунок на **Dart 3.13** для ведення реєстру ІТ-вакансій: файлове JSON-сховище, потокова обробка великих CSV/текстових файлів, клієнт до відкритого **Remotive REST API**, консольний інтерфейс (CLI) на `args` та HTTP-сервіс на `shelf` + `shelf_router`.

## Структура пакета

Проєкт побудовано за канонічною структурою пакета Dart:

```text
vacancy_registry/
├── bin/
│   ├── cli.dart                       # Тонка точка входу CLI (делегує у lib/ та виставляє exitCode)
│   └── server.dart                    # Тонка точка входу HTTP-сервера на shelf_io
├── data/
│   └── sample_vacancies.csv           # Демонстраційний CSV-файл для потокового імпорту
├── lib/
│   ├── vacancy_registry.dart          # Публічний фасад пакета (export публічного API)
│   └── src/
│       ├── cli/
│       │   └── vacancy_cli_runner.dart    # Логіка розбору команд та опцій через package:args
│       ├── models/
│       │   ├── candidate_level.dart       # Sealed-ієрархія рівнів (Junior, Middle, Senior)
│       │   ├── identifiable.dart          # Identifiable, mixin Validatable, CompanyProfile
│       │   ├── vacancy.dart               # Сутність Vacancy, CSV та ручні toJson / fromJson
│       │   └── work_format.dart           # Enum WorkFormat (remote, office, hybrid)
│       ├── network/
│       │   └── remotive_api_client.dart   # Клієнт Remotive API із закриттям Client у finally
│       ├── server/
│       │   └── vacancy_http_service.dart  # Shelf + shelf_router + middleware логування
│       └── storage/
│           └── vacancy_file_storage.dart  # JSON-сховище (p.join) + потоковий LineSplitter
├── test/
│   ├── models_test.dart               # Тести моделей, валідації та toJson / fromJson
│   ├── network_test.dart              # Тести клієнта з MockClient та 3 рівнів відмов
│   ├── server_and_cli_test.dart       # Тести маршрутів HTTP-сервісу та CLI-раннера
│   └── storage_test.dart              # Тести JSON-файлів і потокового читання великих файлів
├── analysis_options.yaml
├── CHANGELOG.md
└── pubspec.yaml
```

## Основні інженерні рішення

- **Ручна серіалізація без кодогенерації та `dynamic`**: методи `Vacancy.toJson()` та `Vacancy.fromJson(Map<String, Object?>)` явно перевіряють типи кожного поля (`is String`, `is int`, `is List<Object?>`) і викидають `FormatException` у разі пошкодженої структури.
- **Кросплатформні шляхи та потокове читання**: усі шляхи будуються через `p.join` (`package:path`), а великі текстові/CSV-файли читаються порядково через `File.openRead().transform(utf8.decoder).transform(const LineSplitter())` без завантаження всього файлу в оперативну пам'ять.
- **Надійна робота з мережею**: `RemotiveApiClient` звертається до `https://remotive.com/api/remote-jobs?limit=5`, гарантовано закриває `http.Client` у блоці `finally` та розрізняє три рівні відмов:
  1. Транспортно-мережевий (`SocketException`, `http.ClientException` → `NetworkApiException`);
  2. HTTP-статус поза `200..299` (`HttpStatusApiException`);
  3. Пошкоджений JSON або неочікувана схема відповіді (`ResponseFormatApiException`, що реалізує `FormatException`).
- **Строга статична типізація**: увімкнено `strict-casts`, `strict-inference`, `strict-raw-types`, `avoid_dynamic_calls`, `public_member_api_docs`; у коді не використовуються `!`, `late` або `dynamic`.

## Використання CLI (`bin/cli.dart`)

Довідка:

```powershell
dart run bin/cli.dart --help
dart run bin/cli.dart list --help
```

1. **Потоковий імпорт великого текстового/CSV-файлу**:

```powershell
dart run bin/cli.dart --data-dir data --file vacancies.json import --input data/sample_vacancies.csv
```

2. **Завантаження віддалених вакансій із публічного Remotive REST API**:

```powershell
dart run bin/cli.dart fetch --limit 5
```

3. **Перегляд та фільтрація локального JSON-сховища**:

```powershell
dart run bin/cli.dart list --level senior --format remote --min-salary 3000
```

У разі помилки аргументів, файлової системи або мережі повідомлення виводиться у `stderr`, а процес завершується з ненульовим `exitCode`.

## HTTP-сервіс (`bin/server.dart`)

Запуск сервера:

```powershell
dart run bin/server.dart --host 127.0.0.1 --port 8080 --data-dir data
```

Усі відповіді містять заголовок `content-type: application/json; charset=utf-8` та проходять через `logRequests()` middleware:

| Метод | Маршрут (та аліас) | Опис | Коди відповідей |
| :--- | :--- | :--- | :--- |
| `GET` | `/items` (`/vacancies`) | Список вакансій із query-фільтрами `?level=`, `?workFormat=`, `?minSalary=`, `?company=` | `200 OK`, `400 Bad Request` |
| `GET` | `/items/<id>` (`/vacancies/<id>`) | Пошук вакансії за ідентифікатором | `200 OK`, `404 Not Found` |
| `POST` | `/items` (`/vacancies`) | Створення/оновлення вакансії з валідацією JSON та бізнес-правил | `201 Created`, `400 Bad Request` |
| `GET` | `/health` | Перевірка стану сервісу | `200 OK` |

Приклад створення вакансії (`POST /items`):

```powershell
curl -X POST http://127.0.0.1:8080/items `
  -H "Content-Type: application/json" `
  -d "{\"id\":\"nova_dart_1\",\"company\":\"NovaTech\",\"position\":\"Dart Backend Developer\",\"technologyStack\":[\"Dart\",\"Shelf\"],\"level\":\"middle\",\"minSalary\":2500,\"maxSalary\":3600,\"publishedAt\":\"2026-11-20T10:00:00.000Z\",\"workFormat\":\"remote\"}"
```

## Перевірка якості та компіляція у виконувані файли

```powershell
dart pub get
dart format .
dart analyze
dart test

# Нативна AOT-компіляція у виконувані файли (.exe)
dart compile exe bin/cli.dart -o build/vacancy_cli.exe
dart compile exe bin/server.dart -o build/vacancy_server.exe
```

### Порівняння часу холодного запуску (JIT проти AOT)

| Режим запуску | Команда | Час старту |
| :--- | :--- | :---: |
| Dart VM (JIT) | `dart run bin/cli.dart --help` | `1501 мс` |
| Нативний AOT `.exe` | `.\build\vacancy_cli.exe --help` | `37 мс` |
