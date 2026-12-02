import 'package:ack/ack.dart';
import 'package:ack/src/context.dart' show SchemaContextTraversal;
import 'package:test/test.dart';

void main() {
  test('transparent children inherit the pointer and operation', () {
    final schema = Ack.string();
    final root = SchemaContext(
      name: 'root',
      schema: schema,
      value: 'value',
      operation: SchemaOperation.encode,
    );
    final child = root.createChild(
      name: 'a~/b',
      schema: schema,
      value: 'value',
    );
    final wrapper = child.createTransparentChild(
      name: 'wrapper',
      schema: schema,
      value: 'value',
    );

    expect(root.isTransparent, isFalse);
    expect(child.isTransparent, isFalse);
    expect(wrapper.isTransparent, isTrue);
    expect(wrapper.parent, same(child));
    expect(wrapper.path, '#/a~0~1b');
    expect(wrapper.operation, SchemaOperation.encode);
  });
}
