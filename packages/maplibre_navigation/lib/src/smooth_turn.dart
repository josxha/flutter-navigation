import 'dart:math';

import 'package:maplibre_navigation/src/user_motion.dart';

/// A direction that follows another one, and starts and stops gently. It moves
/// like a spring that doesn't swing.
class SmoothTurn(
  /// The direction now, in degrees clockwise from north.
  var double bearing,
) {
  /// In degrees per second.
  double _speed = 0;

  /// Turns towards [target] for [seconds]. It is [delay] seconds behind a
  /// steady turn.
  void follow(double target, {required double seconds, required double delay}) {
    if (delay <= 0) {
      bearing = target;
      _speed = 0;
      return;
    }
    final strength = 2 / delay;
    final away = turn(target, bearing);
    final push = (_speed + strength * away) * seconds;
    final left = exp(-strength * seconds);
    bearing = (target + (away + push) * left) % 360;
    _speed = (_speed - strength * push) * left;
  }

  /// Whether the turn to [target] is done.
  bool isAt(double target) =>
      turn(target, bearing).abs() < 0.1 && _speed.abs() < 0.5;
}
