import '../utils/collection_utils.dart';
import 'constraint.dart';

/// Validates that all items in a list are unique.
///
/// Uses JSON instance equality to properly detect duplicates in collections
/// and nested structures. In particular, numerically equal JSON numbers such
/// as `1` and `1.0` are duplicates.
final class ListUniqueItemsConstraint<T> extends Constraint<List<T>>
    with Validator<List<T>>, JsonSchemaSpec<List<T>> {
  const ListUniqueItemsConstraint()
    : super(
        constraintKey: 'list_unique_items',
        description: 'All items in the list must be unique.',
      );

  @override
  bool isValid(List<T> value) => hasUniqueJsonItems(value);

  @override
  String buildMessage(List<T> value) => 'List must contain unique items.';

  @override
  Map<String, Object?> toJsonSchema() => {'uniqueItems': true};

  // No additional fields - base class equality is sufficient.
  // Explicitly not overriding == and hashCode as ListUniqueItemsConstraint
  // has no type-specific fields beyond constraintKey and description.
}

/// Returns whether all items in [value] are unique under JSON instance equality.
bool hasUniqueJsonItems(List<Object?> value) {
  if (value.length <= 1) return true;

  final seenByHash = <int, List<Object?>>{};
  for (final item in value) {
    final hash = _jsonInstanceHashCode(item);
    final bucket = seenByHash.putIfAbsent(hash, () => <Object?>[]);
    if (bucket.any((seen) => deepEquals(seen, item))) {
      return false;
    }
    bucket.add(item);
  }

  return true;
}

int _jsonInstanceHashCode(Object? value) {
  if (value == null) return Object.hash('ack:json:null', null);
  if (value is num) return Object.hash('ack:json:number', value);
  if (value is String) return Object.hash('ack:json:string', value);
  if (value is bool) return Object.hash('ack:json:boolean', value);

  if (value is List) {
    var hash = Object.hash('ack:json:list', value.length);
    for (final item in value) {
      hash = Object.hash(hash, _jsonInstanceHashCode(item));
    }
    return hash;
  }

  if (value is Map) {
    var combined = 0;
    for (final entry in value.entries) {
      final keyHash = entry.key is String
          ? Object.hash('ack:json:string', entry.key)
          : deepHashCode(entry.key);
      final entryHash = Object.hash(
        keyHash,
        _jsonInstanceHashCode(entry.value),
      );
      combined ^= entryHash ^ (entryHash >>> 16);
    }
    return Object.hash('ack:json:object', value.length, combined);
  }

  return deepHashCode(value);
}
