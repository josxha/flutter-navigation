import 'dart:math';

import 'package:maplibre_navigation/maplibre_navigation.dart';

/// The same route with made-up traffic, as the free routing servers have none.
///
/// It depends on the place only, so that a road has the same traffic on every
/// route.
NavigationRoute withSimulatedTraffic(NavigationRoute route) => route.copyWith(
  annotations: [
    for (var i = 0; i + 1 < route.geometry.length; i++)
      (route.annotations.elementAtOrNull(i) ?? const SegmentAnnotation())
          .copyWith(congestion: _congestionAt(route.geometry[i])),
  ],
);

Congestion _congestionAt(GeoPoint point) {
  // Overlapping waves, so that the traffic gets worse towards some places.
  final north = point.lat * 111195;
  final east = point.lon * 111195 * cos(point.lat * pi / 180);
  final jam =
      (sin(north / 360) + sin(east / 460) + sin((north + east) / 820)) / 3;
  return switch (jam) {
    > 0.7 => .severe,
    > 0.5 => .heavy,
    > 0.3 => .moderate,
    _ => .low,
  };
}
