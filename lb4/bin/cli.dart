/// Точка входу консольного застосунку (CLI) реєстру ІТ-вакансій.
library;

import 'dart:io';

/// Початкова точка входу CLI.
Future<void> main(List<String> arguments) async {
  stdout.writeln('Vacancy Registry CLI initialized (${arguments.length} args).');
}
