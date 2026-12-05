/// Публічний фасад пакета `vacancy_registry`.
///
/// Експортує моделі предметної області, файлове сховище, клієнт Remotive REST API,
/// CLI-раннер та HTTP-сервіс на базі `shelf`.
library;

export 'src/cli/vacancy_cli_runner.dart';
export 'src/models/candidate_level.dart';
export 'src/models/identifiable.dart';
export 'src/models/vacancy.dart';
export 'src/models/work_format.dart';
export 'src/network/remotive_api_client.dart';
export 'src/server/vacancy_http_service.dart';
export 'src/storage/vacancy_file_storage.dart';
