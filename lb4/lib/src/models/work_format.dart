/// Формати організації робочого процесу для ІТ-вакансій.
library;

/// Перелічення доступних форматів роботи з людиночитаною назвою та ознакою гнучкості.
enum WorkFormat(
  /// Назва формату роботи українською мовою.
  final String displayName,

  /// Чи передбачає цей формат гнучкий графік/локацію.
  final bool isFlexible,
) {
  /// Повністю віддалена робота.
  remote('Віддалено', true),

  /// Робота виключно в офісі.
  office('Офіс', false),

  /// Комбінований формат (офіс + віддалено).
  hybrid('Гібрид', true);

  /// Повертає форматований текстовий опис формату роботи.
  String getDescription() => '$displayName (Гнучкий графік: $isFlexible)';

  /// Розбирає [WorkFormat] із рядкового коду (`remote`, `office`, `hybrid`).
  ///
  /// Кидає [FormatException], якщо значення не підтримується.
  static WorkFormat fromString(String value) {
    return switch (value.trim().toLowerCase()) {
      'remote' => WorkFormat.remote,
      'office' => WorkFormat.office,
      'hybrid' => WorkFormat.hybrid,
      _ => throw FormatException('Невідомий формат роботи: "$value".'),
    };
  }
}
