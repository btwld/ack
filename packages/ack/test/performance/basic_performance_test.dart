import 'package:ack/ack.dart';
import 'package:test/test.dart';

import '../support/measure.dart';

void main() {
  group('Basic Performance Tests', () {
    test('should validate simple schemas quickly', () {
      final schema = Ack.object({
        'name': Ack.string(),
        'age': Ack.integer().min(0).max(150),
        'email': Ack.string().email(),
      });

      final data = {'name': 'John Doe', 'age': 30, 'email': 'john@example.com'};

      // Warm up
      for (int i = 0; i < 100; i++) {
        schema.parse(data);
      }

      // Measure
      final stopwatch = Stopwatch()..start();
      const iterations = 10000;

      for (int i = 0; i < iterations; i++) {
        schema.parse(data);
      }

      stopwatch.stop();

      final avgMicroseconds = stopwatch.elapsedMicroseconds / iterations;
      print(
        'Simple schema validation: ${avgMicroseconds.toStringAsFixed(2)}μs per validation',
      );

      // Should be fast - less than 100 microseconds per validation
      expect(avgMicroseconds, lessThan(100));
    });

    test('should validate large arrays efficiently', () {
      final schema = Ack.list(
        Ack.object({
          'id': Ack.string().uuid(),
          'name': Ack.string(),
          'active': Ack.boolean(),
        }),
      );

      // Create large array
      final largeArray = List.generate(
        1000,
        (i) => {
          'id':
              '550e8400-e29b-41d4-a716-446655440${i.toString().padLeft(3, '0')}',
          'name': 'Item $i',
          'active': i % 2 == 0,
        },
      );

      final stopwatch = Stopwatch()..start();
      schema.parse(largeArray);
      stopwatch.stop();

      print(
        'Large array (1000 items) validation: ${stopwatch.elapsedMilliseconds}ms',
      );

      // Should complete in reasonable time (less than 100ms)
      expect(stopwatch.elapsedMilliseconds, lessThan(100));
    });

    test('list validation scales with the item count', () {
      final schema = Ack.list(
        Ack.object({'name': Ack.string(), 'active': Ack.boolean()}),
      );
      double timeFor(int count) {
        final items = List.generate(
          count,
          (i) => {'name': 'Item $i', 'active': i.isEven},
        );
        return measure(() => schema.parse(items));
      }

      // Ten times the items. A quadratic step would take 100 times as long.
      expect(timeFor(10000) / timeFor(1000), lessThan(30));
    });

    test('object validation scales with the field count', () {
      double timeFor(int count) {
        final schema = Ack.object({
          for (var i = 0; i < count; i++)
            'field$i': Ack.string().minLength(1).maxLength(100),
        });
        final data = {for (var i = 0; i < count; i++) 'field$i': 'value$i'};
        return measure(() => schema.parse(data));
      }

      // Ten times the fields. A quadratic step would take 100 times as long.
      expect(timeFor(5000) / timeFor(500), lessThan(60));
    });
  });
}
