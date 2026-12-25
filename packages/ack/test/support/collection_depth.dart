import 'package:ack/ack.dart';
import 'package:test/test.dart';

/// [depth] nested lists; the innermost one is empty.
List<Object?> nestedList(int depth) {
  var value = <Object?>[];
  for (var i = 1; i < depth; i++) {
    value = [value];
  }
  return value;
}

/// The failure for a collection past the depth limit at [path].
Matcher depthError(String path) => isA<SchemaConstraintsError>()
    .having((error) => error.path, 'path', path)
    .having(
      (error) => error.constraints.single.constraint.constraintKey,
      'constraint key',
      'max_collection_depth',
    );
