import 'dart:math';

import 'package:maplibre_navigation/maplibre_navigation.dart';

/// Made-up traffic, as the free routing servers have none.
class SimulatedTrafficService() extends TrafficService {
  @override
  Future<NavigationRoute> addTraffic(NavigationRoute route) async =>
      withSimulatedTraffic(route);
}

/// The same route with made-up traffic and accidents.
///
/// It depends on the place only, so that a road has the same traffic on every
/// route.
NavigationRoute withSimulatedTraffic(NavigationRoute route) {
  final jams = [for (final point in route.geometry) _jamAt(point)];
  return route.copyWith(
    annotations: [
      for (var i = 0; i + 1 < route.geometry.length; i++)
        (route.annotations.elementAtOrNull(i) ?? const SegmentAnnotation())
            .copyWith(congestion: _congestionOf(jams[i])),
    ],
    incidents: [
      for (var i = 0; i < jams.length; i++)
        // Where the traffic starts to stand still.
        if (_congestionOf(jams[i]) == .severe &&
            (i == 0 || _congestionOf(jams[i - 1]) != .severe))
          Incident(id: 'simulated-$i', type: .accident, startIndex: i),
    ],
  );
}

/// How bad the traffic is, from -1 to 1.
double _jamAt(GeoPoint point) {
  // Overlapping waves, so that the traffic gets worse towards some places.
  final north = point.lat * 111195;
  final east = point.lon * 111195 * cos(point.lat * pi / 180);
  return (sin(north / 360) + sin(east / 460) + sin((north + east) / 820)) / 3;
}

Congestion _congestionOf(double jam) => switch (jam) {
  > 0.7 => .severe,
  > 0.5 => .heavy,
  > 0.3 => .moderate,
  _ => .low,
};
