import 'package:ack/ack.dart';

void main(List<String> args) {
  final input = args.single;
  final [year, month, day] = input.split('-').map(int.parse).toList();
  final localDate = DateTime(year, month, day);
  final schema = Ack.date();

  if (localDate.hour != 1) {
    throw StateError('Expected the local date to start at 01:00: $localDate');
  }
  if (schema.parse(input) != localDate || schema.encode(localDate) != input) {
    throw StateError('Date did not round trip: $input');
  }
  if (schema.min(localDate).max(localDate).parse(input) != localDate) {
    throw StateError('Date did not match its inclusive bounds: $input');
  }
}
