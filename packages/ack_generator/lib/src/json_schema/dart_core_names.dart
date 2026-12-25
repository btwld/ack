/// The `dart:core` names that give a validated value model the `Model`
/// suffix.
///
/// A value model named `Function`, `Map`, `Object`, `String` or `Uri` would
/// not compile, because the generated library refers to those names. The
/// other names are here because released versions rename them. A value model
/// with any other `dart:core` name is legal Dart and keeps its name. Do not
/// add or remove a name: that renames a class and a schema variable that
/// users refer to.
const renamedCoreNames = <String>{
  'Comparable',
  'DateTime',
  'Duration',
  'Enum',
  'Function',
  'Future',
  'Iterable',
  'Iterator',
  'List',
  'Map',
  'MapEntry',
  'Never',
  'Null',
  'Object',
  'Record',
  'RegExp',
  'Set',
  'String',
  'Symbol',
  'Type',
  'Uri',
};

/// Every public name that `dart:core` exports.
///
/// The model generator rejects a model class whose name an unprefixed import
/// already provides, and every library imports `dart:core`. A definition or
/// an inline object with one of these names therefore cannot become a typed
/// model.
///
/// `test/json_schema/json_schema_model_names_test.dart` fails when the SDK
/// under test exports a name that is missing here.
const dartCoreNames = <String>{
  ...renamedCoreNames,
  'ArgumentError',
  'AssertionError',
  'BigInt',
  'Comparator',
  'ConcurrentModificationError',
  'DateTimeCopyWith',
  'Deprecated',
  'EnumByName',
  'EnumName',
  'Error',
  'Exception',
  'Expando',
  'Finalizer',
  'FormatException',
  'FutureExtensions',
  'FutureIterable',
  'FutureRecord2',
  'FutureRecord3',
  'FutureRecord4',
  'FutureRecord5',
  'FutureRecord6',
  'FutureRecord7',
  'FutureRecord8',
  'FutureRecord9',
  'IndexError',
  'IntegerDivisionByZeroException',
  'Invocation',
  'IterableExtensions',
  'Match',
  'NoSuchMethodError',
  'NullableIterableExtensions',
  'OutOfMemoryError',
  'ParallelWaitError',
  'Pattern',
  'RangeError',
  'RegExpMatch',
  'RuneIterator',
  'Runes',
  'Sink',
  'StackOverflowError',
  'StackTrace',
  'StateError',
  'Stopwatch',
  'Stream',
  'StringBuffer',
  'StringSink',
  'TypeError',
  'UnimplementedError',
  'UnsupportedError',
  'UriData',
  'WeakReference',
  'bool',
  'deprecated',
  'double',
  'dynamic',
  'identical',
  'identityHashCode',
  'int',
  'num',
  'override',
  'pragma',
  'print',
};
