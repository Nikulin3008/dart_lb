/// Консольний інтерфейс командного рядка (CLI) на основі пакета `args`.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;

import '../models/candidate_level.dart';
import '../models/vacancy.dart';
import '../models/work_format.dart';
import '../network/remotive_api_client.dart';
import '../storage/vacancy_file_storage.dart';

/// Обробник аргументів командного рядка для керування реєстром вакансій.
class VacancyCliRunner {
  /// Створює екземпляр CLI-раннера з можливістю підміни потоків виводу та API-клієнта.
  VacancyCliRunner({
    StringSink? out,
    StringSink? err,
    RemotiveApiClient? apiClient,
    DateTime Function()? clock,
  }) : _out = out ?? stdout,
       _err = err ?? stderr,
       _apiClient = apiClient ?? RemotiveApiClient(),
       _clock = clock ?? DateTime.now;

  /// Код успішного завершення роботи команди.
  static const int exitSuccess = 0;

  /// Код помилки некоректного використання аргументів або опцій CLI.
  static const int exitUsageError = 64;

  /// Код помилки формату вхідних даних.
  static const int exitDataError = 65;

  /// Код помилки файлової системи (наприклад, відсутній вхідний файл).
  static const int exitIoError = 66;

  /// Код помилки зовнішнього мережевого сервісу.
  static const int exitServiceUnavailable = 69;

  final StringSink _out;
  final StringSink _err;
  final RemotiveApiClient _apiClient;
  final DateTime Function() _clock;

  /// Будує конфігурацію парсера аргументів CLI із командами `list`, `import`, `fetch`.
  ArgParser buildParser() {
    final ArgParser listParser = ArgParser()
      ..addOption(
        'level',
        abbr: 'l',
        allowed: const <String>['junior', 'middle', 'senior'],
        help: 'Фільтр за рівнем кандидата (junior, middle, senior).',
      )
      ..addOption(
        'format',
        abbr: 'w',
        allowed: const <String>['remote', 'office', 'hybrid'],
        help: 'Фільтр за форматом роботи (remote, office, hybrid).',
      )
      ..addOption(
        'min-salary',
        abbr: 's',
        help: 'Мінімальна бажана зарплата в USD (ціле число).',
      )
      ..addOption(
        'company',
        abbr: 'c',
        help: 'Пошук за підрядком назви компанії.',
      )
      ..addFlag(
        'help',
        abbr: 'h',
        negatable: false,
        help: 'Показати довідку для команди list.',
      );

    final ArgParser importParser = ArgParser()
      ..addOption(
        'input',
        abbr: 'i',
        defaultsTo: p.join('data', 'sample_vacancies.csv'),
        help: 'Шлях до текстового/CSV файлу для потокового читання.',
      )
      ..addFlag(
        'dry-run',
        negatable: false,
        help: 'Лише перевірити та підрахувати записи без збереження у JSON.',
      )
      ..addFlag(
        'help',
        abbr: 'h',
        negatable: false,
        help: 'Показати довідку для команди import.',
      );

    final ArgParser fetchParser = ArgParser()
      ..addOption(
        'limit',
        abbr: 'n',
        defaultsTo: '5',
        help: 'Кількість вакансій для завантаження з Remotive API.',
      )
      ..addFlag(
        'save',
        defaultsTo: true,
        help: 'Зберігати завантажені вакансії до локального JSON-сховища.',
      )
      ..addFlag(
        'help',
        abbr: 'h',
        negatable: false,
        help: 'Показати довідку для команди fetch.',
      );

    return ArgParser()
      ..addOption(
        'data-dir',
        abbr: 'd',
        defaultsTo: 'data',
        help: 'Каталог для збереження та читання JSON-файлу сховища.',
      )
      ..addOption(
        'file',
        abbr: 'f',
        defaultsTo: VacancyFileStorage.defaultJsonFileName,
        help: 'Ім\'я JSON-файлу реєстру вакансій.',
      )
      ..addFlag(
        'help',
        abbr: 'h',
        negatable: false,
        help: 'Показати загальну довідку з використання CLI.',
      )
      ..addCommand('list', listParser)
      ..addCommand('import', importParser)
      ..addCommand('fetch', fetchParser);
  }

  /// Виконує CLI-команду для списку аргументів [arguments] та повертає код завершення.
  Future<int> run(List<String> arguments) async {
    final ArgParser parser = buildParser();
    final ArgResults rootResults;
    try {
      rootResults = parser.parse(arguments);
    } on ArgParserException catch (error) {
      _err.writeln('Помилка аргументів CLI: ${error.message}');
      _printGeneralUsage(parser, toError: true);
      return exitUsageError;
    }

    final ArgResults? command = rootResults.command;
    if (rootResults.flag('help') && command == null) {
      _printGeneralUsage(parser);
      return exitSuccess;
    }

    if (command == null) {
      _err.writeln(
        'Не вказано команду. Доступні команди: list, import, fetch.',
      );
      _printGeneralUsage(parser, toError: true);
      return exitUsageError;
    }

    final String dataDir = rootResults.option('data-dir') ?? 'data';
    final String fileName =
        rootResults.option('file') ?? VacancyFileStorage.defaultJsonFileName;
    final VacancyFileStorage storage = VacancyFileStorage(
      dataDirectory: dataDir,
      fileName: fileName,
    );

    try {
      return switch (command.name) {
        'list' => await _handleList(command, parser.commands['list'], storage),
        'import' => await _handleImport(
          command,
          parser.commands['import'],
          storage,
        ),
        'fetch' => await _handleFetch(
          command,
          parser.commands['fetch'],
          storage,
        ),
        _ => _handleUnknownCommand(command.name, parser),
      };
    } on RemotiveApiException catch (error) {
      final String category = switch (error) {
        NetworkApiException() => 'Мережевий збій',
        HttpStatusApiException(:final statusCode) =>
          'HTTP-помилка ($statusCode)',
        ResponseFormatApiException() => 'Помилка формату відповіді API',
      };
      _err.writeln('$category: ${error.message}');
      return error is ResponseFormatApiException
          ? exitDataError
          : exitServiceUnavailable;
    } on FormatException catch (error) {
      _err.writeln('Помилка формату даних: ${error.message}');
      return exitDataError;
    } on FileSystemException catch (error) {
      final String targetPath = error.path != null ? ' (${error.path})' : '';
      _err.writeln('Помилка файлової системи: ${error.message}$targetPath');
      return exitIoError;
    }
  }

  Future<int> _handleList(
    ArgResults command,
    ArgParser? subParser,
    VacancyFileStorage storage,
  ) async {
    if (command.flag('help')) {
      _out.writeln(
        'Команда list — перегляд та фільтрація збережених вакансій.',
      );
      if (subParser != null) {
        _out.writeln(subParser.usage);
      }
      return exitSuccess;
    }

    final String? rawLevel = command.option('level');
    final CandidateLevel? level = rawLevel != null
        ? CandidateLevel.fromString(rawLevel)
        : null;

    final String? rawFormat = command.option('format');
    final WorkFormat? workFormat = rawFormat != null
        ? WorkFormat.fromString(rawFormat)
        : null;

    final String? rawMinSalary = command.option('min-salary');
    int? minSalary;
    if (rawMinSalary != null) {
      minSalary = int.tryParse(rawMinSalary);
      if (minSalary == null || minSalary < 0) {
        _err.writeln(
          'Опція --min-salary має бути невід\'ємним цілим числом: "$rawMinSalary".',
        );
        return exitUsageError;
      }
    }

    final String? companyQuery = command.option('company');
    final List<Vacancy> items = await storage.filterVacancies(
      level: level,
      workFormat: workFormat,
      minSalary: minSalary,
      companyQuery: companyQuery,
    );

    if (items.isEmpty) {
      _out.writeln(
        'Вакансій за вказаними критеріями не знайдено (файл: ${storage.jsonFilePath}).',
      );
      return exitSuccess;
    }

    final DateTime now = _clock();
    _out.writeln(
      'Знайдено вакансій: ${items.length} (${storage.jsonFilePath})',
    );
    for (final Vacancy vacancy in items) {
      final int ageDays = vacancy.publishedAt.daysAgo(now);
      _out.writeln(
        '- [${vacancy.id}] ${vacancy.company} | ${vacancy.position} | '
        '${vacancy.level} | \$${vacancy.minSalary}-\$${vacancy.maxSalary} | '
        '${vacancy.workFormat.displayName} | $ageDays дн. тому',
      );
    }
    return exitSuccess;
  }

  Future<int> _handleImport(
    ArgResults command,
    ArgParser? subParser,
    VacancyFileStorage storage,
  ) async {
    if (command.flag('help')) {
      _out.writeln(
        'Команда import — потокове читання великого CSV/текстового файлу вакансій.',
      );
      if (subParser != null) {
        _out.writeln(subParser.usage);
      }
      return exitSuccess;
    }

    final String inputPath =
        command.option('input') ?? p.join('data', 'sample_vacancies.csv');
    final bool dryRun = command.flag('dry-run');

    final CsvImportReport report = await storage.importCsvStream(
      inputPath,
      now: _clock(),
      persist: !dryRun,
    );

    _out.writeln('Потоковий імпорт завершено з файлу: $inputPath');
    _out.writeln('Оброблено рядків: ${report.processedLines}');
    _out.writeln('Успішно розібрано: ${report.importedCount}');
    _out.writeln('Відхилено невалідних: ${report.rejectedCount}');
    if (!dryRun) {
      _out.writeln('Збережено до JSON-сховища: ${storage.jsonFilePath}');
    }
    return exitSuccess;
  }

  Future<int> _handleFetch(
    ArgResults command,
    ArgParser? subParser,
    VacancyFileStorage storage,
  ) async {
    if (command.flag('help')) {
      _out.writeln(
        'Команда fetch — завантаження вакансій із публічного Remotive REST API.',
      );
      if (subParser != null) {
        _out.writeln(subParser.usage);
      }
      return exitSuccess;
    }

    final String rawLimit = command.option('limit') ?? '5';
    final int? limit = int.tryParse(rawLimit);
    if (limit == null || limit <= 0) {
      _err.writeln(
        'Опція --limit має бути додатним цілим числом: "$rawLimit".',
      );
      return exitUsageError;
    }

    final bool shouldSave = command.flag('save');
    final List<Vacancy> fetched = await _apiClient.fetchVacancies(limit: limit);

    if (shouldSave && fetched.isNotEmpty) {
      await storage.upsertVacancies(fetched);
    }

    _out.writeln('Отримано вакансій із Remotive API: ${fetched.length}');
    for (final Vacancy vacancy in fetched) {
      _out.writeln(
        '- [${vacancy.id}] ${vacancy.company} — ${vacancy.position} '
        '(\$${vacancy.minSalary}-\$${vacancy.maxSalary}, ${vacancy.level})',
      );
    }
    if (shouldSave) {
      _out.writeln('Дані оновлено у файлі: ${storage.jsonFilePath}');
    }
    return exitSuccess;
  }

  int _handleUnknownCommand(String? name, ArgParser parser) {
    _err.writeln('Невідома команда: "$name".');
    _printGeneralUsage(parser, toError: true);
    return exitUsageError;
  }

  void _printGeneralUsage(ArgParser parser, {bool toError = false}) {
    final StringSink sink = toError ? _err : _out;
    sink.writeln('Vacancy Registry CLI — управління реєстром ІТ-вакансій.');
    sink.writeln(
      'Використання: dart run bin/cli.dart [глобальні опції] <команда> [опції команди]',
    );
    sink.writeln('\nГлобальні опції:');
    sink.writeln(parser.usage);
    sink.writeln('\nДоступні команди:');
    sink.writeln(
      '  list    Переглянути та відфільтрувати вакансії з JSON-файлу',
    );
    sink.writeln('  import  Потоково імпортувати великий CSV/текстовий файл');
    sink.writeln(
      '  fetch   Завантажити віддалені вакансії з Remotive REST API',
    );
  }
}
