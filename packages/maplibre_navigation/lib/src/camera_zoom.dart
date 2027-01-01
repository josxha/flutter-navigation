import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// How close the camera is while it follows the user.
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

  /// The zoom for [state].
  double zoomFor(TripState? state);

  /// The same zoom, but some [levels] closer.
  CameraZoom closerBy(double levels);
}

/// The same zoom everywhere.
final class const FixedZoom(
  /// The zoom.
  final double zoom,
) extends CameraZoom {
  @override
  double zoomFor(TripState? state) => zoom;

  @override
  FixedZoom closerBy(double levels) => FixedZoom(zoom + levels);

  @override
  bool operator ==(Object other) => other is FixedZoom && other.zoom == zoom;

  @override
  int get hashCode => zoom.hashCode;
}

/// A zoom that depends on the speed and the next maneuver. Without both, it is
/// always [max].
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
  double zoomFor(TripState? state) {
    if (state == null || state.status == .arrived) return max;
    final meters = [
      if (_speedOf(state) case final speed?) speed * lookAhead.inSeconds,
      if (showsManeuver && state.status == .onRoute) state.distanceToManeuver,
    ];
    if (meters.isEmpty) return max;
    final zoom = 17 - log(meters.reduce(_smaller) / _visibleMeters) / ln2;
    // In this order, as a larger minimum is no error.
    return zoom > max ? max : (zoom < min ? _smaller(min, max) : zoom);
  }

  double? _speedOf(TripState state) => switch (speed) {
    null => null,
    .user => switch (state.location.speed) {
      final speed? when speed.isFinite && speed >= 0 => speed,
      _ => _roadSpeed(state),
    },
    .road => _roadSpeed(state),
  };

  /// The speed limit, or the speed that the routing service expects.
  static double? _roadSpeed(TripState state) {
    final annotation = state.annotation;
    if (annotation?.speedLimit case final MaximumSpeed limit) {
      return limit.metersPerSecond;
    }
    if (annotation?.speed case final speed?) return speed;
    final TripState(:route, :step) = state;
    if (state.status != .onRoute || step.duration <= 0) return null;
    return (route.distanceAt(step.endIndex) -
            route.distanceAt(step.startIndex)) /
        step.duration;
  }

  @override
  DynamicZoom closerBy(double levels) => DynamicZoom(
    max: max + levels,
    min: min + levels,
    speed: speed,
    showsManeuver: showsManeuver,
    lookAhead: lookAhead,
  );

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
enum ZoomSpeed {
  /// The speed limit of the road, or the speed that the routing service expects
  /// there. The zoom doesn't change at a traffic light.
  road,

  /// The speed of the user.
  user,
}
