import 'dart:io';

Future<String> readFixtureText(String path) => File(path).readAsString();
