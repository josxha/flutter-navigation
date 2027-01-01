import 'dart:math';

import 'package:maplibre_navigation/maplibre_navigation.dart';

/// What the driver does with the car.
class CarControls {
  /// From -1 for left to 1 for right.
  double steering = 0;
  bool isGasPressed = false;
  bool isBrakePressed = false;
}

/// A car that drives anywhere, also off the road.
class Car({
  /// Where the middle of the car is.
  required var GeoPoint position,

  /// Where its front points to, in degrees clockwise from north.
  required var double heading,
}) {
  /// Meters per second. Below 0, the car drives backwards.
  double speed = 0;

  static const _gas = 4.5;
  static const _brake = 9.0;
  static const _maxSpeed = 45.0;
  static const _maxReverseSpeed = 5.0;

  /// The slowdown without the gas.
  static const _drag = 1.2;

  /// The smallest circle has a radius of 6 m.
  static const double _maxCurvature = 1 / 6;

  /// How fast a curve can be, in m/s². A bit more than real drivers do.
  static const _maxSideways = 6.0;

  static const _metersPerDegree = 111195.0;

  /// Moves the car for some [seconds].
  void drive(CarControls controls, double seconds) {
    final CarControls(:isGasPressed, :isBrakePressed) = controls;
    speed = switch (speed) {
      // The brake drives backwards after the stop.
      <= 0 when isBrakePressed => max(
        speed - _gas / 2 * seconds,
        -_maxReverseSpeed,
      ),
      _ when isBrakePressed => max(0, speed - _brake * seconds),
      < 0 when isGasPressed => min(0, speed + _brake * seconds),
      // The faster, the less the gas does.
      _ when isGasPressed => speed + _gas * (1 - speed / _maxSpeed) * seconds,
      < 0 => min(0, speed + _drag * seconds),
      _ => max(0, speed - _drag * seconds),
    };
    final curvature = min(_maxCurvature, _maxSideways / max(1, speed * speed));
    final turned = controls.steering * curvature * speed * seconds;
    // The direction in the middle of the move is closer to the curve.
    final course = (heading + turned * 90 / pi) * pi / 180;
    heading = (heading + turned * 180 / pi) % 360;
    final distance = speed * seconds;
    position = GeoPoint(
      lat: position.lat + cos(course) * distance / _metersPerDegree,
      lon:
          (position.lon +
                  sin(course) *
                      distance /
                      (_metersPerDegree * cos(position.lat * pi / 180)) +
                  540) %
              360 -
          180,
    );
  }

  /// What a GPS in the car would tell.
  DeviceLocation locate(DateTime time) => DeviceLocation(
    position: position,
    accuracy: 5,
    time: time,
    speed: speed.abs(),
    // A GPS doesn't know the direction of a car that stands.
    course: switch (speed) {
      > 1 => heading,
      < -1 => (heading + 180) % 360,
      _ => null,
    },
  );
}
