/// Модульні тести мережевого клієнта Remotive API з підміною `http.Client`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:vacancy_registry/vacancy_registry.dart';

final class _TrackingClient extends http.BaseClient {
  _TrackingClient(this._delegate);

  final http.Client _delegate;
  bool isClosed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _delegate.send(request);
  }

  @override
  void close() {
    isClosed = true;
    _delegate.close();
  }
}

/// Точка входу тестів мережевого шару.
void main() {
  group('RemotiveApiClient', () {
    test(
      'успішно парсить 200 OK з Remotive API та закриває http.Client у finally',
      () async {
        final _TrackingClient trackingClient = _TrackingClient(
          MockClient((http.Request request) async {
            expect(request.url.queryParameters['limit'], equals('2'));
            final String body = jsonEncode(<String, Object?>{
              'jobs': <Object?>[
                <String, Object?>{
                  'id': 101,
                  'title': 'Senior Dart & Flutter Engineer',
                  'company_name': 'Acme Remote',
                  'tags': <String>['dart', 'flutter', 'backend'],
                  'publication_date': '2026-11-15T12:00:00',
                  'salary': '\$72,000 - \$96,000',
                  'candidate_required_location': 'Worldwide',
                },
                <String, Object?>{
                  'id': 102,
                  'title': 'Junior QA Automation',
                  'company_name': 'Testify',
                  'tags': <String>[],
                  'category': 'QA',
                  'publication_date': '2026-11-20T08:30:00',
                  'salary': '',
                  'candidate_required_location': 'Hybrid Europe',
                },
              ],
            });
            return http.Response(body, 200);
          }),
        );

        final RemotiveApiClient apiClient = RemotiveApiClient(
          clientFactory: () => trackingClient,
        );

        final List<Vacancy> items = await apiClient.fetchVacancies(limit: 2);

        expect(trackingClient.isClosed, isTrue);
        expect(items, hasLength(2));
        expect(items[0].id, equals('remotive_101'));
        expect(items[0].level, equals(const Senior()));
        expect(items[0].minSalary, equals(6000));
        expect(items[0].maxSalary, equals(8000));
        expect(items[1].id, equals('remotive_102'));
        expect(items[1].level, equals(const Junior()));
        expect(items[1].workFormat, equals(WorkFormat.hybrid));
      },
    );

    test('рівень відмови 1: перехоплює SocketException та ClientException і закриває клієнт', () async {
      final _TrackingClient socketFailingClient = _TrackingClient(
        MockClient((http.Request _) async {
          throw const SocketException('No route to host');
        }),
      );
      final RemotiveApiClient client1 = RemotiveApiClient(
        clientFactory: () => socketFailingClient,
      );

      await expectLater(
        client1.fetchVacancies(),
        throwsA(isA<NetworkApiException>()),
      );
      expect(socketFailingClient.isClosed, isTrue);

      final _TrackingClient httpFailingClient = _TrackingClient(
        MockClient((http.Request _) async {
          throw http.ClientException('Connection reset before full header');
        }),
      );
      final RemotiveApiClient client2 = RemotiveApiClient(
        clientFactory: () => httpFailingClient,
      );

      await expectLater(
        client2.fetchVacancies(),
        throwsA(isA<NetworkApiException>()),
      );
      expect(httpFailingClient.isClosed, isTrue);
    });

    test(
      'рівень відмови 2: кидає HttpStatusApiException для статусів не 2xx',
      () async {
        final _TrackingClient serverErrorClient = _TrackingClient(
          MockClient((http.Request _) async {
            return http.Response('Service Unavailable', 503);
          }),
        );

        final RemotiveApiClient apiClient = RemotiveApiClient(
          clientFactory: () => serverErrorClient,
        );

        await expectLater(
          apiClient.fetchVacancies(),
          throwsA(
            isA<HttpStatusApiException>().having(
              (HttpStatusApiException e) => e.statusCode,
              'statusCode',
              equals(503),
            ),
          ),
        );
        expect(serverErrorClient.isClosed, isTrue);
      },
    );

    test(
      'рівень відмови 3: кидає FormatException при пошкодженому JSON або схемі',
      () async {
        final _TrackingClient brokenJsonClient = _TrackingClient(
          MockClient((http.Request _) async {
            return http.Response('{not-valid-json', 200);
          }),
        );

        final RemotiveApiClient client1 = RemotiveApiClient(
          clientFactory: () => brokenJsonClient,
        );

        await expectLater(client1.fetchVacancies(), throwsFormatException);
        expect(brokenJsonClient.isClosed, isTrue);

        final _TrackingClient wrongSchemaClient = _TrackingClient(
          MockClient((http.Request _) async {
            return http.Response(
              jsonEncode(<String, Object?>{'unexpected': 1}),
              200,
            );
          }),
        );

        final RemotiveApiClient client2 = RemotiveApiClient(
          clientFactory: () => wrongSchemaClient,
        );

        await expectLater(
          client2.fetchVacancies(),
          throwsA(isA<ResponseFormatApiException>()),
        );
        expect(wrongSchemaClient.isClosed, isTrue);
      },
    );
  });
}
