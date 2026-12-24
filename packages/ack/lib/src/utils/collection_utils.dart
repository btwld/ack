import 'dart:collection';

import '../common_types.dart';

/// Maximum number of traversed collections on one path outside lazy recursion.
const maxInputCollectionDepth = 100;

/// Returns an unmodifiable `Map<K, V>` that holds a copy of [other]'s entries.
///
/// Use this instead of `Map<K, V>.unmodifiable(other)`, which does exactly
/// this on the VM. Compiled to JavaScript, that constructor builds the SDK's
/// constant map, which keeps string keys on a JavaScript object and asks that
/// object `hasOwnProperty(key)`. A key named `hasOwnProperty` takes the
/// method's place, and every later lookup on the map throws.
Map<K, V> unmodifiableMapCopy<K, V>(Map<dynamic, dynamic> other) =>
    UnmodifiableMapView<K, V>(Map<K, V>.from(other));

/// Returns a detached, recursively unmodifiable snapshot of [value].
///
/// Nested maps, lists, and sets are copied without validating their contents.
JsonMap deepUnmodifiableJsonMap(JsonMap value) =>
    deepUnmodifiableCopy(value) as JsonMap;

/// Returns a detached, recursively unmodifiable snapshot of [value].
///
/// Maps retain their keys while their values are copied. Lists and sets are
/// copied recursively. Other objects, including opaque codec values, retain
/// their identity. This does not validate data; schemas still validate it at
/// parse and encode boundaries. Inputs must be acyclic and may contain at most
/// 100 nested collections along a path. Throws [ArgumentError] for a cycle or
/// excessive depth.
Object? deepUnmodifiableCopy(Object? value) {
  try {
    return copyInputCollections(value, 0);
  } on CollectionCopyException catch (error) {
    throw ArgumentError(error.toString(), 'value');
  }
}

Object? copyInputCollections(Object? value, int depth) =>
    _CollectionWalker(copy: true, jsonOnly: false).walk(value, depth);

/// Copies a wire value after validation has enforced the schema's own limits.
Object? copyValidatedCollections(Object? value) => _CollectionWalker(
  copy: true,
  jsonOnly: false,
  enforceDepth: false,
).walk(value, 0);

/// Snapshots typed collection defaults and keeps mutable copies private.
DefaultCollectionSnapshot copyDefaultCollections(Object? value) {
  try {
    return _captureDefaultCollections(value, enforceDepth: true);
  } on CollectionCopyException catch (error) {
    throw ArgumentError(error.toString(), 'defaultValue');
  }
}

/// Copies a codec's output when its decoder received a default.
Object? copyDecodedDefaultCollections(Object value) =>
    _captureDefaultCollections(value, enforceDepth: false).value;

DefaultCollectionSnapshot _captureDefaultCollections(
  Object? value, {
  required bool enforceDepth,
}) {
  final walker = _CollectionWalker(
    copy: true,
    jsonOnly: false,
    defaultTypes: true,
    enforceDepth: enforceDepth,
  );
  return DefaultCollectionSnapshot(
    walker.walk(value, 0),
    walker._mutableCopies,
  );
}

final class DefaultCollectionSnapshot {
  const DefaultCollectionSnapshot(this.value, this._mutableCopies);

  final Object? value;
  final Set<Object>? _mutableCopies;

  DefaultCollectionSnapshot detached() =>
      _mutableCopies == null ? this : copyDefaultCollections(value);

  Object? read() => detached().value;

  /// Checks whether validation returned any mutable fallback collections from
  /// this snapshot. Typed list and map schemas replace their own containers
  /// with detached, unmodifiable views during validation.
  bool sharesMutableCollections(Object? result) {
    final mutableCopies = _mutableCopies;
    if (mutableCopies == null) return false;
    final visited = HashSet<Object>.identity();

    bool visit(Object? value) {
      if (mutableCopies.contains(value)) return true;
      final children = switch (value) {
        final List list => list,
        final Set set => set,
        final Map map => map.values,
        _ => null,
      };
      return children != null && visited.add(value!) && children.any(visit);
    }

    return visit(result);
  }
}

final nonJsonCollectionValue = Object();

/// Validates JSON collections and optionally makes an immutable snapshot.
Object? walkJsonCollections(
  Object? value, {
  required bool copy,
  required int depth,
}) => _CollectionWalker(copy: copy, jsonOnly: true).walk(value, depth);

sealed class CollectionCopyException implements Exception {}

final class CollectionCycleException extends CollectionCopyException {
  @override
  String toString() => 'Collection copy encountered a cycle.';
}

final class CollectionDepthException extends CollectionCopyException {
  CollectionDepthException(this.value, this.path);

  final Object value;
  final List<(Object? segment, Object value)> path;

  @override
  String toString() =>
      'Input exceeds the maximum collection depth of $maxInputCollectionDepth.';
}

final class _CollectionWalker {
  _CollectionWalker({
    required this.copy,
    required this.jsonOnly,
    this.defaultTypes = false,
    this.enforceDepth = true,
  });

  final bool copy;
  final bool jsonOnly;
  final bool defaultTypes;
  final bool enforceDepth;
  Set<Object>? _mutableCopies;
  final _active = HashSet<Object>.identity();
  final _completed = HashMap<Object, (int, Object)>.identity();
  final _path = <(Object?, Object)>[];

  Object? walk(Object? value, int depth) {
    if (value is List || value is Map || (!jsonOnly && value is Set)) {
      return _walkCollection(value!, depth);
    }
    if (!jsonOnly ||
        value == null ||
        value is String ||
        value is bool ||
        (value is num && value.isFinite)) {
      return value;
    }
    return nonJsonCollectionValue;
  }

  Object _walkCollection(Object value, int depth) {
    if (enforceDepth && depth >= maxInputCollectionDepth) {
      throw CollectionDepthException(value, List.of(_path));
    }
    // A shared subtree checked at a greater depth also fits at this depth.
    if (_completed[value] case (final checkedDepth, final result)
        when depth <= checkedDepth) {
      return result;
    }
    if (!_active.add(value)) {
      if (jsonOnly) return nonJsonCollectionValue;
      throw CollectionCycleException();
    }
    try {
      final result = switch (value) {
        List() => _walkItems(value, depth, asSet: false),
        Set() => _walkItems(value, depth, asSet: true),
        Map() => _walkMap(value, depth),
        _ => throw StateError('Expected a collection'),
      };
      if (!identical(result, nonJsonCollectionValue)) {
        _completed[value] = (depth, result);
      }
      return result;
    } finally {
      _active.remove(value);
    }
  }

  Object? _walkChild(Object? value, Object? segment, int depth) {
    if (value is! List && value is! Map && (jsonOnly || value is! Set)) {
      return walk(value, depth);
    }
    final collection = value!;
    _path.add((segment, collection));
    try {
      return _walkCollection(collection, depth);
    } finally {
      _path.removeLast();
    }
  }

  Object _walkItems(Iterable<Object?> value, int depth, {required bool asSet}) {
    final items = copy ? <Object?>[] : null;
    var index = 0;
    for (final item in value) {
      final result = _walkChild(item, index++, depth + 1);
      if (identical(result, nonJsonCollectionValue)) {
        return nonJsonCollectionValue;
      }
      items?.add(result);
    }
    if (items == null) return value;
    if (defaultTypes) {
      // Runtime instance schemas can require the collection's element type.
      // Structural list schemas recover their item type during validation.
      return switch (value) {
        Iterable<int>() => _freezeItems<int>(items, asSet: asSet),
        Iterable<double>() => _freezeItems<double>(items, asSet: asSet),
        Iterable<num>() => _freezeItems<num>(items, asSet: asSet),
        Iterable<String>() => _freezeItems<String>(items, asSet: asSet),
        Iterable<bool>() => _freezeItems<bool>(items, asSet: asSet),
        Iterable<DateTime>() => _freezeItems<DateTime>(items, asSet: asSet),
        Iterable<int?>() => _freezeItems<int?>(items, asSet: asSet),
        Iterable<double?>() => _freezeItems<double?>(items, asSet: asSet),
        Iterable<num?>() => _freezeItems<num?>(items, asSet: asSet),
        Iterable<String?>() => _freezeItems<String?>(items, asSet: asSet),
        Iterable<bool?>() => _freezeItems<bool?>(items, asSet: asSet),
        Iterable<DateTime?>() => _freezeItems<DateTime?>(items, asSet: asSet),
        _ => _copyTypedItems(value, items, asSet: asSet),
      };
    }
    return _freezeItems<Object?>(items, asSet: asSet);
  }

  Object _copyTypedItems(
    Iterable<Object?> source,
    List<Object?> items, {
    required bool asSet,
  }) {
    // Virtual copies retain their reified element type. The broad immutable
    // copy still lets structural schemas validate a value whose elements
    // could not all be copied with their source type.
    try {
      if (source is List) {
        final list = source.toList();
        if (list.runtimeType == <Object?>[].runtimeType ||
            list.runtimeType == <dynamic>[].runtimeType) {
          return _freezeItems<Object?>(items, asSet: false);
        }
        for (var index = 0; index < items.length; index++) {
          list[index] = items[index];
        }
        (_mutableCopies ??= HashSet<Object>.identity()).add(list);
        return list;
      }
      final set = (source as Set).toSet();
      set.clear();
      for (final item in items) {
        set.add(item);
      }
      (_mutableCopies ??= HashSet<Object>.identity()).add(set);
      return set;
    } on TypeError {
      return _freezeItems<Object?>(items, asSet: asSet);
    }
  }

  Object _freezeItems<E>(List<Object?> items, {required bool asSet}) => asSet
      ? Set<E>.unmodifiable(items.cast<E>())
      : List<E>.unmodifiable(items);

  Object _walkMap(Map<Object?, Object?> value, int depth) {
    // Only the walker can access these buffers. The JSON snapshot can
    // expose read-only views without making another copy of every entry.
    final Map<Object?, Object?>? entries = !copy
        ? null
        : jsonOnly
        ? <String, Object?>{}
        : <Object?, Object?>{};
    var stringKeys = true;
    for (final MapEntry(:key, :value) in value.entries) {
      if (key is! String) {
        if (jsonOnly) return nonJsonCollectionValue;
        stringKeys = false;
      }
      final result = _walkChild(value, key, depth + 1);
      if (identical(result, nonJsonCollectionValue)) {
        return nonJsonCollectionValue;
      }
      entries?[key] = result;
    }
    if (entries == null) return value;
    if (jsonOnly) {
      return UnmodifiableMapView(entries as Map<String, Object?>);
    }
    if (defaultTypes) {
      if (entries.isEmpty) return const <Never, Never>{};
      if (value is Map<String, Object?>) {
        return _freezeDefaultMap(value, entries);
      }
      if (value is Map<int, Object?>) {
        return _freezeDefaultMap(value, entries);
      }
    }
    return stringKeys
        ? unmodifiableMapCopy<String, Object?>(entries.cast<String, Object?>())
        : unmodifiableMapCopy<Object?, Object?>(entries);
  }

  Map<K, Object?> _freezeDefaultMap<K>(
    Map<K, Object?> source,
    Map<Object?, Object?> entries,
  ) => switch (source) {
    Map<K, int>() => unmodifiableMapCopy<K, int>(entries.cast<K, int>()),
    Map<K, double>() => unmodifiableMapCopy<K, double>(
      entries.cast<K, double>(),
    ),
    Map<K, num>() => unmodifiableMapCopy<K, num>(entries.cast<K, num>()),
    Map<K, bool>() => unmodifiableMapCopy<K, bool>(entries.cast<K, bool>()),
    Map<K, String>() => unmodifiableMapCopy<K, String>(
      entries.cast<K, String>(),
    ),
    Map<K, DateTime>() => unmodifiableMapCopy<K, DateTime>(
      entries.cast<K, DateTime>(),
    ),
    Map<K, Uri>() => unmodifiableMapCopy<K, Uri>(entries.cast<K, Uri>()),
    Map<K, Duration>() => unmodifiableMapCopy<K, Duration>(
      entries.cast<K, Duration>(),
    ),
    Map<K, int?>() => unmodifiableMapCopy<K, int?>(entries.cast<K, int?>()),
    Map<K, double?>() => unmodifiableMapCopy<K, double?>(
      entries.cast<K, double?>(),
    ),
    Map<K, num?>() => unmodifiableMapCopy<K, num?>(entries.cast<K, num?>()),
    Map<K, bool?>() => unmodifiableMapCopy<K, bool?>(entries.cast<K, bool?>()),
    Map<K, String?>() => unmodifiableMapCopy<K, String?>(
      entries.cast<K, String?>(),
    ),
    Map<K, DateTime?>() => unmodifiableMapCopy<K, DateTime?>(
      entries.cast<K, DateTime?>(),
    ),
    Map<K, Uri?>() => unmodifiableMapCopy<K, Uri?>(entries.cast<K, Uri?>()),
    Map<K, Duration?>() => unmodifiableMapCopy<K, Duration?>(
      entries.cast<K, Duration?>(),
    ),
    _ => unmodifiableMapCopy<K, Object?>(entries.cast<K, Object?>()),
  };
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
