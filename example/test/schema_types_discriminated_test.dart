import 'package:ack/ack.dart';
import 'package:ack_example/pet.dart' as explicit;
import 'package:ack_example/schema_types_discriminated.dart' as omitted;
import 'package:test/test.dart';

void main() {
  group('discriminated generated types with omitted branch discriminators', () {
    test('base parser returns the matching subtype', () {
      final catJson = {'kind': 'cat', 'lives': 9};
      final cat = omitted.Pet.parse(catJson);
      expect(cat, isA<omitted.Cat>().having((cat) => cat.lives, 'lives', 9));
      expect(cat.kind, 'cat');
      expect(cat.toJson(), catJson);

      // The dog branch also accepts additional properties.
      final dogJson = {'kind': 'dog', 'bark': true, 'tricks': 3};
      final dog = omitted.Pet.parse(dogJson);
      expect(
        dog,
        isA<omitted.Dog>().having((dog) => dog.bark, 'bark', isTrue).having(
          (dog) => dog.additionalProperties,
          'additionalProperties',
          {'tricks': 3},
        ),
      );
      expect(dog.kind, 'dog');
      expect(dog.toJson(), dogJson);
    });

    test('subtype parser rejects another valid union branch', () {
      final dog = {'kind': 'dog', 'bark': true};

      expect(omitted.Cat.safeParse(dog).isFail, isTrue);
      expect(() => omitted.Cat.parse(dog), throwsA(isA<AckException>()));
    });
  });

  group('discriminated generated types with explicit branch literals', () {
    test('base parser returns the matching subtype', () {
      final catJson = {'type': 'cat', 'lives': 9};
      final cat = explicit.Pet.parse(catJson);
      expect(cat, isA<explicit.Cat>().having((cat) => cat.lives, 'lives', 9));
      expect(cat.type, 'cat');
      expect(cat.toJson(), catJson);

      final dogJson = {'type': 'dog', 'breed': 'Poodle'};
      final dog = explicit.Pet.parse(dogJson);
      expect(
        dog,
        isA<explicit.Dog>().having((dog) => dog.breed, 'breed', 'Poodle'),
      );
      expect(dog.type, 'dog');
      expect(dog.toJson(), dogJson);
    });

    test('subtype parser rejects another valid union branch', () {
      final dog = {'type': 'dog', 'breed': 'Poodle'};

      expect(explicit.Cat.safeParse(dog).isFail, isTrue);
      expect(() => explicit.Cat.parse(dog), throwsA(isA<AckException>()));
    });

    test('unknown discriminator fails via the schema', () {
      expect(
        () => explicit.Pet.parse({'type': 'fish'}),
        throwsA(isA<AckException>()),
      );
    });

    test('base parser applies the constraints of the matching branch', () {
      for (final (input, path) in [
        ({'type': 'cat', 'lives': 0}, '#/lives'),
        ({'type': 'dog', 'breed': ''}, '#/breed'),
      ]) {
        final error = explicit.Pet.safeParse(input).getError();
        expect((error as SchemaNestedError).errors.single.path, path);
      }
    });

    test('unchecked constructor encode fails schema constraints', () {
      final cat = explicit.Cat(lives: 99);
      expect(cat.toJson, throwsA(isA<AckException>()));
      expect(cat.safeToJson().isFail, isTrue);
    });
  });
}
