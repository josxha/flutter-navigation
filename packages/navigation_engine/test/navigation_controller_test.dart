import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';

import 'routes.dart';

void main() {
  late StreamController<DeviceLocation> locations;
  late List<String> spoken;
  late List<(DeviceLocation, List<Waypoint>)> requests;
  late List<Object> errors;

  setUp(() {
    locations = StreamController(sync: true);
    spoken = [];
    requests = [];
    errors = [];
  });
  tearDown(() => unawaited(locations.close()));

  NavigationController create({
    Future<List<NavigationRoute>> Function()? requestRoute,
    Duration rerouteInterval = const Duration(seconds: 10),
    Duration? alternativesInterval,
  }) => NavigationController(
    rerouteInterval: rerouteInterval,
    alternativesInterval: alternativesInterval,
    requestRoute: requestRoute == null
        ? null
        : (from, waypoints) {
            requests.add((from, waypoints));
            return requestRoute();
          },
    onSpokenInstruction: (instruction) => spoken.add(instruction.text),
    onError: (error, _) => errors.add(error),
  );

  void start(
    NavigationController controller, {
    List<NavigationRoute> alternatives = const [],
  }) => controller.start(
    NavigationSession(northAndEast),
    locations.stream,
    alternatives: alternatives,
  );

  void send(double east, double north, {double? speed}) =>
      locations.add(location(at(east, north), speed: speed));

  testWidgets('navigates to the destination', (tester) async {
    var changes = 0;
    final controller = create()..addListener(() => changes++);
    start(controller);
    expect(controller.route, northAndEast);
    expect(controller.state, isNull);

    send(0, 0);
    send(5, 100);
    expect(controller.state!.position.distanceTo(at(0, 100)), lessThan(0.1));
    expect(spoken, ['Go north on North Road.']);
    expect(changes, 3);

    for (var north = 200.0; north <= 1000; north += 50) {
      send(0, north);
    }
    for (var east = 50.0; east <= 1000; east += 50) {
      send(east, 1000);
    }
    expect(controller.state!.status, TripStatus.arrived);
    expect(spoken, [
      'Go north on North Road.',
      'Turn right.',
      'You have arrived.',
    ]);
    expect(locations.hasListener, isFalse);
    expect(controller.route, northAndEast);

    controller.stop();
    expect(controller.state, isNull);
    expect(controller.route, isNull);
    controller.dispose();
  });

  testWidgets('goes on with a saved trip', (tester) async {
    final saved = NavigationSession(northAndEast)..update(location(at(0, 300)));
    final controller = create()
      ..start(
        NavigationSession(northAndEast, savedTrip: saved.toJson()),
        locations.stream,
      );
    expect(controller.state!.distanceOnRoute, closeTo(300, 1));
    controller.dispose();
  });

  testWidgets('speaks nothing while muted', (tester) async {
    final controller = create()..isMuted = true;
    start(controller);
    send(0, 0);
    controller.isMuted = false;
    send(0, 100);
    expect(spoken, isEmpty);
    controller.dispose();
  });

  testWidgets('estimates the position without GPS', (tester) async {
    final controller = create();
    start(controller);
    send(0, 700, speed: 20);
    await tester.pump(const Duration(seconds: 2));
    expect(controller.state!.isEstimated, isFalse);
    await tester.pump(const Duration(seconds: 9));
    expect(controller.state!.isEstimated, isTrue);
    expect(controller.state!.distanceOnRoute, closeTo(920, 1));
    expect(spoken, ['Go north on North Road.', 'Turn right.']);

    // The user is not as far yet, but already heard both instructions.
    send(0, 850);
    expect(controller.state!.isEstimated, isFalse);
    send(0, 920);
    expect(spoken, hasLength(2));
    controller.dispose();
  });

  testWidgets('waits between two requests', (tester) async {
    final controller = create(requestRoute: () async => const []);
    start(controller);
    send(0, 0);
    send(200, 0);
    await tester.pump(const Duration(seconds: 9));
    send(400, 0);
    expect(requests, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    send(600, 0);
    expect(requests, hasLength(2));
    controller.dispose();
  });

  testWidgets('requests a new route when the user leaves the current one', (
    tester,
  ) async {
    final answer = Completer<List<NavigationRoute>>();
    final controller = create(requestRoute: () => answer.future);
    start(controller);
    send(0, 0);
    send(500, 0);
    send(510, 0);
    expect(controller.isRerouting, isTrue);
    final (from, waypoints) = requests.single;
    expect(from.position, at(500, 0));
    expect(waypoints.single.position, at(1000, 1000));

    final route = routeOf([
      [at(500, 0), at(1000, 1000)],
    ]);
    answer.complete([route]);
    await tester.pump();
    expect(controller.isRerouting, isFalse);
    expect(controller.route, route);
    expect(controller.state!.status, TripStatus.onRoute);
    controller.dispose();
  });

  testWidgets('goes on when a request fails, and waits before the next', (
    tester,
  ) async {
    final controller = create(
      requestRoute: () async => throw StateError('offline'),
    );
    start(controller);
    send(0, 0);
    for (var east = 100.0; east <= 500; east += 100) {
      send(east, 0);
      await tester.pump();
    }
    expect(requests, hasLength(1));
    expect(errors.single, isStateError);
    expect(controller.isRerouting, isFalse);
    expect(controller.state!.status, TripStatus.offRoute);
    controller.dispose();
  });

  testWidgets('requests no second route from the same place', (tester) async {
    final controller = create(
      rerouteInterval: .zero,
      requestRoute: () async => const [],
    );
    start(controller);
    send(0, 0);
    for (final east in [500.0, 500.0, 540.0]) {
      send(east, 0);
      await tester.pump();
    }
    expect(requests, hasLength(1));
    send(560, 0);
    await tester.pump();
    expect(requests, hasLength(2));
    controller.dispose();
  });

  testWidgets('replaces the route and ignores the one on its way', (
    tester,
  ) async {
    final answer = Completer<List<NavigationRoute>>();
    final controller = create(requestRoute: () => answer.future);
    expect(() => controller.replaceRoute(northAndEast), throwsStateError);
    start(controller);
    send(0, 0);
    send(500, 0);
    expect(controller.isRerouting, isTrue);

    final route = routeOf([
      [at(500, 0), at(1000, 1000)],
    ]);
    controller.replaceRoute(route);
    expect(controller.isRerouting, isFalse);
    answer.complete([northAndEast]);
    await tester.pump();
    expect(controller.route, route);
    expect(controller.state!.status, TripStatus.onRoute);
    controller.dispose();
  });

  testWidgets('ignores a new route if the user came back', (tester) async {
    final answer = Completer<List<NavigationRoute>>();
    final controller = create(requestRoute: () => answer.future);
    start(controller);
    send(0, 0);
    send(100, 100);
    send(0, 200);
    answer.complete([
      routeOf([
        [at(100, 100), at(1000, 1000)],
      ]),
    ]);
    await tester.pump();
    expect(controller.route, northAndEast);
    expect(controller.isRerouting, isFalse);
    controller.dispose();
  });

  testWidgets('stops to wait for a route when the user comes back', (
    tester,
  ) async {
    final controller = create(
      requestRoute: () => Completer<List<NavigationRoute>>().future,
    );
    start(controller);
    send(0, 0);
    send(500, 0);
    expect(controller.isRerouting, isTrue);
    send(0, 100);
    expect(controller.isRerouting, isFalse);
    await tester.pump(const Duration(seconds: 10));
    // Close to the first request, which had no answer.
    send(500, 0);
    expect(requests, hasLength(2));
    controller.dispose();
  });

  testWidgets('gives up a request that takes too long', (tester) async {
    final controller = create(
      requestRoute: () => Completer<List<NavigationRoute>>().future,
    );
    start(controller);
    send(0, 0);
    send(500, 0);
    await tester.pump(const Duration(seconds: 30));
    expect(controller.isRerouting, isFalse);
    expect(errors.single, isA<TimeoutException>());
    send(500, 0);
    expect(requests, hasLength(2));
    controller.dispose();
  });

  group('alternatives', () {
    // Leaves the route after 500 m, and comes back to its end.
    final other = routeOf([
      [at(0, 0), at(0, 500), at(1000, 500), at(1000, 1000)],
    ]);

    testWidgets('can be chosen until the fork', (tester) async {
      final controller = create();
      // The same route is no alternative.
      start(controller, alternatives: [other, northAndEast]);
      final alternative = controller.alternatives.single;
      expect(alternative.route, other);
      expect(alternative.forkDistance, closeTo(500, 20));
      expect(alternative.ownForkDistance, closeTo(500, 20));
      // Both are 2 km with 10 m/s.
      expect(alternative.timeDifference.inSeconds.abs(), lessThan(5));
      expect(
        alternative.lineFromFork.last.distanceTo(at(1000, 1000)),
        lessThan(0.1),
      );

      send(0, 300);
      controller.chooseAlternative(alternative);
      expect(controller.route, other);
      expect(controller.state!.distanceOnRoute, closeTo(300, 1));
      expect(controller.alternatives.single.route, northAndEast);
      send(0, 400);
      send(0, 490);
      send(50, 500);
      expect(controller.alternatives, isEmpty);
      expect(controller.state!.status, TripStatus.onRoute);
      controller.stop();
      expect(controller.alternatives, isEmpty);
      controller.dispose();
    });

    testWidgets('are followed if the user takes them', (tester) async {
      final controller = create(requestRoute: () async => const []);
      start(controller, alternatives: [other]);
      send(0, 400);
      send(0, 500);
      send(40, 500);
      expect(controller.route, northAndEast);
      send(80, 500);
      expect(controller.route, other);
      expect(controller.state!.status, TripStatus.onRoute);
      expect(requests, isEmpty);
      controller.dispose();
    });

    testWidgets('come with a new route, and from time to time', (tester) async {
      final controller = create(
        requestRoute: () async => [northAndEast, other],
        alternativesInterval: const Duration(minutes: 5),
      );
      start(controller);
      send(0, 0);
      await tester.pump(const Duration(minutes: 4));
      send(0, 100);
      expect(requests, isEmpty);
      await tester.pump(const Duration(minutes: 1));
      send(0, 200);
      send(0, 210);
      await tester.pump();
      expect(requests, hasLength(1));
      expect(controller.route, northAndEast);
      expect(controller.alternatives.single.route, other);
      send(0, 600);
      expect(controller.alternatives, isEmpty);
      controller.dispose();
    });
  });

  testWidgets('takes no new route after the arrival', (tester) async {
    final controller = create();
    start(controller);
    send(0, 0);
    for (var north = 100.0; north <= 1000; north += 100) {
      send(0, north);
    }
    for (var east = 100.0; east <= 1000; east += 100) {
      send(east, 1000);
    }
    expect(controller.state!.status, TripStatus.arrived);
    expect(() => controller.replaceRoute(northAndEast), throwsStateError);
    controller.dispose();
  });

  testWidgets('ignores an answer after the trip ended', (tester) async {
    final answer = Completer<List<NavigationRoute>>();
    final controller = create(requestRoute: () => answer.future);
    start(controller);
    send(0, 0);
    send(500, 0);
    controller.stop();
    expect(controller.isRerouting, isFalse);
    controller.dispose();
    answer.complete([northAndEast]);
    await tester.pump();
    expect(controller.route, isNull);
  });

  testWidgets('reports errors of the locations', (tester) async {
    final controller = create();
    start(controller);
    locations.addError('no signal');
    send(0, 0);
    expect(errors, ['no signal']);
    expect(controller.state, isNotNull);
    controller.dispose();
  });
}
