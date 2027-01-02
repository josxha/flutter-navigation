import 'dart:math';

import 'package:navigation_engine/navigation_engine.dart';

/// Where the user is on the map, the direction of travel in degrees, clockwise
/// from north, whether both are only estimated, and how accurate the location
/// is in meters, if that is known.
typedef UserPose = ({
  GeoPoint position,
  double? course,
  bool isEstimated,
  double? accuracy,
});

/// Moves the user from one state of the trip to the next. It goes along the
/// road while the user follows the route, and straight on otherwise.
class UserMotion {
  /// How far back a location has to be to move the user back, in meters. Less
  /// is usually the error of the GPS.
  static const _backwards = 20.0;

  /// From this distance on, such as after a shortcut, the user goes straight.
  static const _far = 300.0;

  NavigationRoute? _route;
  double? _fromDistance;
  double? _toDistance;
  UserPose? _from;
  UserPose? _to;

  /// Starts to move to [state] from [shown], which [at] returned last, for
  /// [progress].
  void moveTo(
    TripState state, {
    required UserPose? shown,
    required double progress,
    required double? accuracy,
  }) {
    final route = state.route;
    final from = identical(route.geometry, _route?.geometry)
        ? _distanceAt(progress)
        : null;
    final to = state.status == .offRoute ? null : state.distanceOnRoute;
    _route = route;
    _toDistance = to;
    _fromDistance = from;
    if (from != null && to != null) {
      if ((to - from).abs() > _far) _fromDistance = null;
      if (to < from && to > from - _backwards) _toDistance = from;
    }
    _from = shown;
    _to = (
      position: state.position,
      course: state.course ?? shown?.course,
      isEstimated: state.isEstimated,
      accuracy: accuracy,
    );
  }

  /// Starts to move straight on to [position] from [shown], without a route.
  void moveToPosition(
    GeoPoint position, {
    required UserPose? shown,
    required double? course,
    required double? accuracy,
  }) {
    _route = null;
    _fromDistance = _toDistance = null;
    _from = shown;
    _to = (
      position: position,
      course: course,
      isEstimated: false,
      accuracy: accuracy,
    );
  }

  /// Where the user is at [progress] of the way, from 0 to 1.
  UserPose? at(double progress) {
    final to = _to;
    final from = _from;
    if (to == null || from == null) return to;
    final accuracy = switch ((from.accuracy, to.accuracy)) {
      (final a?, final b?) => a + (b - a) * progress,
      (_, final b) => b,
    };
    if (_distanceAt(progress) case final distance?) {
      return (
        position: _route!.positionAt(distance),
        course: _route!.courseAt(distance),
        isEstimated: to.isEstimated,
        accuracy: accuracy,
      );
    }
    return (
      position: from.position.lerp(to.position, progress),
      course: switch ((from.course, to.course)) {
        (final a?, final b?) => (a + turn(a, b) * progress) % 360,
        (_, final b) => b,
      },
      isEstimated: to.isEstimated,
      accuracy: accuracy,
    );
  }

  double? _distanceAt(double progress) =>
      switch ((_fromDistance, _toDistance)) {
        (final from?, final to?) => from + (to - from) * min(1, progress),
        // The user just came to the route.
        (_, final to?) when progress == 1 => to,
        _ => null,
      };
}

/// The shorter turn from one direction to another, from -180 to 180 degrees.
double turn(double from, double to) => (to - from + 180) % 360 - 180;
