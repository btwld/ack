/// A reason for using validated value models or for rejecting a document.
final class AckJsonSchemaDiagnostic {
  /// Creates a diagnostic for the node at [pointer].
  const AckJsonSchemaDiagnostic(
    this.pointer,
    this.message, {
    this.documentUri,
    this.code,
    this.keyword,
  });

  /// The resource containing [pointer], including externally supplied schemas.
  final Uri? documentUri;

  /// The importer's machine-readable error code, when available.
  final String? code;

  /// The schema keyword reported by the importer, when available.
  final String? keyword;

  /// The JSON pointer of the offending node, such as `#/$defs/User/type`.
  final String pointer;

  /// What is unsupported and, where possible, how to fix it.
  final String message;

  @override
  String toString() => '$pointer: $message';
}

/// Exception thrown when a JSON Schema document cannot generate Ack models.
final class AckJsonSchemaGenerationException implements Exception {
  /// Creates an exception for [documentUri] with every [diagnostics] entry.
  AckJsonSchemaGenerationException(this.documentUri, this.diagnostics)
    : assert(diagnostics.isNotEmpty, 'An exception needs a diagnostic.');

  /// The input document. Individual diagnostics can refer to other resources.
  final Uri documentUri;

  /// Every problem found, in document order.
  final List<AckJsonSchemaDiagnostic> diagnostics;

  @override
  String toString() => [
    'Cannot generate Ack models from $documentUri:',
    for (final diagnostic in diagnostics)
      '  ${diagnostic.documentUri ?? documentUri}$diagnostic',
  ].join('\n');
}
