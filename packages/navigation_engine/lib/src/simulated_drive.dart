import 'dart:async';

import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/route.dart';

/// A drive along [route], for demos and tests.
final class const SimulatedDrive(
  /// The route to drive.
  final NavigationRoute route, {

  /// The time between two locations.
  final Duration interval = const Duration(seconds: 1),

  /// How many times faster than the routing service expects. The speed of the
  /// locations stays the expected one, to show it as on a real drive.
  final double speedFactor = 1,

  /// How far from the start of the route the drive begins, in meters.
  final double startDistance = 0,
}) {
  /// All locations of the drive. The time of the first one is [start].
  Iterable<DeviceLocation> locations({required DateTime start}) sync* {
    if (interval <= Duration.zero || !(speedFactor > 0)) {
      throw StateError('The interval and the speed factor must be positive');
    }
    final seconds = interval.inMicroseconds / Duration.microsecondsPerSecond;
    final begin = route.durationTo(startDistance);
    for (var i = 0; ; i++) {
      final driven = begin + i * seconds * speedFactor;
      final isEnd = driven >= route.duration;
      final distance = isEnd ? route.distance : route.distanceAfter(driven);
      final next = route.distanceAfter(driven + seconds * speedFactor);
      yield DeviceLocation(
        position: route.positionAt(distance),
        accuracy: 5,
        time: start.add(interval * i),
        course: route.courseAt(distance),
        speed: isEnd ? 0 : (next - distance) / seconds / speedFactor,
      );
      if (isEnd) return;
    }
  }

  /// The [locations] in real time, one every [interval].
  Stream<DeviceLocation> play() {
    final drive = locations(start: DateTime.now()).iterator;
    final controller = StreamController<DeviceLocation>();
    Timer? timer;
    void next() {
      if (drive.moveNext()) {
        controller.add(drive.current);
      } else {
        timer?.cancel();
        unawaited(controller.close());
      }
    }

    void run() => timer = Timer.periodic(interval, (_) => next());

    controller
      ..onListen = () {
        run();
        next();
      }
      ..onPause = (() => timer?.cancel())
      ..onResume = run
      ..onCancel = () => timer?.cancel();
    return controller.stream;
  }
}
