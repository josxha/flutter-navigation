import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/src/user_motion.dart';
import 'package:navigation_engine/navigation_engine.dart';

void main() {
  // About 111 m to the north, then 111 m to the east.
  const start = GeoPoint(lat: 0, lon: 0);
  const corner = GeoPoint(lat: 0.001, lon: 0);
  const end = GeoPoint(lat: 0.001, lon: 0.001);
  final route = NavigationRoute(
    geometry: [start, corner, end],
    steps: const [RouteStep(startIndex: 0, endIndex: 2, duration: 20)],
  );

  DeviceLocation locationAt(GeoPoint position, [double? course]) =>
      DeviceLocation(
        position: position,
        accuracy: 5,
        time: DateTime(2027),
        course: course,
        speed: 10,
      );

  /// Moves from one location to the next.
  UserMotion move(List<DeviceLocation> locations) {
    final session = NavigationSession(route);
    final motion = UserMotion();
    for (final location in locations) {
      motion.moveTo(
        session.update(location),
        shown: motion.at(1),
        progress: 1,
        accuracy: 5,
      );
    }
    return motion;
  }

  test('moves around the corner instead of across it', () {
    final motion = move([locationAt(start), locationAt(end)]);
    final before = motion.at(0.25)!;
    expect(before.position.lon, closeTo(0, 1e-9));
    expect(before.position.lat, closeTo(0.0005, 1e-6));
    expect(before.course, closeTo(0, 0.1));
    // From 5 m before the corner to 15 m after it.
    expect(motion.at(0.5)!.course, closeTo(71.6, 0.5));
    final after = motion.at(0.75)!;
    expect(after.position.lat, closeTo(0.001, 1e-6));
    expect(after.position.lon, closeTo(0.0005, 1e-6));
    expect(after.course, closeTo(90, 0.1));
  });

  test('moves straight on and turns the shorter way off the route', () {
    final motion = move([
      locationAt(const GeoPoint(lat: 0, lon: 0.005), 350),
      locationAt(const GeoPoint(lat: 0.001, lon: 0.006), 20),
    ]);
    final pose = motion.at(0.5)!;
    expect(pose.position.lat, closeTo(0.0005, 1e-9));
    expect(pose.position.lon, closeTo(0.0055, 1e-9));
    expect(pose.course, closeTo(5, 1e-9));
  });

  test('only moves back if the user is clearly farther back', () {
    double latAfter(double lat) => move([
      locationAt(const GeoPoint(lat: 0.0005, lon: 0)),
      locationAt(GeoPoint(lat: lat, lon: 0)),
    ]).at(1)!.position.lat;
    expect(latAfter(0.0004), closeTo(0.0005, 1e-9));
    expect(latAfter(0.00025), closeTo(0.00025, 1e-9));
  });

  test('moves straight on without a route', () {
    final motion = UserMotion();
    void moveTo(double lat, {double? accuracy}) => motion.moveToPosition(
      GeoPoint(lat: lat, lon: 0),
      shown: motion.at(1),
      course: 90,
      accuracy: accuracy,
    );
    moveTo(0, accuracy: 10);
    moveTo(1, accuracy: 20);
    final pose = motion.at(0.5)!;
    expect(pose.position.lat, closeTo(0.5, 1e-9));
    expect(pose.course, 90);
    expect(pose.accuracy, 15);
    moveTo(1);
    expect(motion.at(0)!.accuracy, isNull);
  });

  test('keeps moving along the route after new traffic', () {
    final session = NavigationSession(route);
    final motion = UserMotion()
      ..moveTo(
        session.update(locationAt(start)),
        shown: null,
        progress: 1,
        accuracy: 5,
      );
    session.updateRoute(route.copyWith());
    motion.moveTo(
      session.update(locationAt(end)),
      shown: motion.at(1),
      progress: 1,
      accuracy: 5,
    );
    expect(motion.at(0.25)!.position.lon, closeTo(0, 1e-9));
  });
}
