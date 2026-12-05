/// Модульні тести HTTP-сервісу (`shelf` + `shelf_router`) та консольного CLI.
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:vacancy_registry/vacancy_registry.dart';

/// Точка входу тестів HTTP-сервісу та CLI.
void main() {
  final DateTime fixedNow = DateTime.utc(2026, 12, 1);

  group('VacancyHttpService', () {
    test(
      'GET /items підтримує фільтрацію, JSON-заголовок та middleware логування',
      () async {
        final Directory tempDir = await Directory.systemTemp.createTemp(
          'vacancy_http_get_',
        );
        addTearDown(() async => tempDir.delete(recursive: true));

        final VacancyFileStorage storage = VacancyFileStorage(
          dataDirectory: tempDir.path,
        );
        await storage.saveVacancies(<Vacancy>[
          Vacancy(
            id: 'j1',
            company: 'PixelForge',
            position: 'Junior Dev',
            technologyStack: const <String>['Dart'],
            level: const Junior(),
            minSalary: 1000,
            maxSalary: 1500,
            publishedAt: DateTime.utc(2026, 10, 1),
          ),
          Vacancy(
            id: 's1',
            company: 'NovaTech',
            position: 'Senior Backend',
            technologyStack: const <String>['Dart', 'Shelf'],
            level: const Senior(),
            minSalary: 3500,
            maxSalary: 5000,
            publishedAt: DateTime.utc(2026, 10, 5),
          ),
        ]);

        final List<String> logs = <String>[];
        final VacancyHttpService service = VacancyHttpService(
          storage: storage,
          clock: () => fixedNow,
          logger: (String message, bool _) => logs.add(message),
        );
        final Handler handler = service.handler;

        final Response response = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost/items?level=senior&minSalary=4000'),
          ),
        );

        expect(response.statusCode, equals(200));
        expect(
          response.headers['content-type'],
          equals('application/json; charset=utf-8'),
        );
        expect(logs, isNotEmpty);

        final Object? decoded = jsonDecode(await response.readAsString());
        expect(decoded, isA<List<Object?>>());
        final List<Object?> items = decoded as List<Object?>;
        expect(items, hasLength(1));
        expect((items.single as Map<String, Object?>)['id'], equals('s1'));
      },
    );

    test(
      'GET /items/<id> та /vacancies/<id> повертають 200 або 404 Not Found',
      () async {
        final Directory tempDir = await Directory.systemTemp.createTemp(
          'vacancy_http_id_',
        );
        addTearDown(() async => tempDir.delete(recursive: true));

        final VacancyFileStorage storage = VacancyFileStorage(
          dataDirectory: tempDir.path,
        );
        await storage.saveVacancies(<Vacancy>[
          Vacancy(
            id: 'vac_42',
            company: 'CloudWay',
            position: 'Middle Dart Dev',
            technologyStack: const <String>['Dart'],
            level: const Middle(),
            minSalary: 2200,
            maxSalary: 3100,
            publishedAt: DateTime.utc(2026, 11, 1),
          ),
        ]);

        final Handler handler = VacancyHttpService(
          storage: storage,
          clock: () => fixedNow,
          logger: (String _, bool _) {},
        ).handler;

        final Response okResponse = await handler(
          Request('GET', Uri.parse('http://localhost/vacancies/vac_42')),
        );
        expect(okResponse.statusCode, equals(200));
        expect(
          okResponse.headers['content-type'],
          equals('application/json; charset=utf-8'),
        );

        final Response missingResponse = await handler(
          Request('GET', Uri.parse('http://localhost/items/unknown_id')),
        );
        expect(missingResponse.statusCode, equals(404));
        expect(
          missingResponse.headers['content-type'],
          equals('application/json; charset=utf-8'),
        );
      },
    );

    test('POST /items створює запис (201) або повертає 400 Bad Request для невалідних даних', () async {
      final Directory tempDir = await Directory.systemTemp.createTemp(
        'vacancy_http_post_',
      );
      addTearDown(() async => tempDir.delete(recursive: true));

      final VacancyFileStorage storage = VacancyFileStorage(
        dataDirectory: tempDir.path,
      );
      final Handler handler = VacancyHttpService(
        storage: storage,
        clock: () => fixedNow,
        logger: (String _, bool _) {},
      ).handler;

      final String validPayload = jsonEncode(<String, Object?>{
        'id': 'post_1',
        'company': 'DataPulse',
        'position': 'Dart API Engineer',
        'technologyStack': <String>['Dart', 'Shelf'],
        'level': 'middle',
        'minSalary': 2400,
        'maxSalary': 3400,
        'publishedAt': '2026-11-10T10:00:00.000Z',
        'workFormat': 'remote',
      });

      final Response created = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/items'),
          body: validPayload,
        ),
      );
      expect(created.statusCode, equals(201));
      expect(
        created.headers['content-type'],
        equals('application/json; charset=utf-8'),
      );
      expect(await storage.findById('post_1'), isNotNull);

      final String invalidSalaryPayload = jsonEncode(<String, Object?>{
        'id': 'post_bad',
        'company': 'DataPulse',
        'position': 'Broken Salary',
        'technologyStack': <String>['Dart'],
        'level': 'junior',
        'minSalary': 3000,
        'maxSalary': 1000,
        'publishedAt': '2026-11-10T10:00:00.000Z',
      });

      final Response badRequest = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/items'),
          body: invalidSalaryPayload,
        ),
      );
      expect(badRequest.statusCode, equals(400));

      final Response malformedJson = await handler(
        Request('POST', Uri.parse('http://localhost/items'), body: '{broken'),
      );
      expect(malformedJson.statusCode, equals(400));
    });
  });

  group('VacancyCliRunner', () {
    test('команди fetch та list працюють успішно з кодом 0', () async {
      final Directory tempDir = await Directory.systemTemp.createTemp(
        'vacancy_cli_ok_',
      );
      addTearDown(() async => tempDir.delete(recursive: true));

      final StringBuffer out = StringBuffer();
      final StringBuffer err = StringBuffer();
      final RemotiveApiClient mockApi = RemotiveApiClient(
        clientFactory: () => MockClient((http.Request _) async {
          return http.Response(
            jsonEncode(<String, Object?>{
              'jobs': <Object?>[
                <String, Object?>{
                  'id': 501,
                  'title': 'Senior Dart Developer',
                  'company_name': 'RemoteFirst',
                  'tags': <String>['dart'],
                  'publication_date': '2026-11-01T12:00:00',
                  'salary': '\$4500 - \$6000',
                },
              ],
            }),
            200,
          );
        }),
      );

      final VacancyCliRunner runner = VacancyCliRunner(
        out: out,
        err: err,
        apiClient: mockApi,
        clock: () => fixedNow,
      );

      final int fetchExit = await runner.run(<String>[
        '--data-dir',
        tempDir.path,
        'fetch',
        '--limit',
        '1',
      ]);
      expect(fetchExit, equals(0));
      expect(err.toString(), isEmpty);

      out.clear();
      final int listExit = await runner.run(<String>[
        '--data-dir',
        tempDir.path,
        'list',
        '--level',
        'senior',
      ]);
      expect(listExit, equals(0));
      expect(out.toString(), contains('RemoteFirst'));
    });

    test('повертає ненульовий код і пише помилку в stderr при відмові мережі або аргументів', () async {
      final StringBuffer out = StringBuffer();
      final StringBuffer err = StringBuffer();
      final RemotiveApiClient failingApi = RemotiveApiClient(
        clientFactory: () => MockClient((http.Request _) async {
          throw const SocketException('Offline');
        }),
      );

      final VacancyCliRunner runner = VacancyCliRunner(
        out: out,
        err: err,
        apiClient: failingApi,
        clock: () => fixedNow,
      );

      final int networkExit = await runner.run(<String>['fetch']);
      expect(networkExit, isNonZero);
      expect(err.toString(), contains('Мережевий збій'));

      err.clear();
      final int badArgsExit = await runner.run(<String>['--unknown-flag']);
      expect(badArgsExit, equals(VacancyCliRunner.exitUsageError));
      expect(err.toString(), isNotEmpty);
    });
  });
}
