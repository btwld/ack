import 'read_json_fixture.dart';

const draft2020FixtureRoot = 'test/fixtures/json_schema_2020_12_full';

Future<Map<String, Object?>> _readCollection(String name) async {
  final manifest = (await readJsonFixture(
    '$draft2020FixtureRoot/index.json',
  )) as Map<String, Object?>;
  final paths = (manifest[name]! as List<Object?>).cast<String>();
  final entries = await Future.wait(
    paths.map((path) async {
      final document = await readJsonFixture('$draft2020FixtureRoot/$path');
      return MapEntry(path, document!);
    }),
  );
  return Map.fromEntries(entries);
}

Future<Map<String, List<Map<String, Object?>>>> readDraft2020Cases(
  String collection,
) async => {
  for (final entry in (await _readCollection(collection)).entries)
    entry.key.split('/').last: (entry.value! as List<Object?>)
        .cast<Map<String, Object?>>(),
};

Future<Map<Uri, Object>> readDraft2020Remotes() async => {
  for (final entry in (await _readCollection('remotes')).entries)
    Uri.parse(
      'http://localhost:1234/${entry.key.substring('remotes/'.length)}',
    ): entry.value!,
};
