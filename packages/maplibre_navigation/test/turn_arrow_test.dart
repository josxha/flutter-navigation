import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/src/turn_arrow.dart';
import 'package:navigation_engine/navigation_engine.dart';

void main() {
  /// A point some meters east and north of 0, 0.
  GeoPoint at(double east, double north) =>
      GeoPoint(lat: north / 111195, lon: east / 111195);

  Matcher isAt(double east, double north) => isA<GeoPoint>()
      .having((e) => e.lon * 111195, 'east', closeTo(east, 0.1))
      .having((e) => e.lat * 111195, 'north', closeTo(north, 0.1));

  // North, then east.
  final points = [at(0, 0), at(0, 100), at(100, 100), at(100, 110)];

  test('goes from 30 m before the turn to 30 m after it', () {
    final route = NavigationRoute(
      geometry: points,
      steps: const [
        RouteStep(startIndex: 0, endIndex: 1, duration: 1),
        RouteStep(startIndex: 1, endIndex: 2, duration: 1),
        RouteStep(startIndex: 2, endIndex: 3, duration: 1),
        RouteStep(startIndex: 3, endIndex: 3, duration: 0),
      ],
    );
    final [shaft, head] = createTurnArrow(route, 0);
    expect(shaft, [isAt(0, 70), isAt(0, 100), isAt(30, 100)]);
    expect(head, [isAt(23.1, 94.2), isAt(30, 100), isAt(23.1, 105.8)]);
    // Not past the next turn.
    expect(createTurnArrow(route, 1).first.last, isAt(100, 110));
    // No arrow at the destination.
    expect(createTurnArrow(route, 2), isEmpty);
    expect(createTurnArrow(route, 3), isEmpty);
  });

  test('leads out of a roundabout', () {
    final route = NavigationRoute(
      geometry: points,
      steps: const [
        RouteStep(startIndex: 0, endIndex: 1, duration: 1),
        RouteStep(
          startIndex: 1,
          endIndex: 2,
          duration: 1,
          maneuverType: .roundabout,
        ),
        RouteStep(
          startIndex: 2,
          endIndex: 3,
          duration: 1,
          maneuverType: .exitRoundabout,
        ),
      ],
    );
    expect(createTurnArrow(route, 0).first, [
      isAt(0, 70),
      isAt(0, 100),
      isAt(100, 100),
      isAt(100, 110),
    ]);
  });
}
