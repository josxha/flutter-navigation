import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/src/smooth_turn.dart';
import 'package:maplibre_navigation/src/user_motion.dart';

void main() {
  const frame = 1 / 60;

  test('turns gently over north, the short way and not too far', () {
    final camera = SmoothTurn(350);
    var fastest = 0.0;
    var previous = camera.bearing;
    final steps = <double>[];
    for (var i = 0; i < 300; i++) {
      camera.follow(80, seconds: frame, delay: 0.8);
      final step = turn(previous, camera.bearing);
      previous = camera.bearing;
      steps.add(step);
      if (step > fastest) fastest = step;
      expect(step, greaterThanOrEqualTo(0));
    }
    // It starts slowly.
    expect(steps.first, lessThan(fastest / 5));
    expect(camera.bearing, closeTo(80, 0.1));
    expect(camera.isAt(80), isTrue);
    expect(camera.isAt(79), isFalse);
  });

  test('stays the delay behind a steady turn, at any frame rate', () {
    for (final seconds in [1 / 120, 1 / 60, 1 / 20]) {
      final camera = SmoothTurn(0);
      var course = 0.0;
      for (var time = 0.0; time < 6; time += seconds) {
        course += 30 * seconds;
        camera.follow(course % 360, seconds: seconds, delay: 0.8);
      }
      expect(turn(camera.bearing, course), closeTo(24, 1));
    }
  });

  test('is at the target without a delay', () {
    final camera = SmoothTurn(0)..follow(200, seconds: frame, delay: 0);
    expect(camera.bearing, 200);
    expect(camera.isAt(200), isTrue);
  });
}
