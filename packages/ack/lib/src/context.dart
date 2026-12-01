import 'package:meta/meta.dart';

import 'schemas/schema.dart';
import 'utils/json_utils.dart';

/// Represents the context in which a schema operation is occurring.
@immutable
base class SchemaContext {
  final String name;
  final Object? value;
  final AnyAckSchema schema;
  final SchemaContext? parent;
  final String? pathSegment;

  final bool _omitPathSegment;

  final SchemaOperation operation;

  const SchemaContext({
    required this.name,
    required this.schema,
    required this.value,
    this.parent,
    this.pathSegment,
    this.operation = SchemaOperation.parse,
  }) : _omitPathSegment = false;

  /// Creates an internal wrapper context without adding a JSON Pointer token.
  const SchemaContext._transparent({
    required this.name,
    required this.schema,
    required this.value,
    required SchemaContext this.parent,
    required this.operation,
  }) : pathSegment = null,
       _omitPathSegment = true;

  /// The full JSON Pointer path (RFC 6901) from root to this context.
  String get path {
    if (parent == null) {
      return '#';
    }

    final parentPath = parent!.path;

    if (_omitPathSegment) {
      return parentPath;
    }

    final segment = pathSegment ?? name;
    final escapedSegment = escapeJsonPointerToken(segment);

    return parentPath == '#'
        ? '#/$escapedSegment'
        : '$parentPath/$escapedSegment';
  }

  /// Creates a child context for nested validation.
  ///
  /// The child inherits the parent's [operation] unless overridden.
  @internal
  SchemaContext createChild({
    required String name,
    required AnyAckSchema schema,
    required Object? value,
    String? pathSegment,
    SchemaOperation? operation,
  }) {
    return SchemaContext(
      name: name,
      schema: schema,
      value: value,
      parent: this,
      pathSegment: pathSegment,
      operation: operation ?? this.operation,
    );
  }

  @override
  String toString() {
    final schemaTypeString = schema.schemaTypeName;
    final valueString = value?.toString() ?? 'null';

    return 'SchemaContext(name: "$name", path: "$path", schema: $schemaTypeString, value: "$valueString", operation: ${operation.name})';
  }
}

/// Marks an active lazy invocation separately from other wrapper contexts.
final class _LazyRecursionContext extends SchemaContext {
  const _LazyRecursionContext({
    required super.name,
    required super.schema,
    required super.value,
    required SchemaContext super.parent,
    required super.operation,
    required this.recursionToken,
  }) : super._transparent();

  final Object recursionToken;
}

/// Shared path plumbing for internal wrapper schemas.
@internal
extension SchemaContextTraversal on SchemaContext {
  bool get isTransparent => _omitPathSegment;

  Object? get lazyRecursionToken => switch (this) {
    _LazyRecursionContext(:final recursionToken) => recursionToken,
    _ => null,
  };

  SchemaContext createTransparentChild({
    required String name,
    required AnyAckSchema schema,
    required Object? value,
    SchemaOperation? operation,
    Object? lazyRecursionToken,
  }) {
    final childOperation = operation ?? this.operation;
    if (lazyRecursionToken != null) {
      return _LazyRecursionContext(
        name: name,
        schema: schema,
        value: value,
        parent: this,
        operation: childOperation,
        recursionToken: lazyRecursionToken,
      );
    }
    return SchemaContext._transparent(
      name: name,
      schema: schema,
      value: value,
      parent: this,
      operation: childOperation,
    );
  }
}
