import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';

void main() {
  /// A road of 10 km to the north, where the user starts.
  TripState stateOf({
    SegmentAnnotation annotation = const SegmentAnnotation(),
    double distanceToManeuver = 10000,
  }) {
    const end = 10000 / 111195;
    final route = NavigationRoute(
      geometry: const [
        GeoPoint(lat: 0, lon: 0),
        GeoPoint(lat: end, lon: 0),
      ],
      steps: const [RouteStep(startIndex: 0, endIndex: 1, duration: 300)],
      annotations: [annotation],
    );
    return NavigationSession(route).update(
      DeviceLocation(
        position: GeoPoint(lat: end - distanceToManeuver / 111195, lon: 0),
        accuracy: 5,
        time: DateTime(2027),
      ),
    );
  }

  const city = SegmentAnnotation(
    speedLimit: MaximumSpeed(45, .kilometersPerHour),
  );
  const highway = SegmentAnnotation(
    speedLimit: MaximumSpeed(90, .kilometersPerHour),
  );

  test('zooms by the speed of the road', () {
    const zoom = CameraZoom.dynamic();
    // 12 seconds are 150 and 300 meters.
    expect(zoom.zoomFor(stateOf(annotation: city)), closeTo(17, 0.01));
    expect(zoom.zoomFor(stateOf(annotation: highway)), closeTo(16, 0.01));
    // The expected speed of the step without a speed limit, 33 m/s.
    expect(zoom.zoomFor(stateOf()), closeTo(15.58, 0.01));
    // A pedestrian on the same road.
    expect(zoom.zoomFor(stateOf(annotation: highway.copyWith(speed: 1.4))), 17);
    // 1.5 seconds are 150 m with 100 m/s.
    expect(
      const CameraZoom.dynamic(
        lookAhead: Duration(milliseconds: 1500),
        showsManeuver: false,
      ).zoomFor(stateOf(annotation: const SegmentAnnotation(speed: 100))),
      closeTo(17, 0.01),
    );
    expect(
      zoom.zoomFor(stateOf(annotation: const SegmentAnnotation(speed: 100))),
      15,
    );
    expect(zoom.zoomFor(null), 17);
  });

  test('zooms by the speed of the user', () {
    const zoom = CameraZoom.dynamic(speed: .user);
    expect(
      zoom.zoomFor(stateOf(annotation: city), speed: 25),
      closeTo(16, 0.01),
    );
    expect(zoom.zoomFor(stateOf(annotation: highway), speed: 0), 17);
    // The one of the road, if the device doesn't know it.
    expect(
      zoom.zoomFor(stateOf(annotation: highway)),
      closeTo(16, 0.01),
    );
  });

  test('zooms by the speed of the user without a route', () {
    for (final speed in ZoomSpeed.values) {
      final zoom = CameraZoom.dynamic(speed: speed);
      expect(zoom.zoomFor(null, speed: 25), closeTo(16, 0.01));
      expect(zoom.zoomFor(null, speed: 0), 17);
    }
    expect(const CameraZoom.dynamic(speed: null).zoomFor(null, speed: 25), 17);
  });

  test('zooms in to the next maneuver', () {
    final far = stateOf(annotation: const SegmentAnnotation(speed: 100));
    final near = stateOf(
      annotation: const SegmentAnnotation(speed: 100),
      distanceToManeuver: 300,
    );
    expect(const CameraZoom.dynamic().zoomFor(far), 15);
    expect(const CameraZoom.dynamic().zoomFor(near), closeTo(16, 0.01));
    expect(const CameraZoom.dynamic(showsManeuver: false).zoomFor(near), 15);
    expect(
      const CameraZoom.dynamic(speed: null).zoomFor(near),
      closeTo(16, 0.01),
    );
    expect(
      const CameraZoom.dynamic(speed: null, showsManeuver: false).zoomFor(far),
      17,
    );
  });

  test('keeps within the limits', () {
    final state = stateOf(annotation: highway);
    expect(const CameraZoom.fixed(14).zoomFor(state), 14);
    expect(const CameraZoom.dynamic(max: 15.5).zoomFor(state), 15.5);
    expect(const CameraZoom.dynamic(max: 14).zoomFor(state), 14);
    expect(const CameraZoom.dynamic(min: 16.5).zoomFor(state), 16.5);
  });

  test('comes closer within the limits', () {
    final state = stateOf(annotation: highway);
    double zoomOf(CameraZoom zoom, double levels) =>
        zoom.closerBy(levels, min: 10, max: 20).zoomFor(state);
    expect(zoomOf(const .fixed(14), 2), 16);
    expect(zoomOf(const .dynamic(), 1), closeTo(17, 0.01));
    expect(zoomOf(const .dynamic(), 9), 20);
    expect(zoomOf(const .dynamic(), -9), 10);
    expect(zoomOf(const .fixed(22), 0), 22);
  });
}
