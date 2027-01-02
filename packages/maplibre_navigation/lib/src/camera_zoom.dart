import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// How close the camera is while it follows the user.
///
/// {@category Camera}
@immutable
sealed class const CameraZoom() {
  /// The same [zoom] everywhere.
  const factory fixed(double zoom) = FixedZoom;

  /// A zoom that depends on the speed and the next maneuver.
  const factory dynamic({
    double max,
    double min,
    ZoomSpeed? speed,
    bool showsManeuver,
    Duration lookAhead,
  }) = DynamicZoom;

  /// The zoom for [state], which is null without a route, and the [speed] of
  /// the user in meters per second, if it is known.
  double zoomFor(TripState? state, {double? speed});

  /// The same zoom, but some [levels] closer, and then between [min] and [max].
  /// With 0 levels, it is this one without the limits.
  @internal
  CameraZoom closerBy(
    double levels, {
    required double min,
    required double max,
  }) => levels == 0 ? this : _CloserZoom(this, levels, min: min, max: max);
}

final class const _CloserZoom(
  final CameraZoom zoom,
  final double levels, {
  required final double min,
  required final double max,
}) extends CameraZoom {
  @override
  double zoomFor(TripState? state, {double? speed}) =>
      (zoom.zoomFor(state, speed: speed) + levels).clamp(min, max);

  @override
  bool operator ==(Object other) =>
      other is _CloserZoom &&
      other.zoom == zoom &&
      other.levels == levels &&
      other.min == min &&
      other.max == max;

  @override
  int get hashCode => Object.hash(zoom, levels, min, max);
}

/// The same zoom everywhere.
///
/// {@category Camera}
final class const FixedZoom(
  /// The zoom.
  final double zoom,
) extends CameraZoom {
  @override
  double zoomFor(TripState? state, {double? speed}) => zoom;

  @override
  bool operator ==(Object other) => other is FixedZoom && other.zoom == zoom;

  @override
  int get hashCode => zoom.hashCode;
}

/// A zoom that depends on the speed and the next maneuver. Without both, it is
/// always [max].
///
/// {@category Camera}
final class const DynamicZoom({
  /// The zoom close to a maneuver, and at a low speed.
  final double max = 17,

  /// The lowest zoom.
  final double min = 15,

  /// The speed that decides how much of the road ahead to show, or null to not
  /// use it.
  final ZoomSpeed? speed = .road,

  /// Whether to zoom in to the next maneuver while it comes closer.
  final bool showsManeuver = true,

  /// How much of the road ahead to show at the current [speed].
  final Duration lookAhead = const Duration(seconds: 12),
}) extends CameraZoom {
  /// How many meters of the road ahead a phone shows at the zoom 17.
  static const _visibleMeters = 150;

  @override
  double zoomFor(TripState? state, {double? speed}) {
    if (state?.status == .arrived) return max;
    final meters = [
      if (_speedOf(state, speed) case final speed?)
        speed * lookAhead.inMicroseconds / Duration.microsecondsPerSecond,
      if (showsManeuver && state != null && state.status == .onRoute)
        state.distanceToManeuver,
    ];
    if (meters.isEmpty) return max;
    final zoom = 17 - log(meters.reduce(_smaller) / _visibleMeters) / ln2;
    // In this order, as a larger minimum is no error.
    return zoom > max ? max : (zoom < min ? _smaller(min, max) : zoom);
  }

  double? _speedOf(TripState? state, double? userSpeed) {
    final roadSpeed = state == null ? null : _roadSpeed(state);
    return switch (speed) {
      null => null,
      .user => userSpeed ?? roadSpeed,
      .road => roadSpeed ?? userSpeed,
    };
  }

  /// The speed that the routing service expects, but not more than the speed
  /// limit. A pedestrian is slower than the limit, and so is a car in curves.
  static double? _roadSpeed(TripState state) {
    final annotation = state.annotation;
    final expected = annotation?.speed ?? _speedOfStep(state);
    return switch (annotation?.speedLimit) {
      MaximumSpeed(:final metersPerSecond) => _smaller(
        metersPerSecond,
        expected ?? metersPerSecond,
      ),
      _ => expected,
    };
  }

  static double? _speedOfStep(TripState state) {
    final TripState(:route, :step) = state;
    if (state.status != .onRoute || step.duration <= 0) return null;
    return (route.distanceAt(step.endIndex) -
            route.distanceAt(step.startIndex)) /
        step.duration;
  }

  @override
  bool operator ==(Object other) =>
      other is DynamicZoom &&
      other.max == max &&
      other.min == min &&
      other.speed == speed &&
      other.showsManeuver == showsManeuver &&
      other.lookAhead == lookAhead;

  @override
  int get hashCode => Object.hash(max, min, speed, showsManeuver, lookAhead);
}

double _smaller(double a, double b) => a < b ? a : b;

/// The speed that a [DynamicZoom] uses.
///
/// {@category Camera}
enum ZoomSpeed {
  /// The speed that the routing service expects on the road, but not more than
  /// the speed limit. The zoom doesn't change at a traffic light. Away from a
  /// route, it is the one of the [user].
  road,

  /// The speed of the user.
  user,
}
