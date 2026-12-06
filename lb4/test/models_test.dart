/// Модульні тести предметних моделей та ручної серіалізації JSON / CSV.
library;

import 'package:test/test.dart';
import 'package:vacancy_registry/vacancy_registry.dart';

/// Точка входу тестів моделей.
void main() {
  final DateTime fixedNow = DateTime.utc(2026, 12, 1);

  group('Vacancy та супутні моделі', () {
    test('toJson та fromJson виконують повний round-trip без втрати даних', () {
      final Vacancy original = Vacancy(
        id: 'novatech_flutter_dev',
        company: 'NovaTech',
        position: 'Flutter Developer',
        technologyStack: const <String>['Dart', 'Flutter', 'Shelf'],
        level: const Senior(),
        minSalary: 3200,
        maxSalary: 4800,
        publishedAt: DateTime.utc(2026, 10, 15, 9, 30),
        workFormat: WorkFormat.hybrid,
      );

      final Map<String, Object?> serialized = original.toJson();
      final Vacancy restored = Vacancy.fromJson(serialized);

      expect(restored, equals(original));
      expect(restored.hashCode, equals(original.hashCode));
      expect(restored.isValidAt(fixedNow), isTrue);
    });

    test('fromJson кидає FormatException при невідповідності типів полів', () {
      final Map<String, Object?> wrongSalaryType = <String, Object?>{
        'id': 'v1',
        'company': 'CloudWay',
        'position': 'Backend Developer',
        'technologyStack': <Object?>['Dart'],
        'level': 'middle',
        'minSalary': '2000',
        'maxSalary': 3000,
        'publishedAt': '2026-10-01T00:00:00.000Z',
      };

      final Map<String, Object?> wrongStackElement = <String, Object?>{
        'id': 'v2',
        'company': 'CloudWay',
        'position': 'Backend Developer',
        'technologyStack': <Object?>['Dart', 42],
        'level': 'middle',
        'minSalary': 2000,
        'maxSalary': 3000,
        'publishedAt': '2026-10-01T00:00:00.000Z',
      };

      expect(() => Vacancy.fromJson(wrongSalaryType), throwsFormatException);
      expect(() => Vacancy.fromJson(wrongStackElement), throwsFormatException);
    });

    test(
      'fromCsv розбирає валідний рядок і відхиляє невалідну бізнес-логіку',
      () {
        final Vacancy parsed = Vacancy.fromCsv(
          'PixelForge,Mobile Dev,Dart|Flutter,Junior,\$1000-\$1500,2026-10-10,office',
        );

        expect(parsed.company, equals('PixelForge'));
        expect(parsed.level, equals(const Junior()));
        expect(parsed.workFormat, equals(WorkFormat.office));
        expect(parsed.isValidAt(fixedNow), isTrue);

        final Vacancy futureVacancy = Vacancy.fromCsv(
          'FutureCorp,Architect,Dart,Senior,\$4000-\$5000,2099-01-01',
        );
        expect(futureVacancy.isValidAt(fixedNow), isFalse);
        expect(futureVacancy.validate(fixedNow), isNotEmpty);
      },
    );

    test(
      'CandidateLevel, WorkFormat та CompanyProfile підтримують серіалізацію',
      () {
        expect(getSalaryMultiplier(const Junior()), closeTo(1.0, 1e-9));
        expect(getSalaryMultiplier(const Middle()), closeTo(1.5, 1e-9));
        expect(getSalaryMultiplier(const Senior()), closeTo(2.5, 1e-9));
        expect(() => CandidateLevel.fromString('lead'), throwsFormatException);
        expect(() => WorkFormat.fromString('onsite'), throwsFormatException);

        const CompanyProfile profile = CompanyProfile(
          id: 'comp_1',
          name: 'NovaTech',
        );
        expect(CompanyProfile.fromJson(profile.toJson()), equals(profile));
        expect(profile.isValid, isTrue);
      },
    );
  });
}
