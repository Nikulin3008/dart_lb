/// HTTP-сервіс реєстру вакансій на базі `shelf` та `shelf_router`.
library;

import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../models/candidate_level.dart';
import '../models/vacancy.dart';
import '../models/work_format.dart';
import '../storage/vacancy_file_storage.dart';

/// REST HTTP-сервіс для читання, фільтрації та створення вакансій.
class VacancyHttpService {
  /// Створює HTTP-сервіс поверх файлового сховища [storage].
  ///
  /// Параметр [logger] дозволяє перехоплювати або вимикати логування запитів у тестах.
  VacancyHttpService({
    required this.storage,
    DateTime Function()? clock,
    this.logger,
  }) : _clock = clock ?? DateTime.now;

  /// Канонічний заголовок JSON-відповідей сервісу у кодуванні UTF-8.
  static const Map<String, String> jsonHeaders = <String, String>{
    'content-type': 'application/json; charset=utf-8',
  };

  /// Файлове сховище вакансій.
  final VacancyFileStorage storage;

  /// Необов'язковий обробник логування запитів для middleware `logRequests`.
  final void Function(String message, bool isError)? logger;

  final DateTime Function() _clock;

  /// Повертає сконфігурований [Handler] із middleware логування та маршрутизатором.
  Handler get handler {
    final Router router = Router()
      ..get('/health', _handleHealth)
      ..get('/items', _handleGetItems)
      ..get('/items/<id>', _handleGetItemById)
      ..post('/items', _handleCreateItem)
      ..get('/vacancies', _handleGetItems)
      ..get('/vacancies/<id>', _handleGetItemById)
      ..post('/vacancies', _handleCreateItem);

    return const Pipeline()
        .addMiddleware(logRequests(logger: logger))
        .addMiddleware(_errorHandlingMiddleware)
        .addHandler(router.call);
  }

  Handler _errorHandlingMiddleware(Handler innerHandler) {
    return (Request request) async {
      try {
        return await innerHandler(request);
      } on FormatException catch (error) {
        return _jsonResponse(400, <String, Object?>{'error': error.message});
      } on Object {
        return _jsonResponse(500, const <String, Object?>{
          'error': 'Внутрішня помилка сервера під час обробки запиту.',
        });
      }
    };
  }

  Future<Response> _handleHealth(Request request) async {
    return _jsonResponse(200, const <String, Object?>{'status': 'ok'});
  }

  Future<Response> _handleGetItems(Request request) async {
    final Map<String, String> query = request.url.queryParameters;

    CandidateLevel? level;
    final String? rawLevel = query['level'];
    if (rawLevel != null && rawLevel.trim().isNotEmpty) {
      try {
        level = CandidateLevel.fromString(rawLevel);
      } on FormatException catch (error) {
        return _jsonResponse(400, <String, Object?>{'error': error.message});
      }
    }

    WorkFormat? workFormat;
    final String? rawWorkFormat = query['workFormat'];
    if (rawWorkFormat != null && rawWorkFormat.trim().isNotEmpty) {
      try {
        workFormat = WorkFormat.fromString(rawWorkFormat);
      } on FormatException catch (error) {
        return _jsonResponse(400, <String, Object?>{'error': error.message});
      }
    }

    int? minSalary;
    final String? rawMinSalary = query['minSalary'];
    if (rawMinSalary != null && rawMinSalary.trim().isNotEmpty) {
      minSalary = int.tryParse(rawMinSalary.trim());
      if (minSalary == null || minSalary < 0) {
        return _jsonResponse(400, <String, Object?>{
          'error':
              'Параметр "minSalary" має бути невід\'ємним цілим числом: "$rawMinSalary".',
        });
      }
    }

    final String? companyQuery = query['company'];
    final List<Vacancy> filtered = await storage.filterVacancies(
      level: level,
      workFormat: workFormat,
      minSalary: minSalary,
      companyQuery: companyQuery,
    );

    final List<Map<String, Object?>> payload = filtered
        .map((Vacancy item) => item.toJson())
        .toList(growable: false);
    return _jsonResponse(200, payload);
  }

  Future<Response> _handleGetItemById(Request request, String id) async {
    final String decodedId = Uri.decodeComponent(id).trim();
    final Vacancy? found = await storage.findById(decodedId);
    if (found == null) {
      return _jsonResponse(404, <String, Object?>{
        'error': 'Вакансію з ідентифікатором "$decodedId" не знайдено.',
      });
    }
    return _jsonResponse(200, found.toJson());
  }

  Future<Response> _handleCreateItem(Request request) async {
    final String rawBody = await request.readAsString(utf8);
    if (rawBody.trim().isEmpty) {
      return _jsonResponse(400, const <String, Object?>{
        'error': 'Тіло запиту не може бути порожнім.',
      });
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } on FormatException catch (error) {
      return _jsonResponse(400, <String, Object?>{
        'error': 'Некоректний синтаксис JSON: ${error.message}',
      });
    }

    if (decoded is! Map<String, Object?>) {
      return _jsonResponse(400, const <String, Object?>{
        'error': 'Очікувався JSON-об\'єкт із полями вакансії.',
      });
    }

    final Vacancy vacancy;
    try {
      vacancy = Vacancy.fromJson(decoded);
    } on FormatException catch (error) {
      return _jsonResponse(400, <String, Object?>{'error': error.message});
    }

    final DateTime now = _clock();
    if (!vacancy.isValidAt(now)) {
      return _jsonResponse(400, <String, Object?>{
        'error':
            'Вакансія не пройшла бізнес-валідацію: перевірте діапазон зарплат '
            '(maxSalary >= minSalary > 0) та дату публікації.',
        'details': vacancy.validate(now),
      });
    }

    await storage.upsertVacancies(<Vacancy>[vacancy]);
    return _jsonResponse(201, vacancy.toJson());
  }

  static Response _jsonResponse(int statusCode, Object body) {
    return Response(
      statusCode,
      body: jsonEncode(body),
      headers: jsonHeaders,
      encoding: utf8,
    );
  }
}
