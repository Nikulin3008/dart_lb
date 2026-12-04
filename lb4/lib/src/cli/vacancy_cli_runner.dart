/// Консольний інтерфейс командного рядка (CLI) на основі пакета `args`.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;

import '../models/candidate_level.dart';
import '../models/vacancy.dart';
import '../models/work_format.dart';
import '../storage/vacancy_file_storage.dart';

/// Обробник аргументів командного рядка для керування реєстром вакансій.
class VacancyCliRunner {
  /// Створює екземпляр CLI-раннера з можливістю підміни потоків виводу.
  VacancyCliRunner({StringSink? out, StringSink? err, DateTime Function()? clock})
    : _out = out ?? stdout,
      _err = err ?? stderr,
      _clock = clock ?? DateTime.now;

  /// Код успішного завершення роботи команди.
  static const int exitSuccess = 0;

  /// Код помилки некоректного використання аргументів або опцій CLI.
  static const int exitUsageError = 64;

  /// Код помилки формату вхідних даних.
  static const int exitDataError = 65;

  /// Код помилки файлової системи (наприклад, відсутній вхідний файл).
  static const int exitIoError = 66;

  final StringSink _out;
  final StringSink _err;
  final DateTime Function() _clock;

  /// Будує конфігурацію парсера аргументів CLI із командами `list` та `import`.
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
      ..addFlag('help', abbr: 'h', negatable: false, help: 'Показати довідку.');

    final ArgParser importParser = ArgParser()
      ..addOption(
        'input',
        abbr: 'i',
        defaultsTo: p.join('data', 'sample_vacancies.csv'),
        help: 'Шлях до текстового/CSV файлу для потокового читання.',
      )
      ..addFlag('dry-run', negatable: false, help: 'Перевірити без збереження.')
      ..addFlag('help', abbr: 'h', negatable: false, help: 'Показати довідку.');

    return ArgParser()
      ..addOption('data-dir', abbr: 'd', defaultsTo: 'data')
      ..addOption('file', abbr: 'f', defaultsTo: VacancyFileStorage.defaultJsonFileName)
      ..addFlag('help', abbr: 'h', negatable: false)
      ..addCommand('list', listParser)
      ..addCommand('import', importParser);
  }

  /// Виконує CLI-команду для списку аргументів [arguments].
  Future<int> run(List<String> arguments) async {
    final ArgParser parser = buildParser();
    final ArgResults rootResults;
    try {
      rootResults = parser.parse(arguments);
    } on ArgParserException catch (error) {
      _err.writeln('Помилка аргументів CLI: ${error.message}');
      return exitUsageError;
    }

    final ArgResults? command = rootResults.command;
    if (rootResults.flag('help') && command == null) {
      _out.writeln(parser.usage);
      return exitSuccess;
    }
    if (command == null) {
      _err.writeln('Не вказано команду. Доступні команди: list, import.');
      return exitUsageError;
    }

    final VacancyFileStorage storage = VacancyFileStorage(
      dataDirectory: rootResults.option('data-dir') ?? 'data',
      fileName: rootResults.option('file') ?? VacancyFileStorage.defaultJsonFileName,
    );

    try {
      if (command.name == 'import') {
        final String inputPath =
            command.option('input') ?? p.join('data', 'sample_vacancies.csv');
        final CsvImportReport report = await storage.importCsvStream(
          inputPath,
          now: _clock(),
          persist: !command.flag('dry-run'),
        );
        _out.writeln('Успішно розібрано: ${report.importedCount}');
        return exitSuccess;
      }
      if (command.name == 'list') {
        final String? rawLevel = command.option('level');
        final String? rawFormat = command.option('format');
        final List<Vacancy> items = await storage.filterVacancies(
          level: rawLevel != null ? CandidateLevel.fromString(rawLevel) : null,
          workFormat: rawFormat != null ? WorkFormat.fromString(rawFormat) : null,
          companyQuery: command.option('company'),
        );
        for (final Vacancy vacancy in items) {
          _out.writeln(vacancy);
        }
        return exitSuccess;
      }
      return exitUsageError;
    } on FormatException catch (error) {
      _err.writeln('Помилка формату даних: ${error.message}');
      return exitDataError;
    } on FileSystemException catch (error) {
      _err.writeln('Помилка файлової системи: ${error.message}');
      return exitIoError;
    }
  }
}
