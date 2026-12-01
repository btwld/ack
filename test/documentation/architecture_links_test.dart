import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('architecture links point to existing headings', () {
    final document = File('ARCHITECTURE.md').readAsStringSync();
    final headings = RegExp(r'^## (.+)$', multiLine: true).allMatches(document);
    final anchors = {
      for (final heading in headings)
        heading[1]!
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9 _-]'), '')
            .replaceAll(' ', '-'),
    };
    final links = RegExp(r'\]\(#([^)]+)\)').allMatches(document);
    final broken = [
      for (final link in links)
        if (!anchors.contains(link[1])) link[1],
    ];

    expect(broken, isEmpty);
  });
}
