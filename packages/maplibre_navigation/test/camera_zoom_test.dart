import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';

void main() {
  /// A road of 10 km to the north, where the user starts.
  TripState stateOf({
    Map<String, Object?> annotation = const {},
    double? speed,
    double distanceToManeuver = 10000,
  }) {
    const end = 10000 / 111195;
    final route = NavigationRoute(
      geometry: const [
        GeoPoint(lat: 0, lon: 0),
        GeoPoint(lat: end, lon: 0),
      ],
      steps: const [RouteStep(startIndex: 0, endIndex: 1, duration: 800)],
      annotations: [SegmentAnnotation(annotation)],
    );
    return NavigationSession(route).update(
      DeviceLocation(
        position: GeoPoint(lat: end - distanceToManeuver / 111195, lon: 0),
        accuracy: 5,
        time: DateTime(2027),
        speed: speed,
      ),
    );
  }

  const city = {
    'maxspeed': {'speed': 45, 'unit': 'km/h'},
  };
  const highway = {
    'maxspeed': {'speed': 90, 'unit': 'km/h'},
  };

  test('zooms by the speed of the road', () {
    const zoom = CameraZoom.dynamic();
    // 12 seconds are 150 and 300 meters.
    expect(zoom.zoomFor(stateOf(annotation: city)), closeTo(17, 0.01));
    expect(zoom.zoomFor(stateOf(annotation: highway)), closeTo(16, 0.01));
    // The expected speed of the service without a speed limit, 12.5 m/s.
    expect(zoom.zoomFor(stateOf()), closeTo(17, 0.01));
    expect(
      zoom.zoomFor(stateOf(annotation: const {'speed': 100})),
      15,
    );
    expect(zoom.zoomFor(null), 17);
  });

  test('zooms by the speed of the user', () {
    const zoom = CameraZoom.dynamic(speed: .user);
    expect(
      zoom.zoomFor(stateOf(annotation: city, speed: 25)),
      closeTo(16, 0.01),
    );
    expect(zoom.zoomFor(stateOf(annotation: highway, speed: 0)), 17);
    // The one of the road, if the device doesn't know it.
    expect(
      zoom.zoomFor(stateOf(annotation: highway, speed: -1)),
      closeTo(16, 0.01),
    );
  });

  test('zooms in to the next maneuver', () {
    final far = stateOf(annotation: const {'speed': 100});
    final near = stateOf(
      annotation: const {'speed': 100},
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
    expect(const CameraZoom.fixed(14).closerBy(2).zoomFor(state), 16);
    expect(const CameraZoom.dynamic(max: 15.5).zoomFor(state), 15.5);
    expect(const CameraZoom.dynamic(max: 14).zoomFor(state), 14);
    expect(const CameraZoom.dynamic(min: 16.5).zoomFor(state), 16.5);
    expect(const CameraZoom.dynamic().closerBy(-2).zoomFor(state), 15);
  });
}
