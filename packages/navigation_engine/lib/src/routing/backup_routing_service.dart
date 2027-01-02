import 'package:clock/clock.dart';
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/routing_service.dart';

/// Asks the next service if one fails.
///
/// ```dart
/// final routing = BackupRoutingService([
///   ValhallaService(url: ownServer, timeout: const Duration(seconds: 8)),
///   MapTilerService(key: 'YOUR_KEY'),
/// ]);
/// ```
///
/// A service that finds no route has not failed, so the others are not asked.
/// If all fail, the error is the one of the first service that was asked.
///
/// Keep the object during a trip, as it remembers which services failed.
///
/// {@category Routing services}
class BackupRoutingService extends RoutingService {
  /// Asks [services] in their order.
  new(Iterable<RoutingService> services, {this.pause = const .new(minutes: 1)})
    : services = List.unmodifiable(services) {
    if (this.services.isEmpty) {
      throw ArgumentError.value(services, 'services', 'must not be empty');
    }
  }

  /// The services, with the preferred one first.
  final List<RoutingService> services;

  /// How long a service that failed comes after the others. With
  /// [Duration.zero], each request starts with the first service again.
  final Duration pause;

  /// The time since a service failed.
  final Map<RoutingService, Stopwatch> _failed = Map.identity();

  @override
  Future<List<NavigationRoute>> requestRoutes(
    List<RoutePoint> points, {
    double? course,
    int alternatives = 0,
  }) {
    for (final service in services) {
      if (service.isCached(
        points,
        course: course,
        alternatives: alternatives,
      )) {
        return service.requestRoutes(
          points,
          course: course,
          alternatives: alternatives,
        );
      }
    }
    return _ask(
      (service) => service.requestRoutes(
        points,
        course: course,
        alternatives: alternatives,
      ),
    );
  }

  @override
  bool isCached(
    List<RoutePoint> points, {
    double? course,
    int alternatives = 0,
  }) => services.any(
    (service) =>
        service.isCached(points, course: course, alternatives: alternatives),
  );

  @override
  Future<List<NavigationRoute>> reroute(
    DeviceLocation from,
    List<RoutePoint> waypoints, {
    int alternatives = 0,
  }) => _ask(
    (service) => service.reroute(from, waypoints, alternatives: alternatives),
  );

  bool _isPaused(RoutingService service) => switch (_failed[service]) {
    null => false,
    final since => since.elapsed < pause,
  };

  Future<List<NavigationRoute>> _ask(
    Future<List<NavigationRoute>> Function(RoutingService service) request,
  ) async {
    (Object, StackTrace)? firstError;
    final paused = services.where(_isPaused).toSet();
    for (final service in [
      ...services.where((service) => !paused.contains(service)),
      ...paused,
    ]) {
      try {
        final routes = await request(service);
        _failed.remove(service);
        return routes;
      } on Exception catch (error, stackTrace) {
        if (error is RoutingException && error.isNoRoute) {
          _failed.remove(service);
          rethrow;
        }
        if (!_isAboutRequest(error)) {
          _failed[service] = clock.stopwatch()..start();
        }
        firstError ??= (error, stackTrace);
      }
    }
    final (error, stackTrace) = firstError!;
    Error.throwWithStackTrace(error, stackTrace);
  }

  /// Whether the service only refuses this request, for example as the points
  /// are too far from each other.
  static bool _isAboutRequest(Exception error) =>
      error is RoutingException &&
      const [400, 404, 422].contains(error.statusCode);
}
