import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

@immutable
final class AckSchemaModelWarning {
  final String code;

  final String message;

  /// Optional location of the warning. The schema-model builder leaves this
  /// null on warnings attached to a node. `AckSchemaModel.allWarnings` fills
  /// in the node's fragment JSON Pointer using RFC 6901 token escaping
  /// without percent-encoding.
  ///
  /// For an explicitly supplied path, `allWarnings` rebases a `#`-prefixed
  /// path to the node's location and passes other values through unchanged.
  final String? path;
  final Map<String, Object?> context;
  const AckSchemaModelWarning({
    required this.code,
    required this.message,
    this.path,
    this.context = const {},
  });

  Map<String, Object?> toJson() => {
    'code': code,
    'message': message,
    if (path != null) 'path': path,
    if (context.isNotEmpty) 'context': context,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AckSchemaModelWarning) return false;

    return code == other.code &&
        message == other.message &&
        path == other.path &&
        const MapEquality<String, Object?>().equals(context, other.context);
  }

  @override
  int get hashCode => Object.hash(
    code,
    message,
    path,
    const MapEquality<String, Object?>().hash(context),
  );
}
