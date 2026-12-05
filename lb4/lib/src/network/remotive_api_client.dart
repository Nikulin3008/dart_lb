/// Мережевий клієнт для отримання ІТ-вакансій із публічного Remotive REST API.
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/candidate_level.dart';
import '../models/vacancy.dart';
import '../models/work_format.dart';

/// Закрита ієрархія помилок під час звернення до зовнішнього REST API.
sealed class RemotiveApiException implements Exception {
  /// Базовий конструктор помилки API з людиночитаним [message].
  const RemotiveApiException(this.message);

  /// Опис причини відмови.
  final String message;

  @override
  String toString() => message;
}

/// Рівень 1: відмова мережевого з'єднання або транспортного рівня ([SocketException], [http.ClientException]).
final class NetworkApiException extends RemotiveApiException {
  /// Створює помилку мережевого рівня.
  const NetworkApiException(super.message, {this.cause});

  /// Першопричина мережевого збою.
  final Object? cause;
}

/// Рівень 2: сервер відповів HTTP-статусом за межами діапазону `200..299`.
final class HttpStatusApiException extends RemotiveApiException {
  /// Створює помилку неуспішного HTTP-статусу [statusCode].
  const HttpStatusApiException({
    required this.statusCode,
    required String message,
  }) : super(message);

  /// Отриманий HTTP-код відповіді сервера.
  final int statusCode;
}

/// Рівень 3: пошкоджений JSON або неочікувана структура відповіді API ([FormatException]).
final class ResponseFormatApiException extends RemotiveApiException
    implements FormatException {
  /// Створює помилку формату даних відповіді API.
  const ResponseFormatApiException(super.message, {this.source, this.offset});

  @override
  final Object? source;

  @override
  final int? offset;
}

/// HTTP-клієнт для завантаження віддалених вакансій з відкритого Remotive API.
class RemotiveApiClient {
  /// Створює клієнт Remotive API.
  ///
  /// За допомогою [clientFactory] можна підмінити створення [http.Client] у модульних тестах.
  RemotiveApiClient({http.Client Function()? clientFactory, Uri? endpoint})
    : _clientFactory = clientFactory ?? http.Client.new,
      _endpoint = endpoint ?? Uri.parse(defaultEndpointUrl);

  /// Базова публічна адреса Remotive API без ключа авторизації.
  static const String defaultEndpointUrl =
      'https://remotive.com/api/remote-jobs';

  final http.Client Function() _clientFactory;
  final Uri _endpoint;

  /// Виконує `GET`-запит до Remotive API та перетворює отримані записи на список [Vacancy].
  ///
  /// Екземпляр [http.Client] гарантовано закривається у блоці `finally`.
  /// Обробляє три рівні відмов:
  /// - [NetworkApiException] для [SocketException] та [http.ClientException];
  /// - [HttpStatusApiException] для статусів поза `200..299`;
  /// - [ResponseFormatApiException] (реалізує [FormatException]) для некоректного JSON або схеми.
  Future<List<Vacancy>> fetchVacancies({int limit = 5}) async {
    if (limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'Ліміт має бути більшим за 0.');
    }

    final http.Client client = _clientFactory();
    try {
      final Uri requestUri = _endpoint.replace(
        queryParameters: <String, String>{
          ..._endpoint.queryParameters,
          'limit': '$limit',
        },
      );

      final http.Response response;
      try {
        response = await client.get(
          requestUri,
          headers: const <String, String>{'Accept': 'application/json'},
        );
      } on SocketException catch (error) {
        throw NetworkApiException(
          'Мережева помилка під час з\'єднання з Remotive API: ${error.message}',
          cause: error,
        );
      } on http.ClientException catch (error) {
        throw NetworkApiException(
          'Помилка HTTP-клієнта під час запиту до Remotive API: ${error.message}',
          cause: error,
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpStatusApiException(
          statusCode: response.statusCode,
          message:
              'Remotive API повернув неуспішний HTTP-статус: ${response.statusCode}.',
        );
      }

      try {
        return _parseRemotivePayload(response.body, maxCount: limit);
      } on FormatException catch (error) {
        if (error is ResponseFormatApiException) {
          rethrow;
        }
        throw ResponseFormatApiException(
          'Помилка розбору даних Remotive API: ${error.message}',
          source: error.source,
          offset: error.offset,
        );
      }
    } finally {
      client.close();
    }
  }

  static List<Vacancy> _parseRemotivePayload(
    String rawBody, {
    required int maxCount,
  }) {
    final Object? decoded = jsonDecode(rawBody);
    if (decoded is! Map<String, Object?>) {
      throw const ResponseFormatApiException(
        'Корінь відповіді Remotive API має бути JSON-об\'єктом.',
      );
    }

    final Object? rawJobs = decoded['jobs'];
    if (rawJobs is! List<Object?>) {
      throw const ResponseFormatApiException(
        'Поле "jobs" у відповіді Remotive API відсутнє або не є списком.',
      );
    }

    final List<Vacancy> result = <Vacancy>[];
    for (final Object? entry in rawJobs) {
      if (result.length >= maxCount) {
        break;
      }
      if (entry is! Map<String, Object?>) {
        throw const ResponseFormatApiException(
          'Елемент масиву "jobs" у Remotive API має бути JSON-об\'єктом.',
        );
      }
      result.add(_mapRemotiveJob(entry));
    }
    return result;
  }

  static Vacancy _mapRemotiveJob(Map<String, Object?> job) {
    final Object? rawId = job['id'];
    final String id = switch (rawId) {
      final int numericId => 'remotive_$numericId',
      final String textId when textId.trim().isNotEmpty =>
        'remotive_${textId.trim()}',
      _ => throw const ResponseFormatApiException(
        'Поле "id" вакансії Remotive має бути числом або непорожнім рядком.',
      ),
    };

    final Object? rawCompany = job['company_name'];
    if (rawCompany is! String || rawCompany.trim().isEmpty) {
      throw const ResponseFormatApiException(
        'Поле "company_name" вакансії Remotive має бути непорожнім рядком.',
      );
    }

    final Object? rawTitle = job['title'];
    if (rawTitle is! String || rawTitle.trim().isEmpty) {
      throw const ResponseFormatApiException(
        'Поле "title" вакансії Remotive має бути непорожнім рядком.',
      );
    }

    final List<String> stack = _extractTags(job);
    final CandidateLevel level = _inferCandidateLevel(rawTitle, stack);

    final Object? rawSalary = job['salary'];
    if (rawSalary != null && rawSalary is! String) {
      throw const ResponseFormatApiException(
        'Поле "salary" вакансії Remotive має бути рядком або null.',
      );
    }
    final String salaryText = rawSalary is String ? rawSalary : '';
    final (int minSalary, int maxSalary) = _extractSalaryRange(
      salaryText,
      level,
    );

    final Object? rawPublishedAt = job['publication_date'];
    if (rawPublishedAt is! String || rawPublishedAt.trim().isEmpty) {
      throw const ResponseFormatApiException(
        'Поле "publication_date" вакансії Remotive має бути рядком дати.',
      );
    }
    final DateTime? publishedAt = DateTime.tryParse(rawPublishedAt.trim());
    if (publishedAt == null) {
      throw ResponseFormatApiException(
        'Некоректна дата публікації у Remotive API: "$rawPublishedAt".',
      );
    }

    final Object? rawLocation = job['candidate_required_location'];
    final WorkFormat workFormat =
        rawLocation is String && rawLocation.toLowerCase().contains('hybrid')
        ? WorkFormat.hybrid
        : WorkFormat.remote;

    return Vacancy(
      id: id,
      company: rawCompany.trim(),
      position: rawTitle.trim(),
      technologyStack: List<String>.unmodifiable(stack),
      level: level,
      minSalary: minSalary,
      maxSalary: maxSalary,
      publishedAt: publishedAt,
      workFormat: workFormat,
    );
  }

  static List<String> _extractTags(Map<String, Object?> job) {
    final Object? rawTags = job['tags'];
    final List<String> tags = <String>[];

    if (rawTags != null) {
      if (rawTags is! List<Object?>) {
        throw const ResponseFormatApiException(
          'Поле "tags" вакансії Remotive має бути списком рядків.',
        );
      }
      for (final Object? tag in rawTags) {
        if (tag is! String) {
          throw const ResponseFormatApiException(
            'Кожен елемент у "tags" має бути рядком.',
          );
        }
        final String trimmed = tag.trim();
        if (trimmed.isNotEmpty) {
          tags.add(trimmed);
        }
      }
    }

    if (tags.isNotEmpty) {
      return tags.take(6).toList(growable: false);
    }

    final Object? rawCategory = job['category'];
    if (rawCategory is String && rawCategory.trim().isNotEmpty) {
      return <String>[rawCategory.trim()];
    }
    return const <String>['Remote'];
  }

  static CandidateLevel _inferCandidateLevel(String title, List<String> tags) {
    final String combined =
        '${title.toLowerCase()} ${tags.join(' ').toLowerCase()}';
    if (combined.contains('senior') ||
        combined.contains('lead') ||
        combined.contains('principal') ||
        combined.contains('staff')) {
      return const Senior();
    }
    if (combined.contains('junior') ||
        combined.contains('entry') ||
        combined.contains('intern')) {
      return const Junior();
    }
    return const Middle();
  }

  static (int, int) _extractSalaryRange(
    String salaryText,
    CandidateLevel level,
  ) {
    final Iterable<RegExpMatch> matches = RegExp(
      r'(\d[\d,]*)(\s*k)?',
      caseSensitive: false,
    ).allMatches(salaryText);

    final List<int> parsedValues = <int>[];
    for (final RegExpMatch match in matches) {
      final String? digits = match.group(1)?.replaceAll(',', '');
      final int? baseNumber = int.tryParse(digits ?? '');
      if (baseNumber == null || baseNumber <= 0) {
        continue;
      }
      final bool hasKMultiplier = match.group(2) != null;
      final int normalized = hasKMultiplier ? baseNumber * 1000 : baseNumber;
      final int monthly = normalized > 20000 ? (normalized ~/ 12) : normalized;
      if (monthly >= 300) {
        parsedValues.add(monthly);
      }
    }

    if (parsedValues.length >= 2) {
      final int first = parsedValues[0];
      final int second = parsedValues[1];
      return first <= second ? (first, second) : (second, first);
    }
    if (parsedValues.length == 1) {
      final int single = parsedValues[0];
      return (single, single + 500);
    }

    return switch (level) {
      Junior() => (1000, 1600),
      Middle() => (2200, 3500),
      Senior() => (4000, 6000),
    };
  }
}
