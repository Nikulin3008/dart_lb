/// Точка входу консольного застосунку (CLI) реєстру ІТ-вакансій.
library;

import 'dart:io';

import 'package:vacancy_registry/vacancy_registry.dart';

/// Запускає CLI-раннер з аргументами командного рядка та встановлює [exitCode].
Future<void> main(List<String> arguments) async {
  final VacancyCliRunner runner = VacancyCliRunner();
  exitCode = await runner.run(arguments);
}
