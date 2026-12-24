import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Loads a captured YPI fixture from either the package or workspace root.
///
/// Fixture selection is shared; response parsing and request assertions remain
/// visible in each consumer test.
String loadYpiFixture(String fileName) {
  for (final path in [
    'ypi/testing/$fileName',
    'packages/youtube/ypi/testing/$fileName',
  ]) {
    final file = File(path);
    if (file.existsSync()) return file.readAsStringSync();
  }
  throw StateError('Fixture $fileName not found in YPI testing directories');
}

/// Builds the JSON HTTP response used by the YouTube wrapper tests.
http.Response jsonResponse(String body, {int statusCode = 200}) =>
    http.Response(
      body,
      statusCode,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// Builds a JSON HTTP response from a decoded object.
http.Response jsonResponseFromObject(Object body, {int statusCode = 200}) =>
    jsonResponse(jsonEncode(body), statusCode: statusCode);
