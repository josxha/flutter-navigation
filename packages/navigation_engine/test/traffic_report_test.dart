import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';
import 'package:navigation_engine/src/route_place.dart';

import 'routes.dart';

void main() {
  /// A straight line with a point every 100 m.
  List<GeoPoint> north(double from, double to, {double east = 0}) => [
    for (var y = from; y <= to; y += 100) at(east, y),
  ];

  NavigationRoute routeAlong(List<GeoPoint> line) => NavigationRoute(
    geometry: line,
    steps: [RouteStep(startIndex: 0, endIndex: line.length - 1, duration: 100)],
  );

  group('RoutePartFinder', () {
    final finder = RoutePartFinder(routeAlong(north(0, 5000)));

    test('finds a line in the same direction', () {
      final part = finder.find([at(10, 1000), at(10, 3000)])!;
      expect(part.start, closeTo(1000, 5));
      expect(part.end, closeTo(3000, 5));
      expect(finder.find([at(10, 3000), at(10, 1000)]), isNull);
      expect(finder.find([at(40, 1000), at(40, 3000)]), isNull);
      expect(finder.find([at(-500, 1000), at(500, 1000)]), isNull);
      expect(finder.find(const []), isNull);
    });

    test('finds a place for both directions', () {
      expect(finder.find([at(5, 1000)])!.start, closeTo(1000, 5));
      expect(finder.find([at(20, 1000)]), isNull);
    });

    test('finds a short part of a long line', () {
      final part = finder.find([
        at(9000, -8000),
        at(3000, 1000),
        at(0, 1000),
        at(0, 4000),
        at(3000, 4000),
        at(30000, 9000),
      ])!;
      expect(part.start, closeTo(1000, 110));
      expect(part.end, closeTo(4000, 110));
    });

    test('goes on after a place on the other lanes', () {
      final part = finder.find([
        ...north(1000, 1900),
        ...north(2000, 2100, east: 35),
        ...north(2200, 4000),
      ])!;
      expect(part.start, closeTo(1000, 5));
      expect(part.end, closeTo(4000, 5));
    });

    test('takes the longest of several parts', () {
      final part = finder.find([
        ...north(0, 400),
        ...north(500, 1500, east: 200),
        ...north(1600, 4000),
      ])!;
      expect(part.start, closeTo(1600, 110));
      expect(part.end, closeTo(4000, 5));
    });

    test('does not jump to the way back on the same road', () {
      final part = RoutePartFinder(
        routeAlong([...north(0, 2000), at(300, 2000), ...north(0, 2000)]),
      ).find(north(500, 1500))!;
      expect(part.end - part.start, closeTo(1000, 5));
    });
  });

  test('addTrafficReports leaves out what the route already has', () {
    final route = routeAlong(north(0, 5000));
    final report = TrafficReport(
      line: north(1000, 2000),
      incidents: const [Incident(id: 'a', type: .accident, startIndex: 0)],
      congestion: .heavy,
      delay: 60,
    );
    final busy = addTrafficReports(route, [report, report]);
    expect(busy.duration, closeTo(160, 0.1));
    expect(busy.incidents.single.startIndex, 10);
    expect(addTrafficReports(busy, [report]), busy);
    expect(addTrafficReports(route, const []), route);
  });

  test('addTrafficReports keeps the worse congestion', () {
    final busy = addTrafficReports(routeAlong(north(0, 5000)), [
      TrafficReport(line: north(1000, 3000), congestion: .severe),
      TrafficReport(line: north(2000, 4000), congestion: .moderate),
    ]);
    expect(
      [
        for (final i in [15, 25, 35, 45]) busy.annotations[i].congestion,
      ],
      [Congestion.severe, Congestion.severe, Congestion.moderate, null],
    );
  });

  test('a closed exit is not for those who drive on', () {
    final road = routeAlong(north(0, 5000));
    final line = [at(0, 1000), at(0, 1300), at(200, 1500), at(600, 1500)];
    final exit = TrafficReport(
      line: line,
      incidents: const [Incident(id: 'a', type: .roadClosure, startIndex: 0)],
      needsWholeLine: true,
    );
    expect(addTrafficReports(road, [exit]), road);
    final leaving = routeAlong([at(0, 0), ...line, at(2000, 1500)]);
    expect(addTrafficReports(leaving, [exit]).incidents, hasLength(1));
  });
}
