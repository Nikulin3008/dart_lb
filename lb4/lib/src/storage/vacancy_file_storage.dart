/// Файлове сховище вакансій (JSON) та потоковий імпорт великих текстових файлів.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/candidate_level.dart';
import '../models/vacancy.dart';
import '../models/work_format.dart';

/// Підсумковий звіт потокового читання та імпорту великого текстового CSV-файлу.
class const CsvImportReport({
  /// Загальна кількість непорожніх змістовних рядків, оброблених у потоці.
  required final int processedLines,

  /// Кількість успішно розібраних і валідних вакансій.
  required final int importedCount,

  /// Кількість відхилених рядків (помилки формату або невалідні дані).
  required final int rejectedCount,

  /// Список імпортованих вакансій.
  required final List<Vacancy> importedVacancies,
}) {
  /// Створює підсумковий звіт [CsvImportReport].
  this;
}

/// Файлове сховище реєстру вакансій із побудовою шляхів через `package:path`.
class VacancyFileStorage {
  /// Створює файлове сховище в каталозі [dataDirectory] з файлом [fileName].
  VacancyFileStorage({
    required this.dataDirectory,
    this.fileName = defaultJsonFileName,
  }) : jsonFilePath = p.join(dataDirectory, fileName);

  /// Назва файлу сховища за замовчуванням.
  static const String defaultJsonFileName = 'vacancies.json';

  /// Базова директорія для збереження файлів даних.
  final String dataDirectory;

  /// Ім'я цільового JSON-файлу.
  final String fileName;

  /// Повний нормалізований шлях до JSON-файлу, побудований через [p.join].
  final String jsonFilePath;

  /// Будує безпечний кросплатформний шлях до файлу всередині [dataDirectory].
  String resolvePathInDataDir(String relativeFileName) =>
      p.join(dataDirectory, relativeFileName);

  /// Зчитує всі вакансії з JSON-файлу [jsonFilePath].
  ///
  /// Якщо файл ще не існує, повертає порожній список.
  /// Кидає [FormatException], якщо вміст файлу не є валідним JSON-масивом вакансій.
  Future<List<Vacancy>> loadVacancies() async {
    final File file = File(jsonFilePath);
    if (!await file.exists()) {
      return <Vacancy>[];
    }

    final String rawContent = await file.readAsString(encoding: utf8);
    if (rawContent.trim().isEmpty) {
      return <Vacancy>[];
    }

    final Object? decoded = jsonDecode(rawContent);
    if (decoded is! List<Object?>) {
      throw const FormatException(
        'Очікувався JSON-масив вакансій у корені файлу сховища.',
      );
    }

    final List<Vacancy> vacancies = <Vacancy>[];
    for (final Object? entry in decoded) {
      if (entry is! Map<String, Object?>) {
        throw const FormatException(
          'Кожен елемент JSON-масиву вакансій має бути об\'єктом.',
        );
      }
      vacancies.add(Vacancy.fromJson(entry));
    }
    return vacancies;
  }

  /// Зберігає повний список [vacancies] у JSON-файл [jsonFilePath] у кодуванні UTF-8.
  Future<void> saveVacancies(List<Vacancy> vacancies) async {
    final File file = File(jsonFilePath);
    await file.parent.create(recursive: true);

    final List<Map<String, Object?>> serialized = vacancies
        .map((Vacancy item) => item.toJson())
        .toList(growable: false);
    final String formattedJson = const JsonEncoder.withIndent('  ')
        .convert(serialized);
    await file.writeAsString('$formattedJson\n', encoding: utf8);
  }

  /// Додає нову вакансію або оновлює наявну з таким самим [Vacancy.id].
  Future<List<Vacancy>> upsertVacancies(Iterable<Vacancy> incoming) async {
    final List<Vacancy> existing = await loadVacancies();
    final Map<String, Vacancy> byId = <String, Vacancy>{
      for (final Vacancy item in existing) item.id: item,
    };
    for (final Vacancy item in incoming) {
      byId[item.id] = item;
    }
    final List<Vacancy> merged = byId.values.toList(growable: false);
    await saveVacancies(merged);
    return merged;
  }

  /// Повертає вакансію за [id] або `null`, якщо запис не знайдено.
  Future<Vacancy?> findById(String id) async {
    final List<Vacancy> items = await loadVacancies();
    for (final Vacancy item in items) {
      if (item.id == id) {
        return item;
      }
    }
    return null;
  }

  /// Фільтрує збережені вакансії за необов'язковими критеріями.
  Future<List<Vacancy>> filterVacancies({
    CandidateLevel? level,
    WorkFormat? workFormat,
    int? minSalary,
    String? companyQuery,
  }) async {
    final List<Vacancy> items = await loadVacancies();
    final String? normalizedCompany = companyQuery?.trim().toLowerCase();

    return items
        .where((Vacancy item) {
          if (level != null && item.level != level) {
            return false;
          }
          if (workFormat != null && item.workFormat != workFormat) {
            return false;
          }
          if (minSalary != null && item.maxSalary < minSalary) {
            return false;
          }
          if (normalizedCompany != null &&
              normalizedCompany.isNotEmpty &&
              !item.company.toLowerCase().contains(normalizedCompany)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  /// Потоково зчитує текстовий файл порядково через `openRead()`,
  /// `utf8.decoder` та [LineSplitter] без завантаження всього файлу в пам'ять.
  Stream<String> streamLines(String sourceFilePath) async* {
    final File file = File(sourceFilePath);
    if (!await file.exists()) {
      throw FileSystemException(
        'Вхідний текстовий файл не знайдено',
        sourceFilePath,
      );
    }

    final Stream<String> lineStream = file
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final String line in lineStream) {
      yield line;
    }
  }

  /// Потоково імпортує вакансії з великого CSV/текстового файлу [sourceFilePath].
  ///
  /// Порожні рядки та коментарі, що починаються з `#`, ігноруються.
  /// Якщо [persist] дорівнює `true`, валідні вакансії додаються до JSON-сховища.
  Future<CsvImportReport> importCsvStream(
    String sourceFilePath, {
    DateTime? now,
    bool persist = true,
  }) async {
    int processedLines = 0;
    int importedCount = 0;
    int rejectedCount = 0;
    final List<Vacancy> validVacancies = <Vacancy>[];

    await for (final String rawLine in streamLines(sourceFilePath)) {
      final String trimmed = rawLine.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        continue;
      }
      if (processedLines == 0 &&
          trimmed.toLowerCase().startsWith('company,position,')) {
        continue;
      }

      processedLines++;
      try {
        final Vacancy parsed = Vacancy.fromCsv(trimmed);
        if (parsed.isValidAt(now)) {
          validVacancies.add(Vacancy.cached(parsed));
          importedCount++;
        } else {
          rejectedCount++;
        }
      } on FormatException {
        rejectedCount++;
      }
    }

    if (persist && validVacancies.isNotEmpty) {
      await upsertVacancies(validVacancies);
    }

    return CsvImportReport(
      processedLines: processedLines,
      importedCount: importedCount,
      rejectedCount: rejectedCount,
      importedVacancies: List<Vacancy>.unmodifiable(validVacancies),
    );
  }
}
