import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

/// The HTTP clients the app root owns and injects into source factories.
///
/// One client per source keeps debug logging and connection pools scoped to a
/// source. Sources never own these clients: closing a source closes only the
/// network layer it built on top of them. Nothing mutates the bundle after the
/// app root constructs it, so a source instance cannot change another source's
/// transport.
@immutable
final class const SourceClients({
  required final http.Client bilibili,
  required final http.Client youtube,
});
