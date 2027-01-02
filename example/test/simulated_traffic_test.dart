import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/routing.dart';
import 'package:navigation_example/simulated_traffic.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the first route has every kind of simulated traffic', () async {
    final route = (await loadExampleRoutes()).first;
    final busy = withSimulatedTraffic(route);

    expect(
      {for (final annotation in busy.annotations) annotation.congestion},
      Congestion.values.toSet(),
    );
    expect(busy.incidents.first.type, IncidentType.accident);
    expect(
      [for (final annotation in busy.annotations) annotation.speedLimit],
      [for (final annotation in route.annotations) annotation.speedLimit],
    );
  });

  test('a route without data gets traffic too', () {
    final route = NavigationRoute(
      geometry: const [
        GeoPoint(lat: 47.80, lon: 13.04),
        GeoPoint(lat: 47.81, lon: 13.05),
      ],
      steps: const [
        RouteStep(
          startIndex: 0,
          endIndex: 1,
          duration: 60,
          maneuverType: .depart,
        ),
      ],
    );

    expect(
      withSimulatedTraffic(route).annotations.single.congestion,
      isNotNull,
    );
  });
}
