/// Основна сутність ІТ-вакансії з підтримкою CSV та ручної JSON-серіалізації.
library;

import 'candidate_level.dart';
import 'identifiable.dart';
import 'work_format.dart';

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

/// Незмінний клас-сутність ІТ-вакансії в реєстрі.
class const Vacancy({
  /// Унікальний ідентифікатор вакансії.
  @override required final String id,

  /// Назва компанії-роботодавця.
  required final String company,

  /// Назва посади.
  required final String position,

  /// Перелік необхідних технологій.
  required final List<String> technologyStack,

  /// Необхідний кваліфікаційний рівень кандидата.
  required final CandidateLevel level,

  /// Мінімальна пропонована зарплата в USD.
  required final int minSalary,

  /// Максимальна пропонована зарплата в USD.
  required final int maxSalary,

  /// Дата та час публікації вакансії.
  required final DateTime publishedAt,

  /// Формат роботи (за замовчуванням — [WorkFormat.remote]).
  final WorkFormat workFormat = WorkFormat.remote,
}) extends Identifiable with Validatable {
  /// Створює незмінний екземпляр [Vacancy].
  this;

  /// Розбирає екземпляр [Vacancy] із CSV-рядка формату
  /// `Company,Position,Tech1|Tech2,Level,$Min-$Max,YYYY-MM-DD`.
  ///
  /// Кидає [FormatException], якщо структура або типи полів некоректні.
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

  /// Повертає кешований за [id] екземпляр вакансії.
  factory Vacancy.cached(Vacancy instance) {
    return _cache.putIfAbsent(instance.id, () => instance);
  }

  /// Десеріалізує [Vacancy] зі словника JSON без кодогенерації з явною перевіркою типів.
  ///
  /// Кидає [FormatException], якщо обов'язкові поля відсутні або мають неправильний тип.
  factory Vacancy.fromJson(Map<String, Object?> json) {
    final String id = _readRequiredString(json, 'id');
    final String company = _readRequiredString(json, 'company');
    final String position = _readRequiredString(json, 'position');

    final Object? rawStack = json['technologyStack'];
    if (rawStack is! List<Object?>) {
      throw const FormatException(
        'Поле "technologyStack" має бути списком рядків.',
      );
    }
    final List<String> technologyStack = <String>[];
    for (final Object? element in rawStack) {
      if (element is! String || element.trim().isEmpty) {
        throw const FormatException(
          'Кожен елемент "technologyStack" має бути непорожнім рядком.',
        );
      }
      technologyStack.add(element.trim());
    }

    final String rawLevel = _readRequiredString(json, 'level');
    final CandidateLevel level = CandidateLevel.fromString(rawLevel);

    final Object? rawMinSalary = json['minSalary'];
    if (rawMinSalary is! int) {
      throw const FormatException('Поле "minSalary" має бути цілим числом.');
    }

    final Object? rawMaxSalary = json['maxSalary'];
    if (rawMaxSalary is! int) {
      throw const FormatException('Поле "maxSalary" має бути цілим числом.');
    }

    final String rawPublishedAt = _readRequiredString(json, 'publishedAt');
    final DateTime? publishedAt = DateTime.tryParse(rawPublishedAt);
    if (publishedAt == null) {
      throw FormatException(
        'Некоректний формат дати у полі "publishedAt": "$rawPublishedAt".',
      );
    }

    final Object? rawWorkFormat = json['workFormat'];
    final WorkFormat workFormat;
    if (rawWorkFormat == null) {
      workFormat = WorkFormat.remote;
    } else if (rawWorkFormat is String) {
      workFormat = WorkFormat.fromString(rawWorkFormat);
    } else {
      throw const FormatException('Поле "workFormat" має бути рядком.');
    }

    return Vacancy(
      id: id,
      company: company,
      position: position,
      technologyStack: List<String>.unmodifiable(technologyStack),
      level: level,
      minSalary: rawMinSalary,
      maxSalary: rawMaxSalary,
      publishedAt: publishedAt,
      workFormat: workFormat,
    );
  }

  static final Map<String, Vacancy> _cache = <String, Vacancy>{};

  static String _readRequiredString(Map<String, Object?> json, String key) {
    final Object? value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Поле "$key" має бути непорожнім рядком.');
    }
    return value.trim();
  }

  static _VacancyCsvData _parseCsv(String line) {
    final List<String> parts = line.split(',');
    if (parts.length != 6 && parts.length != 7) {
      throw FormatException(
        'Очікується 6 або 7 CSV-полів, отримано ${parts.length}.',
      );
    }

    final String company = parts[0].trim();
    final String position = parts[1].trim();
    final String rawStack = parts[2].trim();
    final String rawLevel = parts[3].trim();
    final String rawSalary = parts[4].trim();
    final String rawPublishedAt = parts[5].trim();
    final WorkFormat workFormat = parts.length == 7
        ? WorkFormat.fromString(parts[6])
        : WorkFormat.remote;

    if (company.isEmpty || position.isEmpty) {
      throw const FormatException(
        'Назва компанії та посади не можуть бути порожніми.',
      );
    }

    final List<String> stack = rawStack
        .split('|')
        .map((String item) => item.trim())
        .where((String item) => item.isNotEmpty)
        .toList(growable: false);
    if (stack.isEmpty) {
      throw const FormatException('Стек технологій не може бути порожнім.');
    }

    final (int minSalary, int maxSalary) = _parseSalary(rawSalary);
    final String normalizedId = '${company}_$position'
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');

    return (
      id: normalizedId,
      company: company,
      position: position,
      technologyStack: List<String>.unmodifiable(stack),
      level: CandidateLevel.fromString(rawLevel),
      minSalary: minSalary,
      maxSalary: maxSalary,
      publishedAt: _parseStrictIsoDate(rawPublishedAt),
      workFormat: workFormat,
    );
  }

  static (int, int) _parseSalary(String source) {
    final RegExpMatch? match = RegExp(r'^\$(\d+)-\$(\d+)$').firstMatch(source);
    final String? minimumText = match?.group(1);
    final String? maximumText = match?.group(2);
    final int? minimum = int.tryParse(minimumText ?? '');
    final int? maximum = int.tryParse(maximumText ?? '');
    if (minimum == null || maximum == null) {
      throw FormatException('Некоректний формат зарплати: "$source".');
    }
    return (minimum, maximum);
  }

  static DateTime _parseStrictIsoDate(String source) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(source)) {
      throw FormatException('Дата має бути у форматі YYYY-MM-DD: "$source".');
    }
    final DateTime parsed = DateTime.parse(source);
    if (source != parsed.toIso8601String().substring(0, 10)) {
      throw FormatException('Неіснуюча календарна дата: "$source".');
    }
    return parsed;
  }

  /// Серіалізує вакансію у JSON-сумісну структуру `Map<String, Object?>`.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'company': company,
      'position': position,
      'technologyStack': List<String>.unmodifiable(technologyStack),
      'level': level.code,
      'minSalary': minSalary,
      'maxSalary': maxSalary,
      'publishedAt': publishedAt.toIso8601String(),
      'workFormat': workFormat.name,
    };
  }

  @override
  bool isValidAt([DateTime? now]) {
    final DateTime current = now ?? DateTime.now();
    return id.trim().isNotEmpty &&
        company.trim().isNotEmpty &&
        position.trim().isNotEmpty &&
        technologyStack.isNotEmpty &&
        minSalary > 0 &&
        maxSalary >= minSalary &&
        !publishedAt.isAfter(current);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Vacancy) return false;
    return id == other.id &&
        company == other.company &&
        position == other.position &&
        _listsEqual(technologyStack, other.technologyStack) &&
        level == other.level &&
        minSalary == other.minSalary &&
        maxSalary == other.maxSalary &&
        publishedAt == other.publishedAt &&
        workFormat == other.workFormat;
  }

  @override
  int get hashCode => Object.hash(
    id,
    company,
    position,
    Object.hashAll(technologyStack),
    level,
    minSalary,
    maxSalary,
    publishedAt,
    workFormat,
  );

  @override
  String toString() =>
      'Vacancy($id: $company — $position [${level.code}], '
      '\$$minSalary-\$$maxSalary, ${workFormat.name})';

  static bool _listsEqual(List<String> left, List<String> right) {
    if (left.length != right.length) return false;
    for (int i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }
}

/// Допоміжні методи розширення для роботи з датою публікації вакансії.
extension DateTimeFormatting on DateTime {
  /// Повертає кількість повних днів від цієї дати до моменту [now].
  int daysAgo([DateTime? now]) {
    final DateTime current = now ?? DateTime.now();
    final int diff = current.difference(this).inDays;
    return diff < 0 ? 0 : diff;
  }
}
