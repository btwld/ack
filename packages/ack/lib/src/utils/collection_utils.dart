import '../common_types.dart';

/// Maximum number of list or map containers on one path through parse input.
const maxInputCollectionDepth = 100;

/// Checks depth before any parser or collection copy recurses into the input.
bool exceedsInputCollectionDepth(Object? value, [int depth = 0]) {
  final children = switch (value) {
    List<Object?>() => value,
    Map<Object?, Object?>() => value.values,
    _ => null,
  };
  return children != null &&
      (depth == maxInputCollectionDepth ||
          children.any(
            (child) => exceedsInputCollectionDepth(child, depth + 1),
          ));
}

/// Returns a detached, recursively unmodifiable snapshot of [value].
///
/// Nested maps, lists, and sets are copied without validating their contents.
JsonMap deepUnmodifiableJsonMap(JsonMap value) =>
    Map<String, Object?>.unmodifiable(
      value.map((key, item) => MapEntry(key, deepUnmodifiableCopy(item))),
    );

/// Returns a detached, recursively unmodifiable snapshot of [value].
///
/// Maps retain their keys while their values are copied. Lists and sets are
/// copied recursively. Other objects, including opaque codec values, retain
/// their identity. This does not validate data; schemas still validate it at
/// parse and encode boundaries. Inputs must be acyclic.
Object? deepUnmodifiableCopy(Object? value) {
  if (value is Map) {
    if (value.keys.every((key) => key is String)) {
      return Map<String, Object?>.unmodifiable(
        value.map(
          (key, item) => MapEntry(key as String, deepUnmodifiableCopy(item)),
        ),
      );
    }

    return Map<Object?, Object?>.unmodifiable(
      value.map((key, item) => MapEntry(key, deepUnmodifiableCopy(item))),
    );
  }
  if (value is List) {
    return List<Object?>.unmodifiable(value.map(deepUnmodifiableCopy));
  }
  if (value is Set) {
    return Set<Object?>.unmodifiable(value.map(deepUnmodifiableCopy));
  }

  return value;
}

/// Performs deep equality comparison between two values.
///
/// This function recursively compares:
/// - JSON numbers by numeric value (`1` and `1.0` are equal)
/// - Other primitives using standard equality
/// - Lists by comparing each element in order
/// - Maps by comparing keys and values
/// - Sets by comparing elements (order-independent)
///
/// Returns `true` if the values are structurally equal, `false` otherwise.
/// Collection wrappers and numeric runtime representations do not affect
/// equality. Other scalar values preserve their concrete types.
bool deepEquals(Object? a, Object? b) {
  // Fast path: identical objects or both null
  if (identical(a, b)) return true;

  // dart2js does not preserve the VM's int/double representation boundary.
  // Compare numbers by value so equality is stable across platforms.
  if (a is num || b is num) return a is num && b is num && a == b;
  if (a is String || b is String) return a is String && b is String && a == b;

  // Handle Lists
  if (a is List || b is List) {
    if (a is! List || b is! List) return false;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!deepEquals(a[i], b[i])) return false;
    }

    return true;
  }

  // Handle Sets (order-independent comparison)
  if (a is Set || b is Set) {
    if (a is! Set || b is! Set) return false;
    if (a.length != b.length) return false;
    final unmatched = b.toList();
    for (final itemA in a) {
      var matchIndex = -1;
      for (var i = 0; i < unmatched.length; i++) {
        if (deepEquals(itemA, unmatched[i])) {
          matchIndex = i;
          break;
        }
      }
      if (matchIndex == -1) return false;
      unmatched.removeAt(matchIndex);
    }

    return true;
  }

  // Handle Maps
  if (a is Map || b is Map) {
    if (a is! Map || b is! Map) return false;
    if (a.length != b.length) return false;
    // Index ordinary JSON objects by their string keys. Maps with structural
    // keys or equivalent keys in an identity map retain deep key matching.
    final lookup = <String, Object?>{};
    for (final entry in b.entries) {
      final key = entry.key;
      if (key is! String || lookup.containsKey(key)) break;
      lookup[key] = entry.value;
    }
    if (lookup.length == b.length) {
      for (final entry in a.entries) {
        final key = entry.key;
        if (key is! String ||
            !lookup.containsKey(key) ||
            !deepEquals(entry.value, lookup.remove(key))) {
          return false;
        }
      }
      return true;
    }
    final unmatched = b.entries.toList();
    for (final entryA in a.entries) {
      var matchIndex = -1;
      for (var i = 0; i < unmatched.length; i++) {
        final entryB = unmatched[i];
        if (deepEquals(entryA.key, entryB.key) &&
            deepEquals(entryA.value, entryB.value)) {
          matchIndex = i;
          break;
        }
      }
      if (matchIndex == -1) return false;
      unmatched.removeAt(matchIndex);
    }

    return true;
  }

  // Handle other Iterables (not List or Set)
  if (a is Iterable || b is Iterable) {
    if (a is! Iterable || b is! Iterable) return false;
    final iterA = a.iterator;
    final iterB = b.iterator;
    while (iterA.moveNext()) {
      if (!iterB.moveNext()) return false;
      if (!deepEquals(iterA.current, iterB.current)) return false;
    }

    return !iterB.moveNext(); // Ensure b has no more elements
  }

  // Preserve concrete types for non-numeric scalar values.
  if (a.runtimeType != b.runtimeType) return false;
  return a == b;
}

/// Computes a hash code for [value] that is consistent with [deepEquals].
///
/// Generated Ack models and unique-item constraints share this helper so
/// collection equality and hashing stay aligned. The function assumes acyclic
/// inputs such as JSON-derived data; cyclic structures overflow the stack.
int deepHashCode(Object? value) {
  if (value == null) return Object.hash(null, null);

  // Dart numeric equality guarantees equal hash codes across int and double
  // representations, so use one type tag for every numeric value.
  if (value is num) return Object.hash('ack:number', value);
  if (value is String) return Object.hash(String, value);

  if (value is! Iterable && value is! Map) {
    return Object.hash(value.runtimeType, value);
  }

  if (value is List) {
    var hash = Object.hash('ack:list', value.length);
    for (final item in value) {
      hash = Object.hash(hash, deepHashCode(item));
    }

    return hash;
  }

  if (value is Set) {
    // Use XOR with bit mixing for order-independent hashing with better
    // collision resistance than simple sum.
    var combined = 0;
    for (final item in value) {
      final h = deepHashCode(item);
      combined ^= h ^ (h >>> 16);
    }

    return Object.hash('ack:set', value.length, combined);
  }

  if (value is Map) {
    // Use XOR with bit mixing for order-independent hashing.
    var combined = 0;
    for (final entry in value.entries) {
      final keyHash = deepHashCode(entry.key);
      final valueHash = deepHashCode(entry.value);
      final entryHash = Object.hash(keyHash, valueHash);
      combined ^= entryHash ^ (entryHash >>> 16);
    }

    return Object.hash('ack:map', value.length, combined);
  }

  if (value is Iterable) {
    var hash = Object.hash('ack:iterable', 0);
    for (final item in value) {
      hash = Object.hash(hash, deepHashCode(item));
    }

    return hash;
  }

  return Object.hash(value.runtimeType, value.hashCode);
}
