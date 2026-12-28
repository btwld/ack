import 'package:ack/ack.dart';
import 'package:ack_example/pet.dart';
import 'package:ack_example/user_with_color.dart';
import 'package:test/test.dart';

Map<String, Object?> _validData() => {
  'firstName': 'Leo',
  'lastName': 'Farias',
  'age': 30,
  'profile': {'bio': 'Software engineer', 'website': 'https://example.com'},
  'color': '#FF5733',
  'pet': {'type': 'cat', 'lives': 7},
  'pets': [
    {'type': 'cat', 'lives': 9},
    {'type': 'dog', 'breed': 'Labrador'},
  ],
};

/// The paths of the innermost errors in [error].
Iterable<String> _leafPaths(SchemaError error) => switch (error) {
  SchemaNestedError(:final errors) => errors.expand(_leafPaths),
  _ => [error.path],
};

void main() {
  group('ColorModel', () {
    test('decodes and encodes a hex color', () {
      final color = ColorModel.parse('#00FF00');
      expect(color.value.value, 0x00FF00);
      expect(color.toJson(), '#00FF00');
    });

    test('rejects malformed hex colors', () {
      for (final input in ['not-a-color', 'FF5733', '#FFF']) {
        expect(ColorModel.safeParse(input).isFail, isTrue, reason: input);
      }
    });
  });

  group('Profile', () {
    test('omits an absent optional website', () {
      final profile = Profile.parse({'bio': 'Hello world'});
      expect(profile.bio, 'Hello world');
      expect(profile.website, isNull);
      expect(profile.toJson(), {'bio': 'Hello world'});
    });

    test('rejects an empty or missing bio', () {
      for (final input in [
        {'bio': ''},
        {'website': 'https://example.com'},
      ]) {
        final error = Profile.safeParse(input).getError();
        expect(_leafPaths(error), ['#/bio'], reason: '$input');
      }
    });
  });

  group('UserWithColor', () {
    test('decodes nested models and encodes them back', () {
      final user = UserWithColor.parse(_validData());

      expect(user.firstName, 'Leo');
      expect(user.lastName, 'Farias');
      expect(user.age, 30);
      expect(user.profile.bio, 'Software engineer');
      expect(user.profile.website, Uri.parse('https://example.com'));
      expect(user.color.value.toString(), '#FF5733');
      expect(user.favoriteColor, isNull);
      expect((user.pet as Cat).lives, 7);
      expect(user.pets, hasLength(2));
      expect((user.pets[0] as Cat).lives, 9);
      expect((user.pets[1] as Dog).breed, 'Labrador');
      expect(user.toJson(), _validData());
    });

    test('decodes and encodes the optional color and the other pet', () {
      final data = _validData()
        ..['favoriteColor'] = '#00FF00'
        ..['pet'] = {'type': 'dog', 'breed': 'Husky'}
        ..['pets'] = <Object?>[];
      final user = UserWithColor.parse(data);

      expect(user.favoriteColor?.value.toString(), '#00FF00');
      expect((user.pet as Dog).breed, 'Husky');
      expect(user.pets, isEmpty);
      expect(user.toJson(), data);
    });

    for (final (name, field, value, path) in <(String, String, Object, String)>[
      ('an empty firstName', 'firstName', '', '#/firstName'),
      ('a lastName over 50 characters', 'lastName', 'A' * 51, '#/lastName'),
      ('a negative age', 'age', -1, '#/age'),
      ('an age over 150', 'age', 151, '#/age'),
      ('an invalid color', 'color', 'red', '#/color'),
      ('an invalid favoriteColor', 'favoriteColor', 'bad', '#/favoriteColor'),
      ('an unknown pet type', 'pet', {'type': 'fish'}, '#/pet/type'),
      (
        'an invalid pet in the list',
        'pets',
        [
          {'type': 'cat', 'lives': 0},
        ],
        '#/pets/0/lives',
      ),
    ]) {
      test('rejects $name', () {
        final result = UserWithColor.safeParse(_validData()..[field] = value);
        expect(_leafPaths(result.getError()), [path]);
      });
    }

    test('the object refinement rejects equal first and last names', () {
      final data = _validData()..['lastName'] = 'Leo';
      expect(
        UserWithColor.safeParse(data).getError(),
        isA<SchemaValidationError>()
            .having((error) => error.path, 'path', '#')
            .having(
              (error) => error.message,
              'message',
              'firstName and lastName must be different',
            ),
      );
    });
  });
}
