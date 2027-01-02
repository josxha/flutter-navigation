import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/routing/send_request.dart';

/// What all classes that send requests to a server have in common, except for
/// those that request routes.
///
/// {@category Routing services}
abstract class HttpService {
  /// Sets what all services have in common.
  const new({
    this.headers = const {},
    this.timeout = const Duration(seconds: 20),
    this.client,
  });

  /// Further headers of each request, such as an API key.
  final Map<String, String> headers;

  /// How long to wait for the server, for each request.
  final Duration timeout;

  /// Sends the requests. Without it, each request has a client of its own.
  final http.Client? client;

  /// Sends [request] with the [headers], and returns what [read] makes of the
  /// body of the response.
  @protected
  Future<T> send<T>(http.Request request, T Function(String body) read) =>
      sendRequest(
        request..headers.addAll(headers),
        client: client,
        timeout: timeout,
        read: read,
      );
}
