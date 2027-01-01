import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/src/traffic_lines.dart';
import 'package:navigation_engine/navigation_engine.dart';

void main() {
  test('joins the segments with the same traffic', () {
    final geometry = [
      for (var i = 0; i < 6; i++) GeoPoint(lat: i / 1000, lon: 0),
    ];
    final route = NavigationRoute(
      geometry: geometry,
      steps: const [RouteStep(startIndex: 0, endIndex: 5, duration: 1)],
      annotations: [
        for (final value in ['heavy', 'low', 'unknown', 'heavy', 'heavy'])
          SegmentAnnotation({'congestion': value}),
      ],
    );
    expect(createTrafficLines(route, .heavy), [
      geometry.sublist(0, 2),
      geometry.sublist(3),
    ]);
    expect(createTrafficLines(route, .severe), isEmpty);
  });
}
