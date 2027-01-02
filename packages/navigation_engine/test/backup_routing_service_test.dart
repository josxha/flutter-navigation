import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';

import 'routes.dart';

void main() {
  final points = [
    RoutePoint(position: at(0, 0)),
    RoutePoint(position: at(0, 100)),
  ];
  late _Service first;
  late _Service second;
  late List<_Service> asked;
  setUp(() {
    asked = [];
    first = _Service(asked);
    second = _Service(asked);
  });

  test('asks the next service only after an error', () async {
    final routing = BackupRoutingService([first, second]);
    expect(await routing.requestRoutes(points), [first.route]);
    expect(asked, [first]);
    first.error = const RoutingException('down', null, 503);
    expect(await routing.requestRoutes(points), [second.route]);
    expect(
      await routing.reroute(location(at(0, 0)), [points.last]),
      [second.route],
    );
    // The first one has a pause.
    expect(asked, [first, first, second, second]);
  });

  test('asks the preferred service again after the pause', () async {
    var now = DateTime(2027);
    await withClock(Clock(() => now), () async {
      final routing = BackupRoutingService([first, second]);
      first.error = Exception('offline');
      await routing.requestRoutes(points);
      first.error = null;
      now = now.add(const Duration(seconds: 59));
      expect(await routing.requestRoutes(points), [second.route]);
      now = now.add(const Duration(seconds: 1));
      expect(await routing.requestRoutes(points), [first.route]);
    });
  });

  test('throws the first error if all fail', () async {
    final routing = BackupRoutingService([first, second]);
    first.error = const RoutingException('first');
    second.error = const RoutingException('second');
    await expectLater(routing.requestRoutes(points), throwsA(first.error));
    // All have a pause, and are asked anyway.
    first.error = null;
    expect(await routing.requestRoutes(points), [first.route]);
  });

  test('takes no route as an answer', () async {
    final routing = BackupRoutingService([first, second]);
    first.error = const RoutingException('none', 'NoRoute', 400);
    await expectLater(routing.requestRoutes(points), throwsA(first.error));
    expect(asked, [first]);
  });

  test('has no pause after a refused request', () async {
    final routing = BackupRoutingService([first, second]);
    first.error = const RoutingException('too long', '154', 400);
    expect(await routing.requestRoutes(points), [second.route]);
    first.error = null;
    expect(await routing.requestRoutes(points), [first.route]);
  });

  test('asks the preferred service, also if another has the answer', () async {
    final routing = BackupRoutingService([first, second]);
    second.hasCache = true;
    expect(routing.isCached(points), isFalse);
    expect(await routing.requestRoutes(points), [first.route]);
    first.hasCache = true;
    expect(routing.isCached(points), isTrue);
    // An answer on its way counts as cached, and can fail too.
    first.error = const RoutingException('down', null, 503);
    expect(await routing.requestRoutes(points), [second.route]);
    // The second one is the first to ask now.
    second.hasCache = false;
    expect(routing.isCached(points), isFalse);
  });

  test('needs a service', () {
    expect(() => BackupRoutingService(const []), throwsArgumentError);
  });
}

class _Service(final List<_Service> asked) extends RoutingService {
  final NavigationRoute route = routeOf([
    [at(0, 0), at(0, 100)],
  ]);
  Exception? error;
  bool hasCache = false;

  @override
  Future<List<NavigationRoute>> requestRoutes(
    List<RoutePoint> points, {
    double? course,
    int alternatives = 0,
  }) async {
    asked.add(this);
    if (error case final error?) throw error;
    return [route];
  }

  @override
  bool isCached(
    List<RoutePoint> points, {
    double? course,
    int alternatives = 0,
  }) => hasCache;

  @override
  Future<List<NavigationRoute>> reroute(
    DeviceLocation from,
    List<RoutePoint> waypoints, {
    int alternatives = 0,
  }) => requestRoutes(waypoints);
}
