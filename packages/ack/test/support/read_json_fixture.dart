import 'dart:convert';

import 'read_fixture_text_vm.dart'
    if (dart.library.js_interop) 'read_fixture_text_browser.dart';

/// Reads an existing fixture by path relative to the package root.
Future<Object?> readJsonFixture(String path) async =>
    jsonDecode(await readFixtureText(path));
