import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/routing/routing_exception.dart';

/// Sends [request], and returns what [read] makes of the body of the response.
/// The error of another status than 200 comes from [readError].
Future<T> sendRequest<T>(
  http.Request request, {
  required http.Client? client,
  required Duration timeout,
  required T Function(String body) read,
  RoutingException Function(int statusCode, String body) readError =
      readJsonError,
}) async {
  final sender = client ?? http.Client();
  try {
    final response = await sender
        .send(request)
        .then(http.Response.fromStream)
        .timeout(timeout);
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode != 200) {
      throw readError(response.statusCode, body);
    }
    return read(body);
  } on FormatException catch (error) {
    throw RoutingException('The response is not valid: ${error.message}');
  } finally {
    if (client == null) sender.close();
  }
}

/// Reads the error from the JSON that most services send.
RoutingException readJsonError(int statusCode, String body) {
  Object? json;
  try {
    json = jsonDecode(body);
  } on FormatException catch (_) {
    // For example the HTML page of a proxy.
  }
  final fields = json is Map<String, Object?>
      ? json
      : const <String, Object?>{};
  return RoutingException(
    '${fields['message'] ?? fields['error'] ?? 'Status $statusCode'}',
    switch (fields['code'] ?? fields['error_code']) {
      null => null,
      final code => '$code',
    },
    statusCode,
  );
}
