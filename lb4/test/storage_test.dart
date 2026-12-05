/// Модульні тести файлового JSON-сховища та потокового читання текстових файлів.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:vacancy_registry/vacancy_registry.dart';

Vacancy _sampleVacancy({
  required String id,
  required String company,
  required CandidateLevel level,
  required int minSalary,
  required int maxSalary,
  WorkFormat workFormat = WorkFormat.remote,
}) {
  return Vacancy(
    id: id,
    company: company,
    position: 'Dart Engineer',
    technologyStack: const <String>['Dart', 'Shelf'],
    level: level,
    minSalary: minSalary,
    maxSalary: maxSalary,
    publishedAt: DateTime.utc(2026, 10, 1),
    workFormat: workFormat,
  );
}

/// Точка входу тестів файлового сховища.
void main() {
  group('VacancyFileStorage', () {
    late Directory tempDir;
    late VacancyFileStorage storage;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('vacancy_storage_test_');
      storage = VacancyFileStorage(
        dataDirectory: tempDir.path,
        fileName: 'registry.json',
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'зберігає та зчитує JSON-файл за шляхом, побудованим через p.join',
      () async {
        expect(
          storage.jsonFilePath,
          equals(p.join(tempDir.path, 'registry.json')),
        );
        expect(await storage.loadVacancies(), isEmpty);

        final List<Vacancy> seed = <Vacancy>[
          _sampleVacancy(
            id: 'v1',
            company: 'NovaTech',
            level: const Middle(),
            minSalary: 2000,
            maxSalary: 3000,
          ),
          _sampleVacancy(
            id: 'v2',
            company: 'CloudWay',
            level: const Senior(),
            minSalary: 3500,
            maxSalary: 5000,
            workFormat: WorkFormat.hybrid,
          ),
        ];

        await storage.saveVacancies(seed);
        final List<Vacancy> loaded = await storage.loadVacancies();

        expect(loaded, equals(seed));
        expect(await storage.findById('v2'), equals(seed[1]));
        expect(await storage.findById('missing'), isNull);
      },
    );

    test('потоково читає великий текстовий CSV-файл через openRead та LineSplitter', () async {
      final String largeCsvPath = storage.resolvePathInDataDir(
        'large_feed.csv',
      );

      final StringBuffer buffer = StringBuffer()
        ..writeln('# Великий лог-файл вакансій для потокового тесту')
        ..writeln('Company,Position,TechnologyStack,Level,Salary,PublishedAt');

      for (int i = 1; i <= 2500; i++) {
        buffer.writeln(
          'Company$i,Developer $i,Dart|Flutter,Middle,\$2000-\$3000,2026-10-15',
        );
      }
      buffer
        ..writeln('BrokenRowWithoutEnoughColumns,Dev,Dart')
        ..writeln('FutureCo,Lead,Dart,Senior,\$4000-\$5000,2099-05-01');

      await File(largeCsvPath).writeAsString(buffer.toString());

      final CsvImportReport report = await storage.importCsvStream(
        largeCsvPath,
        now: DateTime.utc(2026, 12, 1),
      );

      expect(report.processedLines, equals(2502));
      expect(report.importedCount, equals(2500));
      expect(report.rejectedCount, equals(2));
      expect(await storage.loadVacancies(), hasLength(2500));
    });

    test(
      'filterVacancies фільтрує за рівнем, форматом, зарплатою та компанією',
      () async {
        await storage.saveVacancies(<Vacancy>[
          _sampleVacancy(
            id: '1',
            company: 'NovaTech',
            level: const Junior(),
            minSalary: 900,
            maxSalary: 1400,
            workFormat: WorkFormat.office,
          ),
          _sampleVacancy(
            id: '2',
            company: 'NovaLabs',
            level: const Senior(),
            minSalary: 3800,
            maxSalary: 5200,
            workFormat: WorkFormat.remote,
          ),
          _sampleVacancy(
            id: '3',
            company: 'CloudWay',
            level: const Senior(),
            minSalary: 2800,
            maxSalary: 3400,
            workFormat: WorkFormat.remote,
          ),
        ]);

        final List<Vacancy> filtered = await storage.filterVacancies(
          level: const Senior(),
          workFormat: WorkFormat.remote,
          minSalary: 4000,
          companyQuery: 'nova',
        );

        expect(filtered, hasLength(1));
        expect(filtered.single.id, equals('2'));
      },
    );
  });
}
