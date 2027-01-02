import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:maplibre_navigation/src/route_selection_layer.dart';

void main() {
  NavigationRoute routeOf(List<GeoPoint> line) => NavigationRoute(
    geometry: line,
    steps: [RouteStep(startIndex: 0, endIndex: line.length - 1, duration: 60)],
  );
  const start = GeoPoint(lat: 47.8, lon: 13);
  const end = GeoPoint(lat: 47.9, lon: 13);

  test('the label is where no other route is close', () {
    final straight = routeOf(const [start, end]);
    final around = routeOf(const [
      start,
      GeoPoint(lat: 47.82, lon: 13),
      GeoPoint(lat: 47.84, lon: 13.05),
      GeoPoint(lat: 47.86, lon: 13),
      end,
    ]);
    final place = farthestPlace(around, [straight]);
    expect(
      place.distanceTo(const GeoPoint(lat: 47.84, lon: 13.05)),
      lessThan(200),
    );
    final [alternative] = RouteAlternative.of(straight, [around, straight]);
    expect(alternative.route, around);
    expect(alternative.forkDistance, closeTo(2224, 50));
  });
}
