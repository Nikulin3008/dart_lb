/// Закрита ієрархія кваліфікаційних рівнів кандидатів.
library;

/// Закрита (`sealed`) ієрархія рівнів кандидата, що гарантує вичерпність `switch`.
sealed class CandidateLevel {
  /// Базовий константний конструктор рівня кандидата.
  const CandidateLevel();

  /// Розбирає рівень кандидата з рядкового представлення [level].
  ///
  /// Кидає [FormatException], якщо значення не відповідає жодному з відомих рівнів.
  factory CandidateLevel.fromString(String level) {
    return switch (level.trim().toLowerCase()) {
      'junior' => const Junior(),
      'middle' => const Middle(),
      'senior' => const Senior(),
      _ => throw FormatException('Невідомий рівень кандидата: "$level".'),
    };
  }

  /// Канонічний рядковий код рівня для серіалізації в JSON та фільтрації.
  String get code;
}

/// Початковий кваліфікаційний рівень (`Junior`).
final class Junior extends CandidateLevel {
  /// Створює рівень [Junior].
  const Junior();

  @override
  String get code => 'junior';

  @override
  bool operator ==(Object other) => other is Junior;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'Junior';
}

/// Середній кваліфікаційний рівень (`Middle`).
final class Middle extends CandidateLevel {
  /// Створює рівень [Middle].
  const Middle();

  @override
  String get code => 'middle';

  @override
  bool operator ==(Object other) => other is Middle;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'Middle';
}

/// Старший кваліфікаційний рівень (`Senior`).
final class Senior extends CandidateLevel {
  /// Створює рівень [Senior].
  const Senior();

  @override
  String get code => 'senior';

  @override
  bool operator ==(Object other) => other is Senior;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'Senior';
}

/// Обчислює базовий зарплатний коефіцієнт для заданого [level] через вичерпний `switch`.
double getSalaryMultiplier(CandidateLevel level) {
  return switch (level) {
    Junior() => 1.0,
    Middle() => 1.5,
    Senior() => 2.5,
  };
}
