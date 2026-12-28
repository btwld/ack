import 'package:analyzer/dart/element/element.dart';
import 'package:source_gen/source_gen.dart';

/// A generation error whose message ends with its remedy, [todo].
///
/// `source_gen` prints the message and the source span of an error and never
/// its `todo`, so a remedy reaches the build output only in the message.
InvalidGenerationSource generationError(
  String message, {
  required String todo,
  Element? element,
}) => InvalidGenerationSource('$message $todo', todo: todo, element: element);
