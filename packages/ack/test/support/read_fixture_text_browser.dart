import 'dart:js_interop';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url);

extension type _Response(JSObject _) implements JSObject {
  external bool get ok;
  external int get status;
  external JSPromise<JSString> text();
}

Future<String> readFixtureText(String path) async {
  // package:test serves the repository under a unique leading URL segment.
  final url = Uri.base.resolve('/${Uri.base.pathSegments.first}/$path');
  final response = await _fetch(url.toString().toJS).toDart;
  if (!response.ok) {
    throw StateError('Could not load $path (HTTP ${response.status}).');
  }
  return (await response.text().toDart).toDart;
}
