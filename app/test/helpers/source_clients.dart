import 'package:app/providers/source_clients.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Source clients for tests that need the real catalog but never hit the
/// network. Any request fails loudly instead of reaching a platform.
final testSourceClients = SourceClients(
  bilibili: MockClient(
    (_) async => http.Response('test client must not be used', 500),
  ),
  youtube: MockClient(
    (_) async => http.Response('test client must not be used', 500),
  ),
);
