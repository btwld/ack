import 'package:ack/ack.dart';

part 'schema_types_simple.g.dart';

/// Simple example: Basic primitives
@Schemable()
final userSchema = Ack.object({
  'name': Ack.string(),
  'age': Ack.integer(),
  'active': Ack.boolean(),
  'account_id': Ack.string().optional(),
});
