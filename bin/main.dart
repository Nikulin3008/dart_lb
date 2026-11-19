/// Лабораторна робота 2. Об'єктно-орієнтована модель предметної області.
library;

import 'dart:io';

// ==========================================
// 1. Абстракції та Домішки (Mixins)
// ==========================================

/// Базовий інтерфейс для узагальненого сховища
abstract class Identifiable {
  const Identifiable();

  String get id;
}

/// Домішка з обмеженням [on], яка додає спільну поведінку валідації.
/// Підмішується лише до класів, що реалізують [Identifiable].
mixin Validatable on Identifiable {
  bool isValidAt([DateTime? now]);

  bool get isValid => isValidAt();

  List<String> validate() {
    if (!isValid) return ['Сутність $id не пройшла внутрішню валідацію'];
    return [];
  }
}

// ==========================================
// 2. Ієрархія типів (Sealed Class) та Enum
// ==========================================

/// Ієрархія рівнів кандидата. Дозволяє вичерпні перевірки у switch.
sealed class CandidateLevel {
  const CandidateLevel();

  factory CandidateLevel.fromString(String level) {
    return switch (level.trim().toLowerCase()) {
      'junior' => const Junior(),
      'middle' => const Middle(),
      'senior' => const Senior(),
      _ => throw FormatException('Невідомий рівень: $level'),
    };
  }
}

class Junior extends CandidateLevel {
  const Junior();
}

class Middle extends CandidateLevel {
  const Middle();
}

class Senior extends CandidateLevel {
  const Senior();
}
// Для перевірки помилки компіляції (пункт 6) розкоментуй цей рядок:
// class Expert extends CandidateLevel { const Expert(); }

/// Перелічення з полями, конструктором та методом
enum WorkFormat(final String displayName, final bool isFlexible) {
  remote('Віддалено', true),
  office('Офіс', false),
  hybrid('Гібрид', true);

  String getDescription() => '$displayName (Гнучкий графік: $isFlexible)';
}

// ==========================================
// 3. Класи-сутності
// ==========================================

typedef _VacancyCsvData = ({
  String id,
  String company,
  String position,
  List<String> technologyStack,
  CandidateLevel level,
  int minSalary,
  int maxSalary,
  DateTime publishedAt,
  WorkFormat workFormat,
});

/// Незмінний (immutable) клас-сутність із первинним конструктором Dart 3.13.
class const Vacancy({
  @override required final String id,
  required final String company,
  required final String position,
  required final List<String> technologyStack,
  required final CandidateLevel level,
  required final int minSalary,
  required final int maxSalary,
  required final DateTime publishedAt,
  final WorkFormat workFormat = WorkFormat.remote,
}) extends Identifiable with Validatable {
  /// Іменований конструктор для розбору рядка.
  /// Якщо дані некоректні, ініціалізація викине виняток.
  new fromCsv(String line) : this._fromParsed(_parseCsv(line));

  new _fromParsed(_VacancyCsvData data)
    : this(
        id: data.id,
        company: data.company,
        position: data.position,
        technologyStack: data.technologyStack,
        level: data.level,
        minSalary: data.minSalary,
        maxSalary: data.maxSalary,
        publishedAt: data.publishedAt,
        workFormat: data.workFormat,
      );

  /// Фабричний конструктор для кешування об'єктів за ID
  factory cached(Vacancy instance) {
    return _cache.putIfAbsent(instance.id, () => instance);
  }

  // Кеш для фабричного конструктора
  static final Map<String, Vacancy> _cache = <String, Vacancy>{};

  /// Розбирає CSV лише один раз і повертає типізовані значення записом.
  static _VacancyCsvData _parseCsv(String line) {
    final parts = line.split(',');
    if (parts.length != 6) {
      throw FormatException('Очікується 6 полів, отримано ${parts.length}');
    }

    final String company = parts[0].trim();
    final String position = parts[1].trim();
    final String technologyStack = parts[2].trim();
    final String level = parts[3].trim();
    final String salary = parts[4].trim();
    final String publishedAt = parts[5].trim();
    final (int minSalary, int maxSalary) = _parseSalary(salary);

    return (
      id: '${company}_$position'.toLowerCase(),
      company: company,
      position: position,
      technologyStack: technologyStack.split('|'),
      level: CandidateLevel.fromString(level),
      minSalary: minSalary,
      maxSalary: maxSalary,
      publishedAt: _parseStrictIsoDate(publishedAt),
      workFormat: WorkFormat.remote,
    );
  }

  static (int, int) _parseSalary(String source) {
    final RegExpMatch? match = RegExp(r'^\$(\d+)-\$(\d+)$').firstMatch(source);
    final String? minimumText = match?.group(1);
    final String? maximumText = match?.group(2);
    final int? minimum = int.tryParse(minimumText ?? '');
    final int? maximum = int.tryParse(maximumText ?? '');
    if (minimum == null || maximum == null) {
      throw FormatException('Некоректна зарплата: $source');
    }
    return (minimum, maximum);
  }

  static DateTime _parseStrictIsoDate(String source) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(source)) {
      throw FormatException('Формат має бути YYYY-MM-DD: $source');
    }
    final parsed = DateTime.parse(source);
    if (source != parsed.toIso8601String().substring(0, 10)) {
      throw const FormatException('Неіснуюча календарна дата');
    }
    return parsed;
  }

  @override
  bool isValidAt([DateTime? now]) {
    final DateTime current = now ?? DateTime.now();
    return minSalary > 0 &&
        maxSalary >= minSalary &&
        publishedAt.isBefore(current);
  }

  /// Перевизначення для порівняння за значенням
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Vacancy &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          company == other.company &&
          position == other.position &&
          minSalary == other.minSalary;

  @override
  int get hashCode => Object.hash(id, company, position, minSalary);

  @override
  String toString() =>
      'Vacancy($company, $position, \$$minSalary-\$$maxSalary)';
}

/// Другий клас для демонстрації домішки (mixin)
class const CompanyProfile({
  @override required final String id,
  required final String name,
}) extends Identifiable with Validatable {
  @override
  bool isValidAt([DateTime? now]) => name.isNotEmpty;
}

// ==========================================
// 4. Узагальнене сховище (Generics)
// ==========================================

/// Сховище сутностей, які вміють повідомляти власний ідентифікатор.
class Repository<T extends Identifiable> {
  final Map<String, T> _items = {};

  void add(T item) => _items[item.id] = item;

  T? findById(String id) => _items[id];

  Iterable<T> where(bool Function(T) test) => _items.values.where(test);

  List<T> get all => _items.values.toList();
}

// ==========================================
// 5. Метод розширення (Extension)
// ==========================================

extension DateTimeFormatting on DateTime {
  /// Корисний метод для предметної області: повертає вік вакансії у днях
  int daysAgo([DateTime? now]) {
    final DateTime current = now ?? DateTime.now();
    final int diff = current.difference(this).inDays;
    return diff < 0 ? 0 : diff;
  }
}

// ==========================================
// 6. Дані та Головна функція
// ==========================================

const List<String> csvRows = <String>[
  'NovaTech,Flutter Developer,Dart|Flutter,Middle,\$1800-\$2600,2026-10-01',
  'CloudWay,Backend Developer,Dart|PostgreSQL,Senior,\$3200-\$4500,2026-09-28',
  'PixelForge,Mobile Developer,Dart|Flutter|Firebase,Junior,\$900-\$1400,2026-10-10',
  'BrokenCorp,Developer,Dart|Flutter,Middle,\$1500-\$2200', // Damaged
  'FutureRole,Platform Engineer,Dart|Docker,Senior,\$2500-\$3200,2099-01-01', // Future date
];

/// Використання запису (record) для повернення кількох значень
/// повернення
(int parsed, int failed) processCsv(
  List<String> rows,
  Repository<Vacancy> repo,
) {
  int success = 0;
  int fail = 0;

  for (final row in rows) {
    try {
      final vacancy = Vacancy.fromCsv(row);
      if (vacancy.isValid) {
        // Кешуємо та додаємо у репозиторій
        repo.add(Vacancy.cached(vacancy));
        success++;
      } else {
        fail++;
      }
    } on FormatException {
      fail++;
    }
  }
  return (success, fail);
}

void printSpecialOffers(Vacancy v) {
  // Деструктуризація запису та зіставлення зі зразком з охоронцем (when)
  final info = (v.level, v.minSalary);

  switch (info) {
    case (Senior(), final salary) when salary > 3000:
      stdout.writeln(
        '🔥 Гаряча пропозиція для Senior: \$$salary+ у ${v.company}',
      );
    case (Junior(), _):
      stdout.writeln(
        '🌱 Вакансія для початківців: ${v.position} у ${v.company}',
      );
    case _:
      break;
  }
}

double getSalaryMultiplier(CandidateLevel level) {
  // Вичерпний switch-вираз без default
  return switch (level) {
    Junior() => 1.0,
    Middle() => 1.5,
    Senior() => 2.5,
  };
}

void main() {
  final repo = Repository<Vacancy>();

  // Деструктуризація результату
  final (successCount, failCount) = processCsv(csvRows, repo);

  stdout.writeln('=== ЗВІТ З ПАРСИНГУ ===');
  stdout.writeln('Успішно додано: $successCount');
  stdout.writeln('Відхилено (помилки/невалідні): $failCount\n');

  stdout.writeln('=== АНАЛІЗ ВАКАНСІЙ ===');
  for (final vacancy in repo.all) {
    // Використання extension
    final age = vacancy.publishedAt.daysAgo();
    stdout.writeln(
      '${vacancy.toString()} | Активна: $age дн. | ${vacancy.workFormat.getDescription()}',
    );

    // Патерн-матчинг
    printSpecialOffers(vacancy);
  }

  // Експеримент із Set та hashCode (Пункт 4)
  final v1 = Vacancy(
    id: '1',
    company: 'A',
    position: 'Dev',
    technologyStack: [],
    level: Junior(),
    minSalary: 1000,
    maxSalary: 2000,
    publishedAt: DateTime.now(),
  );
  final v2 = Vacancy(
    id: '1',
    company: 'A',
    position: 'Dev',
    technologyStack: [],
    level: Junior(),
    minSalary: 1000,
    maxSalary: 2000,
    publishedAt: DateTime.now(),
  );

  final set = {v1, v2};
  stdout.writeln(
    '\nРозмір множини Set з двома однаковими об\'єктами: ${set.length}',
  );
}
