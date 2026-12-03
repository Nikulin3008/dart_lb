/// Базові абстракції ідентифікації та валідації предметних сутностей.
library;

/// Базовий інтерфейс для сутностей, які мають унікальний рядковий ідентифікатор.
abstract class Identifiable {
  /// Створює базовий екземпляр [Identifiable].
  const Identifiable();

  /// Унікальний ідентифікатор сутності.
  String get id;
}

/// Домішка з обмеженням `on`, яка додає спільну поведінку валідації
/// сутностям із [Identifiable].
mixin Validatable on Identifiable {
  /// Перевіряє валідність сутності станом на момент часу [now].
  bool isValidAt([DateTime? now]);

  /// Перевіряє валідність сутності станом на поточний момент часу.
  bool get isValid => isValidAt();

  /// Повертає список помилок валідації (порожній список, якщо сутність валідна).
  List<String> validate([DateTime? now]) {
    if (!isValidAt(now)) {
      return <String>['Сутність "$id" не пройшла внутрішню валідацію.'];
    }
    return const <String>[];
  }
}

/// Профіль ІТ-компанії в реєстрі вакансій.
class const CompanyProfile({
  /// Унікальний ідентифікатор компанії.
  @override required final String id,

  /// Назва компанії.
  required final String name,
}) extends Identifiable with Validatable {
  /// Створює незмінний екземпляр [CompanyProfile].
  this;

  /// Відновлює [CompanyProfile] зі словника JSON із явною перевіркою типів.
  factory CompanyProfile.fromJson(Map<String, Object?> json) {
    final Object? rawId = json['id'];
    final Object? rawName = json['name'];
    if (rawId is! String || rawId.trim().isEmpty) {
      throw const FormatException(
        'Поле "id" профілю компанії має бути рядком.',
      );
    }
    if (rawName is! String || rawName.trim().isEmpty) {
      throw const FormatException(
        'Поле "name" профілю компанії має бути рядком.',
      );
    }
    return CompanyProfile(id: rawId.trim(), name: rawName.trim());
  }

  /// Перетворює профіль компанії у JSON-сумісний словник.
  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'name': name};

  @override
  bool isValidAt([DateTime? now]) =>
      id.trim().isNotEmpty && name.trim().isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CompanyProfile && id == other.id && name == other.name;

  @override
  int get hashCode => Object.hash(id, name);
}
