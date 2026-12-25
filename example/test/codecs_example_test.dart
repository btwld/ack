import 'package:ack_example/codecs_example.dart';
import 'package:test/test.dart';

void main() {
  group('Codec examples', () {
    test('built-in codecs convert between wire and Dart values', () {
      final wire = {
        'name': 'Launch',
        'startsAt': '2026-01-01T09:00:00.000Z',
        'due': '2026-01-01',
        'website': 'https://example.com',
        'timeout': 5000,
        'priority': 'high',
      };
      final event = eventSchema.parse(wire)!;

      expect(event, {
        'name': 'Launch',
        'startsAt': DateTime.utc(2026, 1, 1, 9),
        'due': DateTime(2026),
        'website': Uri.parse('https://example.com'),
        'timeout': const Duration(milliseconds: 5000),
        'priority': Priority.high,
      });
      expect(eventSchema.encode(event), wire);
      // The fraction of a second is optional on the wire.
      expect(
        eventSchema.parse({...wire, 'startsAt': '2026-01-01T09:00:00Z'}),
        event,
      );
    });

    test('custom codec round-trips in both directions', () {
      expect(tagsCodec.parse('dart,flutter,ack'), ['dart', 'flutter', 'ack']);
      expect(tagsCodec.encode(['dart', 'flutter', 'ack']), 'dart,flutter,ack');
    });
  });
}
