/// A routing service returned an error instead of a route.
///
/// {@category Routing services}
class const RoutingException(
  /// What went wrong, in the words of the service.
  final String message, [

  /// The code of the service, such as `NoRoute`.
  final String? code,

  /// The HTTP status.
  final int? statusCode,
]) implements Exception {
  /// Whether there is no way between the points, or no road near one of them.
  bool get isNoRoute => code == 'NoRoute' || code == 'NoSegment';

  @override
  String toString() => code == null ? message : '$message ($code)';
}
