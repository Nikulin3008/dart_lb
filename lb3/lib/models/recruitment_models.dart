/// Об'єктно-орієнтована модель предметної області «Реєстр вакансій»
/// (база з ЛР №2, доопрацьована за зауваженнями викладача в ЛР №3).
library;

import 'dart:io';

// ==========================================
// 1. Абстракції та домішки (mixins)
// ==========================================

/// Базовий інтерфейс сутності з унікальним ідентифікатором.
abstract class Identifiable {
  /// Константний конструктор для нащадків.
  const Identifiable();

  /// Унікальний ідентифікатор сутності.
  String get id;
}

/// Домішка з обмеженням `on`, яка додає спільну поведінку валідації.
/// Підмішується лише до класів, що реалізують [Identifiable].
mixin Validatable on Identifiable {
  /// Перевіряє коректність сутності відносно моменту [now].
  bool isValidAt([DateTime? now]);

  /// Чи коректна сутність на поточний момент.
  bool get isValid => isValidAt();

  /// Повертає список помилок валідації (порожній — сутність коректна).
  List<String> validate([DateTime? now]) {
    if (!isValidAt(now)) return ['Сутність $id не пройшла валідацію'];
    return <String>[];
  }
}

// ==========================================
// 2. Ієрархія типів (sealed class) та enum
// ==========================================

/// Ієрархія рівнів кандидата. Дозволяє вичерпні перевірки у `switch`.
sealed class CandidateLevel {
  /// Константний конструктор для дозволених підкласів.
  const CandidateLevel();

  /// Створює рівень із рядка (`junior`, `middle`, `senior`).
  factory CandidateLevel.fromString(String level) {
    return switch (level.trim().toLowerCase()) {
      'junior' => const Junior(),
      'middle' => const Middle(),
      'senior' => const Senior(),
      _ => throw FormatException('Невідомий рівень: $level'),
    };
  }
}

/// Рівень Junior — початківець.
class Junior extends CandidateLevel {
  /// Створює рівень Junior.
  const Junior();

  @override
  String toString() => 'Junior';
}

/// Рівень Middle — досвідчений розробник.
class Middle extends CandidateLevel {
  /// Створює рівень Middle.
  const Middle();

  @override
  String toString() => 'Middle';
}

/// Рівень Senior — експерт.
class Senior extends CandidateLevel {
  /// Створює рівень Senior.
  const Senior();

  @override
  String toString() => 'Senior';
}
// Для перевірки помилки компіляції (вичерпність switch) розкоментуй рядок:
// class Expert extends CandidateLevel { const Expert(); }

/// Формат роботи з полями, конструктором і методами.
enum WorkFormat(final String displayName, final bool isFlexible) {
  /// Повністю віддалена робота.
  remote('Віддалено', true),

  /// Робота в офісі.
  office('Офіс', false),

  /// Змішаний формат: офіс + віддалено.
  hybrid('Гібрид', true);

  /// Розбирає формат роботи з рядка (`remote`, `office`, `hybrid`).
  static WorkFormat fromString(String source) {
    final String normalized = source.trim().toLowerCase();
    for (final WorkFormat format in WorkFormat.values) {
      if (format.name == normalized) return format;
    }
    throw FormatException('Невідомий формат роботи: $source');
  }

  /// Людиночитний опис формату.
  String getDescription() => '$displayName (Гнучкий графік: $isFlexible)';
}

// ==========================================
// 3. Класи-сутності
// ==========================================

typedef _VacancyCsvData = ({
  String company,
  String position,
  List<String> technologyStack,
  CandidateLevel level,
  int minSalary,
  int maxSalary,
  DateTime publishedAt,
  WorkFormat workFormat,
});

/// Незмінна сутність «Вакансія» з первинним конструктором Dart 3.13.
class const Vacancy({
  /// Унікальний ідентифікатор (див. [Vacancy.buildId]).
  @override required final String id,

  /// Назва компанії-роботодавця.
  required final String company,

  /// Назва посади.
  required final String position,

  /// Стек технологій.
  required final List<String> technologyStack,

  /// Необхідний рівень кандидата.
  required final CandidateLevel level,

  /// Мінімальна зарплата, USD.
  required final int minSalary,

  /// Максимальна зарплата, USD.
  required final int maxSalary,

  /// Дата публікації.
  required final DateTime publishedAt,

  /// Формат роботи.
  final WorkFormat workFormat = WorkFormat.remote,
}) extends Identifiable with Validatable {
  /// Створює вакансію з явно заданими полями.
  this;

  /// Розбирає CSV-рядок
  /// `компанія,посада,стек,рівень,$min-$max,YYYY-MM-DD,формат`
  /// і завжди створює новий екземпляр.
  new fromCsv(String line) : this._fromParsed(_parseCsv(line));

  new _fromParsed(_VacancyCsvData data)
    : this(
        id: buildId(
          company: data.company,
          position: data.position,
          publishedAt: data.publishedAt,
          workFormat: data.workFormat,
        ),
        company: data.company,
        position: data.position,
        technologyStack: data.technologyStack,
        level: data.level,
        minSalary: data.minSalary,
        maxSalary: data.maxSalary,
        publishedAt: data.publishedAt,
        workFormat: data.workFormat,
      );

  /// Кешуюча фабрика: спочатку обчислює ключ із сирих полів і шукає
  /// вакансію в кеші; новий екземпляр створюється лише за відсутності ключа.
  ///
  /// Якщо під тим самим ключем уже лежить вакансія з іншими даними
  /// (рівень/зарплата/стек), кидається [StateError] замість тихої підміни.
  factory cached({
    required String company,
    required String position,
    required List<String> technologyStack,
    required CandidateLevel level,
    required int minSalary,
    required int maxSalary,
    required DateTime publishedAt,
    WorkFormat workFormat = WorkFormat.remote,
  }) {
    final String key = buildId(
      company: company,
      position: position,
      publishedAt: publishedAt,
      workFormat: workFormat,
    );
    final Vacancy? existing = _cache[key];
    if (existing != null) {
      final bool sameData =
          existing.level.runtimeType == level.runtimeType &&
          existing.minSalary == minSalary &&
          existing.maxSalary == maxSalary &&
          existing.technologyStack.join('|') == technologyStack.join('|');
      if (!sameData) {
        throw StateError('Конфлікт кешу: "$key" уже містить інші дані');
      }
      return existing;
    }
    final Vacancy created = Vacancy(
      id: key,
      company: company,
      position: position,
      technologyStack: List<String>.unmodifiable(technologyStack),
      level: level,
      minSalary: minSalary,
      maxSalary: maxSalary,
      publishedAt: publishedAt,
      workFormat: workFormat,
    );
    _cache[key] = created;
    return created;
  }

  /// Розбирає CSV-рядок і повертає вакансію через кеш [Vacancy.cached].
  factory cachedFromCsv(String line) {
    final _VacancyCsvData data = _parseCsv(line);
    return Vacancy.cached(
      company: data.company,
      position: data.position,
      technologyStack: data.technologyStack,
      level: data.level,
      minSalary: data.minSalary,
      maxSalary: data.maxSalary,
      publishedAt: data.publishedAt,
      workFormat: data.workFormat,
    );
  }

  // Кеш для фабричного конструктора.
  static final Map<String, Vacancy> _cache = <String, Vacancy>{};

  /// Кількість вакансій у кеші.
  static int get cacheSize => _cache.length;

  /// Очищає кеш (для тестів і повторних запусків сценарію).
  static void clearCache() => _cache.clear();

  /// Будує ідентифікатор `компанія_посада_дата_формат`, тож дві різні
  /// вакансії на ту саму посаду в тій самій компанії не збігаються.
  static String buildId({
    required String company,
    required String position,
    required DateTime publishedAt,
    required WorkFormat workFormat,
  }) {
    final String date = publishedAt.toIso8601String().substring(0, 10);
    return <String>[company, position, date, workFormat.name]
        .map((String part) => part.trim().toLowerCase())
        .join('_')
        .replaceAll(RegExp(r'\s+'), '-');
  }

  /// Розбирає CSV лише один раз і повертає типізовані значення записом.
  static _VacancyCsvData _parseCsv(String line) {
    final List<String> parts = line.split(',');
    if (parts.length != 7) {
      throw FormatException('Очікується 7 полів, отримано ${parts.length}');
    }

    final String company = parts[0].trim();
    final String position = parts[1].trim();
    final String technologyStack = parts[2].trim();
    final String level = parts[3].trim();
    final String salary = parts[4].trim();
    final String publishedAt = parts[5].trim();
    final String workFormat = parts[6].trim();
    final (int minSalary, int maxSalary) = _parseSalary(salary);

    return (
      company: company,
      position: position,
      technologyStack: technologyStack.split('|'),
      level: CandidateLevel.fromString(level),
      minSalary: minSalary,
      maxSalary: maxSalary,
      publishedAt: _parseStrictIsoDate(publishedAt),
      workFormat: WorkFormat.fromString(workFormat),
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
    final DateTime parsed = DateTime.parse(source);
    if (source != parsed.toIso8601String().substring(0, 10)) {
      throw const FormatException('Неіснуюча календарна дата');
    }
    return parsed;
  }

  @override
  bool isValidAt([DateTime? now]) => validate(now).isEmpty;

  /// Детальна валідація: зарплатна вилка, дата публікації, назви, стек.
  @override
  List<String> validate([DateTime? now]) {
    final DateTime current = now ?? DateTime.now();
    return <String>[
      if (company.trim().isEmpty) '$id: порожня назва компанії',
      if (position.trim().isEmpty) '$id: порожня назва посади',
      if (technologyStack.isEmpty) '$id: порожній стек технологій',
      if (minSalary <= 0) '$id: мінімальна зарплата має бути > 0',
      if (maxSalary < minSalary) '$id: максимальна зарплата < мінімальної',
      if (!publishedAt.isBefore(current)) '$id: дата публікації в майбутньому',
    ];
  }

  /// Порівняння за значенням.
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
      'Vacancy($company, $position, \$$minSalary-\$$maxSalary, '
      '${workFormat.name})';
}

/// Профіль компанії-роботодавця; другий клас із домішкою [Validatable].
class const CompanyProfile({
  /// Ідентифікатор профілю (див. [CompanyProfile.idFor]).
  @override required final String id,

  /// Назва компанії.
  required final String name,
}) extends Identifiable with Validatable {
  /// Створює профіль компанії з явними `id` та `name`.
  this;

  /// Створює профіль, обчислюючи `id` з назви через [idFor].
  new named(String name) : this(id: idFor(name), name: name);

  /// Перетворює назву компанії на ідентифікатор для зв'язку з [Vacancy].
  static String idFor(String name) =>
      name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '-');

  @override
  bool isValidAt([DateTime? now]) =>
      id.trim().isNotEmpty && name.trim().isNotEmpty;

  /// Чи належить вакансія [vacancy] цій компанії.
  bool owns(Vacancy vacancy) => idFor(vacancy.company) == id;

  @override
  String toString() => 'CompanyProfile($id, "$name")';
}

// ==========================================
// 4. Узагальнене сховище (generics)
// ==========================================

/// Синхронне сховище сутностей, які мають власний ідентифікатор.
class Repository<T extends Identifiable> {
  final Map<String, T> _items = <String, T>{};

  /// Додає [item]; повертає `false` і НЕ перезаписує, якщо `id` уже зайнятий.
  bool add(T item) {
    if (_items.containsKey(item.id)) return false;
    _items[item.id] = item;
    return true;
  }

  /// Шукає сутність за [id].
  T? findById(String id) => _items[id];

  /// Фільтрує сутності за предикатом [test].
  Iterable<T> where(bool Function(T) test) => _items.values.where(test);

  /// Усі збережені сутності.
  List<T> get all => _items.values.toList();
}

// ==========================================
// 5. Метод розширення (extension)
// ==========================================

/// Розширення [DateTime] для предметної області.
extension DateTimeFormatting on DateTime {
  /// Повертає вік вакансії у днях відносно [now] (не менше 0).
  int daysAgo([DateTime? now]) {
    final DateTime current = now ?? DateTime.now();
    final int diff = current.difference(this).inDays;
    return diff < 0 ? 0 : diff;
  }
}

// ==========================================
// 6. Дані та сервісні функції
// ==========================================

/// Демонстраційні CSV-рядки: усі три формати роботи, дві різні вакансії
/// NovaTech на одну посаду, точний дублікат, пошкоджений рядок, майбутня
/// дата та невідомий формат.
const List<String> csvRows = <String>[
  'NovaTech,Flutter Developer,Dart|Flutter,Middle,\$1800-\$2600,2026-10-01,remote',
  'NovaTech,Flutter Developer,Dart|Flutter|Riverpod,Senior,\$3200-\$4200,2026-10-05,hybrid',
  'CloudWay,Backend Developer,Dart|PostgreSQL,Senior,\$3200-\$4500,2026-09-28,office',
  'PixelForge,Mobile Developer,Dart|Flutter|Firebase,Junior,\$900-\$1400,2026-10-10,hybrid',
  'NovaTech,Flutter Developer,Dart|Flutter,Middle,\$1800-\$2600,2026-10-01,remote', // Duplicate
  'BrokenCorp,Developer,Dart|Flutter,Middle,\$1500-\$2200', // Damaged
  'FutureRole,Platform Engineer,Dart|Docker,Senior,\$2500-\$3200,2099-01-01,office', // Future date
  'OddWork,QA Engineer,Dart,Junior,\$700-\$1000,2026-10-02,freelance', // Unknown format
];

/// Результат пакетного розбору CSV.
typedef CsvReport = ({
  int added,
  int duplicates,
  int failed,
  List<String> errors,
});

/// Розбирає [rows] через [Vacancy.cachedFromCsv], валідує кожну вакансію
/// через [Validatable.validate] і додає у [repo]. Дублікати рахуються
/// окремо й не збільшують `added`.
CsvReport processCsv(
  List<String> rows,
  Repository<Vacancy> repo, {
  DateTime? now,
}) {
  int added = 0;
  int duplicates = 0;
  int failed = 0;
  final List<String> errors = <String>[];

  for (final String row in rows) {
    try {
      final Vacancy vacancy = Vacancy.cachedFromCsv(row);
      final List<String> problems = vacancy.validate(now);
      if (problems.isNotEmpty) {
        failed++;
        errors.addAll(problems);
      } else if (repo.add(vacancy)) {
        added++;
      } else {
        duplicates++;
        errors.add('${vacancy.id}: дублікат, пропущено');
      }
    } on FormatException catch (error) {
      failed++;
      errors.add('Формат: ${error.message}');
    } on StateError catch (error) {
      failed++;
      errors.add(error.message);
    }
  }
  return (added: added, duplicates: duplicates, failed: failed, errors: errors);
}

/// Виводить спецпропозиції, використовуючи зіставлення зі зразком і `when`.
void printSpecialOffers(Vacancy v) {
  final (CandidateLevel, int) info = (v.level, v.minSalary);

  switch (info) {
    case (Senior(), final int salary) when salary > 3000:
      stdout.writeln(
        '   🔥 Гаряча пропозиція для Senior: \$$salary+ у ${v.company}',
      );
    case (Junior(), _):
      stdout.writeln(
        '   🌱 Вакансія для початківців: ${v.position} у ${v.company}',
      );
    case _:
      break;
  }
}

/// Коефіцієнт зарплати для рівня (вичерпний `switch` без `default`).
double getSalaryMultiplier(CandidateLevel level) {
  return switch (level) {
    Junior() => 1.0,
    Middle() => 1.5,
    Senior() => 2.5,
  };
}

/// Скоринг вакансії: середина зарплатної вилки × [getSalaryMultiplier].
double salaryScore(Vacancy vacancy) =>
    (vacancy.minSalary + vacancy.maxSalary) /
    2 *
    getSalaryMultiplier(vacancy.level);
