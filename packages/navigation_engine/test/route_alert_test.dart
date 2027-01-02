import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';
// The controller uses it, an app doesn't.
import 'package:navigation_engine/src/route_update.dart';

import 'routes.dart';

void main() {
  /// 1 km north with a point every 100 m, and the traffic between them.
  NavigationRoute routeWith(
    List<Congestion?> traffic, {
    List<Incident> incidents = const [],
  }) => routeOf(
    [
      [for (var i = 0; i <= 10; i++) at(0, i * 100)],
    ],
    annotations: [
      for (var i = 0; i < 10; i++)
        SegmentAnnotation(congestion: traffic.elementAtOrNull(i)),
    ],
  ).copyWith(incidents: incidents);

  test('traffic with a short gap is one alert', () {
    final route = routeWith([
      .low,
      .heavy,
      .moderate,
      .severe,
      .low,
      .low,
      .low,
      .heavy,
    ]);
    final alerts = RouteAlert.trafficOf(route);
    expect(alerts, hasLength(2));
    expect(alerts.first.distance, closeTo(100, 1));
    expect(alerts.first.endDistance, closeTo(400, 1));
    expect(alerts.first.congestion, Congestion.severe);
    expect(alerts.last.distance, closeTo(700, 1));
    expect(RouteAlert.trafficOf(route, minLength: 200), hasLength(1));
    expect(RouteAlert.trafficOf(route, minCongestion: .severe), hasLength(1));
  });

  test('incidents that the driver does not need are left out', () {
    final route = routeWith(
      [.low, .heavy, .heavy],
      incidents: const [
        Incident(id: 'late', type: .accident, startIndex: 8),
        Incident(id: 'jam', type: .congestion, startIndex: 1, endIndex: 2),
        Incident(id: 'bus', type: .massTransit, startIndex: 4),
        Incident(id: 'works', type: .construction, startIndex: 2, endIndex: 5),
      ],
    );
    final alerts = RouteAlert.of(route);
    expect(alerts.first, isA<TrafficAlert>());
    expect(
      [
        for (final alert in alerts.whereType<IncidentAlert>())
          alert.incident.id,
      ],
      ['works', 'late'],
    );
    expect(alerts.last.endDistance, alerts.last.distance);
  });

  test('a newer answer updates the rest of the route', () {
    final current = routeWith(List.filled(10, .moderate));
    // From 300 m on, with other points and twice as long.
    final latest = routeOf([
      [for (var i = 0; i <= 14; i++) at(0, 300 + i * 50)],
    ]);
    final updated = updateRouteData(
      current,
      latest.copyWith(
        steps: [latest.steps.single.copyWith(duration: 140)],
        annotations: [
          for (var i = 0; i < 14; i++)
            SegmentAnnotation(congestion: i < 4 ? .severe : .low),
        ],
        incidents: const [
          Incident(id: 'a', type: .accident, startIndex: 4, endIndex: 6),
        ],
      ),
      distance: 301,
    );
    expect(updated.geometry, same(current.geometry));
    expect(updated.durationTo(300), closeTo(30, 0.5));
    expect(updated.duration - updated.durationTo(300), closeTo(140, 3));
    expect(
      [for (final annotation in updated.annotations) annotation.congestion],
      <Congestion>[
        ...List.filled(3, .moderate),
        ...List.filled(2, .severe),
        ...List.filled(5, .low),
      ],
    );
    expect(updated.incidents.single.startIndex, 5);
    expect(updated.incidents.single.endIndex, 6);
  });

  test('a newer answer has times for points that are twice on the line', () {
    final salzburg = NavigationRoute.parseOsrm(
      File('test/salzburg.json').readAsStringSync(),
    ).first;
    final twice = routeOf([
      [at(0, 0), at(0, 500), at(0, 500), at(0, 1000)],
    ]);
    for (final route in [salzburg, twice]) {
      final busy = route.copyWith(
        annotations: [
          for (var i = 0; i + 1 < route.geometry.length; i++)
            const SegmentAnnotation(congestion: .heavy),
        ],
      );
      final updated = updateRouteData(route, busy, distance: 10);
      expect(updated, isNot(route));
      expect(updated.duration, closeTo(route.duration, 1));
      for (final step in updated.steps) {
        expect(step.duration.isFinite, isTrue);
      }
    }
  });
}
