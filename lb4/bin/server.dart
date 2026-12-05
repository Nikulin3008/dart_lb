/// Точка входу HTTP-сервера реєстру ІТ-вакансій на базі `shelf`.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:vacancy_registry/vacancy_registry.dart';

/// Конфігурує та запускає HTTP-сервер на вказаному хості та порту.
Future<void> main(List<String> arguments) async {
  final ArgParser parser = ArgParser()
    ..addOption(
      'host',
      defaultsTo: '127.0.0.1',
      help: 'IP-адреса або хост для прослуховування.',
    )
    ..addOption(
      'port',
      abbr: 'p',
      defaultsTo: '8080',
      help: 'TCP-порт HTTP-сервера.',
    )
    ..addOption(
      'data-dir',
      abbr: 'd',
      defaultsTo: 'data',
      help: 'Директорія з JSON-файлом вакансій.',
    )
    ..addOption(
      'file',
      abbr: 'f',
      defaultsTo: VacancyFileStorage.defaultJsonFileName,
      help: 'Ім\'я JSON-файлу сховища.',
    )
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Показати довідку запуску HTTP-сервера.',
    );

  final ArgResults results;
  try {
    results = parser.parse(arguments);
  } on ArgParserException catch (error) {
    stderr.writeln('Помилка параметрів запуску сервера: ${error.message}');
    stderr.writeln(parser.usage);
    exitCode = VacancyCliRunner.exitUsageError;
    return;
  }

  if (results.flag('help')) {
    stdout.writeln('Vacancy Registry HTTP Server');
    stdout.writeln(parser.usage);
    return;
  }

  final String host = results.option('host') ?? '127.0.0.1';
  final String rawPort = results.option('port') ?? '8080';
  final int? port = int.tryParse(rawPort);
  if (port == null || port < 0 || port > 65535) {
    stderr.writeln('Некоректний порт: "$rawPort". Очікується число 0..65535.');
    exitCode = VacancyCliRunner.exitUsageError;
    return;
  }

  final String dataDir = results.option('data-dir') ?? 'data';
  final String fileName =
      results.option('file') ?? VacancyFileStorage.defaultJsonFileName;

  final VacancyFileStorage storage = VacancyFileStorage(
    dataDirectory: dataDir,
    fileName: fileName,
  );
  final VacancyHttpService service = VacancyHttpService(storage: storage);

  try {
    final HttpServer server = await shelf_io.serve(service.handler, host, port);
    stdout.writeln(
      'HTTP-сервер запущено: http://${server.address.host}:${server.port}',
    );
    stdout.writeln('Файл даних: ${storage.jsonFilePath}');
  } on SocketException catch (error) {
    stderr.writeln('Не вдалося запустити HTTP-сервер: ${error.message}');
    exitCode = VacancyCliRunner.exitServiceUnavailable;
  }
}
