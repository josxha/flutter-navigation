import 'package:meta/meta.dart';
import 'package:navigation_engine/src/route.dart';

/// What to do with the position while there is no usable location, such as in a
/// tunnel.
///
/// {@category Navigation}
sealed class const PositionEstimation() {
  /// Goes on with the last speed of the user, for up to [maxDuration].
  const factory lastSpeed({Duration maxDuration}) = LastSpeedEstimation;

  /// Goes on with the speed that the routing service expects on each road, for
  /// up to [maxDuration].
  const factory routeSpeed({Duration maxDuration}) = RouteSpeedEstimation;

  /// Stays at the last location.
  const factory none() = NoEstimation;

  /// How many meters from the start of [route] the user is [elapsed] after the
  /// last location, which was at [distance] with [speed] in meters per second.
  /// Null to stay there.
  @internal
  double? distanceAfter(
    Duration elapsed, {
    required NavigationRoute route,
    required double distance,
    required double speed,
  });
}

/// Goes on with the last speed of the user.
///
/// {@category Navigation}
final class const LastSpeedEstimation({
  /// How long to go on. The position stays where it is after that.
  final Duration maxDuration = const Duration(minutes: 2),
}) extends PositionEstimation {
  @override
  double? distanceAfter(
    Duration elapsed, {
    required NavigationRoute route,
    required double distance,
    required double speed,
  }) => distance + speed * _seconds(elapsed, maxDuration);
}

/// Goes on with the speed that the routing service expects on each road.
///
/// It fits better than the last speed if the road changes, or if the user
/// braked before the tunnel. A user who stood at the last location stays there.
///
/// {@category Navigation}
final class const RouteSpeedEstimation({
  /// How long to go on. The position stays where it is after that.
  final Duration maxDuration = const Duration(minutes: 2),
}) extends PositionEstimation {
  @override
  double? distanceAfter(
    Duration elapsed, {
    required NavigationRoute route,
    required double distance,
    required double speed,
  }) => speed < 1 || route.duration <= 0
      ? null
      : route.distanceAfter(
          route.durationTo(distance) + _seconds(elapsed, maxDuration),
        );
}

/// Stays at the last location.
///
/// {@category Navigation}
final class const NoEstimation() extends PositionEstimation {
  @override
  double? distanceAfter(
    Duration elapsed, {
    required NavigationRoute route,
    required double distance,
    required double speed,
  }) => null;
}

double _seconds(Duration elapsed, Duration max) =>
    (elapsed < max ? elapsed : max).inMicroseconds /
    Duration.microsecondsPerSecond;
