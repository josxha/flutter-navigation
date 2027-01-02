import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';

import 'routes.dart';

void main() {
  late StreamController<DeviceLocation> locations;
  late List<String> spoken;
  late List<(DeviceLocation, List<RoutePoint>)> requests;
  late List<Object> errors;
  late List<NavigationEvent> events;

  setUp(() {
    locations = StreamController(sync: true);
    spoken = [];
    requests = [];
    errors = [];
    events = [];
  });
  tearDown(() => unawaited(locations.close()));

  NavigationController create({
    Future<List<NavigationRoute>> Function()? requestRoute,
    Duration rerouteInterval = const Duration(seconds: 10),
    Duration? alternativesInterval,
    bool followsAlternatives = true,
    bool updatesTraffic = true,
  }) => NavigationController(
    onEvent: events.add,
    updatesTraffic: updatesTraffic,
    followsAlternatives: followsAlternatives,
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

  testWidgets('waits longer after each error in a row', (tester) async {
    var isOffline = true;
    final controller = create(
      requestRoute: () async =>
          isOffline ? throw StateError('offline') : const [],
    );
    start(controller);
    send(0, 0);
    var east = 100.0;
    Future<List<int>> requestsAt(int seconds) async {
      final times = <int>[];
      for (var second = 0; second < seconds; second++) {
        final before = requests.length;
        send(east += 60, 0);
        await tester.pump(const Duration(seconds: 1));
        if (requests.length > before) times.add(second);
      }
      return times;
    }

    expect(await requestsAt(200), [0, 10, 30, 70, 130, 190]);
    isOffline = false;
    await requestsAt(60);
    isOffline = true;
    final after = await requestsAt(40);
    expect([for (final time in after) time - after.first], [0, 10, 30]);
    controller.dispose();
  });

  group('the longer wait ends', () {
    late bool isOffline;
    NavigationController startTrip() {
      isOffline = true;
      final controller = create(
        requestRoute: () async =>
            isOffline ? throw StateError('offline') : [northAndEast],
      );
      start(controller);
      send(0, 0);
      return controller;
    }

    Future<void> failFor(WidgetTester tester, int seconds) async {
      isOffline = true;
      for (var second = 0; second < seconds; second++) {
        send(-500, 0);
        await tester.pump(const Duration(seconds: 1));
      }
    }

    testWidgets('with retryReroute', (tester) async {
      final controller = startTrip();
      await failFor(tester, 75);
      expect(requests, hasLength(4));
      isOffline = false;
      controller.retryReroute();
      expect(controller.isRerouting, isTrue);
      await tester.pump();
      expect(requests, hasLength(5));
      // There is no wait to end.
      controller.retryReroute();
      expect(requests, hasLength(5));
      controller.dispose();
    });

    testWidgets('after a change of the waypoints', (tester) async {
      final controller = startTrip();
      await failFor(tester, 75);
      isOffline = false;
      final waypoints = controller.state!.remainingWaypoints;
      expect(
        await controller.changeWaypoints(waypoints),
        WaypointsChange.changed,
      );
      requests.clear();
      // After 10 seconds instead of 60.
      await failFor(tester, 15);
      expect(requests, hasLength(1));
      controller.dispose();
    });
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

    testWidgets('are not followed if this is off', (tester) async {
      final controller = create(
        requestRoute: () async => const [],
        followsAlternatives: false,
      );
      start(controller, alternatives: [other]);
      send(0, 500);
      send(80, 500);
      expect(controller.route, northAndEast);
      expect(controller.state!.status, TripStatus.offRoute);
      expect(requests, hasLength(1));
      await tester.pump();
      controller.dispose();
    });

    testWidgets('keep the current route after a choice', (tester) async {
      // The answer starts where the user was at the request.
      final later = routeOf([
        [at(0, 200), at(0, 500), at(1000, 500), at(1000, 1000)],
      ]);
      final controller = create(
        requestRoute: () async => [later],
        alternativesInterval: const Duration(seconds: 1),
      );
      start(controller);
      await tester.pump(const Duration(seconds: 2));
      send(0, 200);
      await tester.pump();
      send(0, 250);
      controller.chooseAlternative(controller.alternatives.single);
      expect(controller.route, later);
      final back = controller.alternatives.single;
      expect(back.route, northAndEast);
      expect(back.forkDistance, closeTo(300, 20));
      expect(back.ownForkDistance, closeTo(500, 20));
      controller.chooseAlternative(back);
      expect(controller.route, northAndEast);
      expect(controller.state!.distanceOnRoute, closeTo(250, 1));
      controller.dispose();
    });

    testWidgets('use the new time of the current route', (tester) async {
      NavigationRoute slower(NavigationRoute route, double factor) =>
          NavigationRoute(
            geometry: route.geometry,
            waypoints: route.waypoints,
            steps: [
              for (final step in route.steps)
                RouteStep(
                  startIndex: step.startIndex,
                  endIndex: step.endIndex,
                  duration: step.duration * factor,
                ),
            ],
          );
      final controller = create(
        requestRoute: () async => [
          slower(other, 1.5),
          slower(northAndEast, 10),
        ],
        alternativesInterval: const Duration(seconds: 1),
      );
      start(controller);
      await tester.pump(const Duration(seconds: 2));
      send(0, 0);
      await tester.pump();
      // 1500 m with 10 m/s, 1.5 and 10 times as long.
      final alternative = controller.alternatives.single;
      expect(alternative.timeDifference.inSeconds, closeTo(225 - 1500, 20));
      controller.chooseAlternative(alternative);
      expect(
        controller.alternatives.single.timeDifference.inSeconds,
        closeTo(1500 - 225, 20),
      );
      controller.dispose();
    });

    test('know where they leave each other', () {
      // Leaves the other one 600 m after the fork.
      final third = routeOf([
        [at(0, 0), at(0, 500), at(600, 500), at(600, 1100), at(1000, 1000)],
      ]);
      final controller = create();
      start(controller, alternatives: [other, third]);
      for (final alternative in controller.alternatives) {
        expect(alternative.ownForkDistance, closeTo(500, 20));
        expect(alternative.separateDistance, closeTo(1100, 20));
      }
      expect(controller.alternatives, hasLength(2));
      controller.dispose();
    });

    testWidgets('are ignored after the trip ended', (tester) async {
      final answers = <Completer<List<NavigationRoute>>>[];
      final controller = create(
        requestRoute: () {
          answers.add(Completer());
          return answers.last.future;
        },
        alternativesInterval: const Duration(seconds: 1),
      );
      start(controller);
      await tester.pump(const Duration(seconds: 2));
      send(0, 100);
      controller.stop();
      // The next trip asks again, although the first request still runs.
      unawaited(locations.close());
      locations = StreamController(sync: true);
      start(controller);
      await tester.pump(const Duration(seconds: 2));
      send(0, 100);
      expect(answers, hasLength(2));
      answers.first.complete([other]);
      await tester.pump();
      expect(controller.alternatives, isEmpty);
      controller.dispose();
      answers.last.complete([other]);
      await tester.pump();
      expect(errors, isEmpty);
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
      expect(controller.route!.geometry, same(northAndEast.geometry));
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

  testWidgets('tells how good the GPS is', (tester) async {
    final controller = create();
    start(controller);
    expect(controller.gpsSignal, isNull);
    send(0, 0, speed: 10);
    expect(controller.gpsSignal, GpsSignal.good);
    locations.add(location(at(0, 10), accuracy: 80));
    expect(controller.gpsSignal, GpsSignal.weak);
    await tester.pump(const Duration(seconds: 9));
    expect(controller.gpsSignal, GpsSignal.weak);
    await tester.pump(const Duration(seconds: 1));
    expect(controller.gpsSignal, GpsSignal.lost);

    // Some devices send nothing while the user stands.
    send(0, 100, speed: 0);
    await tester.pump(const Duration(seconds: 20));
    expect(controller.gpsSignal, GpsSignal.good);
    controller.stop();
    expect(controller.gpsSignal, isNull);
    controller.dispose();
  });

  testWidgets('follows the user without a route', (tester) async {
    final controller = create()..startFreeDrive(locations.stream);
    expect(controller.isFreeDrive, isTrue);
    expect(controller.location, isNull);
    send(0, 0, speed: 10);
    send(0, 20, speed: 10);
    expect(controller.location!.position, at(0, 20));
    expect(controller.state, isNull);
    locations.add(location(at(0, 200), accuracy: 80));
    expect(controller.location!.position, at(0, 20));
    expect(controller.gpsSignal, GpsSignal.weak);
    await tester.pump(const Duration(seconds: 10));
    expect(controller.gpsSignal, GpsSignal.lost);
    controller.stop();
    expect(controller.isFreeDrive, isFalse);
    expect(controller.location, isNull);
    controller.dispose();
  });

  testWidgets('knows whether a user without a speed moves', (tester) async {
    final controller = create()..startFreeDrive(locations.stream);
    void sendAt(double north, double seconds) =>
        locations.add(location(at(0, north), seconds: seconds));
    sendAt(0, 0);
    sendAt(0, 1);
    await tester.pump(const Duration(seconds: 11));
    expect(controller.gpsSignal, GpsSignal.good);
    sendAt(10, 13);
    sendAt(20, 14);
    await tester.pump(const Duration(seconds: 11));
    expect(controller.gpsSignal, GpsSignal.lost);
    controller.dispose();
  });

  testWidgets('shows no old speed', (tester) async {
    final controller = create();
    for (final start in [
      () => controller.start(
        NavigationSession(northAndEast, estimation: const .none()),
        locations.stream,
      ),
      () => controller.startFreeDrive(locations.stream),
    ]) {
      unawaited(locations.close());
      locations = StreamController(sync: true);
      start();
      var changes = 0;
      void count() => changes++;
      controller.addListener(count);
      send(0, 100, speed: 20);
      expect(controller.speed, 20);
      locations.add(location(at(0, 100), accuracy: 300));
      expect(controller.speed, isNull);
      send(0, 100, speed: 20);
      changes = 0;
      await tester.pump(const Duration(seconds: 4));
      expect(controller.speed, isNull);
      expect(controller.state?.isEstimated, anyOf(isNull, isTrue));
      expect(changes, greaterThan(0));

      // The user stands, and the device sends nothing.
      send(0, 120, speed: 0);
      await tester.pump(const Duration(seconds: 20));
      expect(controller.speed, 0);
      expect(controller.state?.isEstimated, anyOf(isNull, isFalse));
      controller.removeListener(count);
    }
    controller.dispose();
  });

  testWidgets('takes a better location without a route', (tester) async {
    final controller = create()..startFreeDrive(locations.stream);
    void sendAt(double north, double accuracy) =>
        locations.add(location(at(0, north), accuracy: accuracy));
    sendAt(0, 3000);
    sendAt(500, 60);
    expect(controller.location!.position, at(0, 500));
    sendAt(600, 80);
    expect(controller.location!.position, at(0, 500));
    expect(controller.accuracy, 80);
    controller.dispose();
  });

  testWidgets('keeps the direction while the user stands', (tester) async {
    final controller = create()..startFreeDrive(locations.stream);
    void sendAt(double east, {double? course, double? speed}) => locations.add(
      location(at(east, 0), course: course, speed: speed),
    );
    sendAt(0);
    expect(controller.course, isNull);
    sendAt(10);
    expect(controller.course, closeTo(90, 0.1));
    sendAt(20, course: 80, speed: 10);
    expect(controller.course, 80);
    expect(controller.speed, 10);
    sendAt(20, course: 0, speed: 0);
    expect(controller.course, 80);
    controller.dispose();
  });

  testWidgets('keeps the route at a fork in the wrong direction', (
    tester,
  ) async {
    final route = routeOf([
      [at(0, 0), at(0, 500), at(0, 1000)],
      [at(0, 1000), at(1000, 1000)],
    ]);
    final controller = create()
      ..start(
        NavigationSession(route),
        locations.stream,
        alternatives: [
          routeOf([
            [at(0, 0), at(0, 500)],
            [at(0, 500), at(1000, 500), at(1000, 1000)],
          ]),
        ],
      );
    expect(controller.alternatives, hasLength(1));
    for (final (north, course) in [
      (500.0, 0.0),
      (540.0, 0.0),
      (520.0, 180.0),
      (500.0, 180.0),
      (480.0, 180.0),
      (460.0, 180.0),
    ]) {
      locations.add(location(at(0, north), course: course, speed: 10));
    }
    expect(controller.state!.isWrongWay, isTrue);
    expect(controller.route, route);
    controller.dispose();
  });

  group('other waypoints', () {
    final stop = RoutePoint(position: at(500, 0));
    final detour = routeOf([
      [at(0, 0), at(500, 0), at(500, 1000), at(1000, 1000)],
    ]);

    testWidgets('change the route', (tester) async {
      final answer = Completer<List<NavigationRoute>>();
      final controller = create(requestRoute: () => answer.future);
      start(controller);
      await expectLater(controller.changeWaypoints([stop]), throwsStateError);
      send(0, 0);
      final destination = controller.state!.remainingWaypoints.last;
      final change = controller.changeWaypoints([stop, destination]);
      expect(controller.isChangingWaypoints, isTrue);
      // The trip goes on, and leaving the route needs no other request.
      send(0, 100);
      send(200, 100);
      expect(controller.state!.status, TripStatus.offRoute);
      expect(controller.isChangingWaypoints, isTrue);
      expect(requests, hasLength(1));
      expect(requests.single.$2, [stop, destination]);
      answer.complete([detour]);
      expect(await change, WaypointsChange.changed);
      expect(controller.route, detour);
      expect(controller.isChangingWaypoints, isFalse);
      controller.dispose();
    });

    testWidgets('keep the route without an answer', (tester) async {
      var result = Future.value(const <NavigationRoute>[]);
      final controller = create(requestRoute: () => result);
      start(controller);
      send(0, 0);
      expect(
        await controller.changeWaypoints([stop]),
        WaypointsChange.noRoute,
      );
      result = Future.error('no connection');
      await expectLater(
        controller.changeWaypoints([stop]),
        throwsA('no connection'),
      );
      expect(controller.route, northAndEast);
      expect(controller.isChangingWaypoints, isFalse);
      expect(errors, isEmpty);

      // Leaving the route asks for a new one again, from the same place.
      final reroute = Completer<List<NavigationRoute>>();
      result = reroute.future;
      send(200, 100);
      expect(controller.isRerouting, isTrue);
      result = Future.value(const []);
      await controller.changeWaypoints([stop]);
      expect(controller.isRerouting, isFalse);
      final count = requests.length;
      await tester.pump(const Duration(seconds: 11));
      send(200, 101);
      expect(requests, hasLength(count + 1));
      await tester.pump();
      send(0, 100);

      var answer = Completer<List<NavigationRoute>>();
      result = answer.future;
      final failed = controller.changeWaypoints([stop]);
      controller.replaceRoute(northAndEast);
      answer.completeError('too late');
      expect(await failed, WaypointsChange.canceled);

      answer = Completer();
      result = answer.future;
      final change = controller.changeWaypoints([stop]);
      controller.stop();
      answer.complete([detour]);
      expect(await change, WaypointsChange.canceled);
      expect(controller.route, isNull);
      controller.dispose();
    });
  });

  group('events', () {
    testWidgets('tell about waypoints and the destination', (tester) async {
      final route = routeOf(
        [
          [at(0, 0), at(0, 500)],
          [at(0, 500), at(0, 1000)],
        ],
        stops: [0],
      );
      final controller = create()
        ..start(NavigationSession(route), locations.stream);
      for (var north = 0.0; north <= 1000; north += 50) {
        send(0, north);
      }
      expect(events, [
        isA<GpsSignalChanged>().having(
          (e) => e.signal,
          'signal',
          GpsSignal.good,
        ),
        isA<WaypointReached>()
            .having((e) => e.index, 'index', 1)
            .having((e) => e.waypoint, 'waypoint', route.waypoints[1]),
        isA<DestinationReached>(),
      ]);
      controller.dispose();
    });

    testWidgets('tell why the route changed', (tester) async {
      final other = routeOf([
        [at(0, 0), at(0, 500), at(1000, 500), at(1000, 1000)],
      ]);
      final controller = create(requestRoute: () async => [other]);
      start(controller, alternatives: [other]);
      send(0, 0);
      controller
        ..chooseAlternative(controller.alternatives.single)
        ..replaceRoute(northAndEast);
      await controller.changeWaypoints([RoutePoint(position: at(1000, 1000))]);
      send(-500, 0);
      await tester.pump();
      expect(
        [for (final event in events.whereType<RouteChanged>()) event.reason],
        const <RouteChangeReason>[
          .alternative,
          .replaced,
          .waypoints,
          .offRoute,
        ],
      );
      controller.dispose();
    });

    testWidgets('are left out if the voice ends the trip', (tester) async {
      for (final last in ['Turn right.', 'You have arrived.']) {
        unawaited(locations.close());
        locations = StreamController(sync: true);
        events.clear();
        late final NavigationController controller;
        controller = NavigationController(
          onEvent: events.add,
          onSpokenInstruction: (instruction) {
            if (instruction.text == last) controller.stop();
          },
        );
        start(controller);
        for (var north = 0.0; north < 1000; north += 100) {
          send(0, north);
        }
        for (var east = 0.0; east <= 1000; east += 100) {
          send(east, 1000);
        }
        expect(controller.route, isNull);
        expect(events.single, isA<GpsSignalChanged>());
        controller.dispose();
      }
    });

    testWidgets('come after the state, and can end the trip', (tester) async {
      late final NavigationController controller;
      final statuses = <TripStatus?>[];
      controller = NavigationController(
        onEvent: (event) {
          statuses.add(controller.state?.status);
          controller.stop();
        },
      );
      start(controller);
      send(0, 0);
      expect(statuses, [TripStatus.onRoute]);
      expect(controller.route, isNull);
      controller.dispose();
    });
  });

  group('events of another route', () {
    /// 1 km to the north with a stop after 500 m.
    final route = routeOf(
      [
        [at(0, 0), at(0, 500)],
        [at(0, 500), at(0, 1000)],
      ],
      stops: [0],
    );

    testWidgets('have a stop close to its start', (tester) async {
      final closeToStop = routeOf(
        [
          [at(0, 480), at(0, 500)],
          [at(0, 500), at(0, 1000)],
        ],
        stops: [0],
      );
      final controller = create()
        ..start(NavigationSession(route), locations.stream);
      send(0, 460);
      controller.replaceRoute(closeToStop);
      expect(events.whereType<WaypointReached>(), hasLength(1));
      // The same stop on the next route is not reached again.
      send(0, 510);
      controller.replaceRoute(route);
      send(0, 700);
      controller.replaceRoute(route.copyWith());
      expect(events.whereType<WaypointReached>(), hasLength(1));
      controller.dispose();
    });

    testWidgets('have a stop after a restart of the app', (tester) async {
      final session = NavigationSession(route)..update(location(at(0, 400)));
      final controller = create()
        ..start(
          NavigationSession(route, savedTrip: session.toJson()),
          locations.stream,
        );
      send(0, 480);
      expect(events.whereType<WaypointReached>(), hasLength(1));
      controller.dispose();
    });

    testWidgets('leave out alerts of the old one', (tester) async {
      late final NavigationController controller;
      controller = NavigationController(
        alertDistance: 200,
        findAlerts: (route) => [
          if (route.waypoints.length == 3)
            const CustomAlert(distance: 680, text: 'Old'),
        ],
        onEvent: (event) {
          events.add(event);
          if (event is WaypointReached) controller.replaceRoute(northAndEast);
        },
      )..start(NavigationSession(route), locations.stream);
      send(0, 400);
      send(0, 490);
      expect(events.whereType<AlertAhead>(), isEmpty);
      expect(events.last, isA<RouteChanged>());
      controller.dispose();
    });

    testWidgets('tell no known alert again', (tester) async {
      NavigationRoute busy(NavigationRoute route, int from) => route.copyWith(
        annotations: [
          for (var i = 0; i + 1 < route.geometry.length; i++)
            SegmentAnnotation(congestion: i == from ? .severe : .low),
        ],
        incidents: [Incident(id: 'a', type: .accident, startIndex: from + 1)],
      );
      final controller = create()
        ..start(
          NavigationSession(
            busy(
              routeOf([
                [at(0, 0), at(0, 400), at(0, 800), at(0, 2000)],
              ]),
              1,
            ),
          ),
          locations.stream,
        );
      send(0, 100);
      expect(events.whereType<AlertAhead>(), hasLength(2));
      controller.replaceRoute(
        busy(
          routeOf([
            [at(300, 100), at(0, 100), at(0, 500), at(0, 800), at(0, 2000)],
          ]),
          2,
        ),
      );
      send(0, 110);
      expect(events.whereType<AlertAhead>(), hasLength(2));
      controller.dispose();
    });

    testWidgets('tell a new one before a known one', (tester) async {
      NavigationRoute busy(NavigationRoute route, Set<int> jams) =>
          route.copyWith(
            annotations: [
              for (var i = 0; i + 1 < route.geometry.length; i++)
                SegmentAnnotation(
                  congestion: jams.contains(i) ? .severe : .low,
                ),
            ],
          );
      final controller = create()
        ..start(
          NavigationSession(
            busy(
              routeOf([
                [at(0, 0), at(0, 600), at(0, 1400), at(0, 3000)],
              ]),
              {1},
            ),
          ),
          locations.stream,
        );
      send(0, 100);
      // Joins the road in the middle of the known traffic jam.
      controller.replaceRoute(
        busy(
          routeOf([
            [
              at(100, 100),
              at(600, 100),
              at(600, 500),
              at(600, 1000),
              at(0, 1000),
              at(0, 1400),
              at(0, 3000),
            ],
          ]),
          {1, 4},
        ),
      );
      send(150, 100);
      expect(events.whereType<AlertAhead>(), hasLength(2));
      // The known one is no news.
      send(600, 1000);
      expect(controller.currentAlert!.distance, closeTo(2000, 5));
      expect(events.whereType<AlertAhead>(), hasLength(2));
      controller.dispose();
    });
  });

  testWidgets('goes on if the voice starts the next trip', (tester) async {
    late final NavigationController controller;
    final next = StreamController<DeviceLocation>(sync: true);
    controller = NavigationController(
      onSpokenInstruction: (instruction) {
        if (instruction.text == 'You have arrived.') {
          controller.start(NavigationSession(northAndEast), next.stream);
        }
      },
    );
    start(controller);
    for (var north = 0.0; north < 1000; north += 100) {
      send(0, north);
    }
    for (var east = 0.0; east <= 1000; east += 100) {
      send(east, 1000);
    }
    expect(controller.state, isNull);
    next.add(location(at(0, 100)));
    expect(controller.state!.status, TripStatus.onRoute);
    controller.dispose();
    unawaited(next.close());
  });

  group('requestTraffic', () {
    final other = routeOf([
      [at(0, 0), at(0, 500), at(1000, 500), at(1000, 1000)],
    ]);

    /// Each step takes 60 seconds longer.
    NavigationRoute slower(NavigationRoute route) => route.copyWith(
      steps: [
        for (final step in route.steps)
          step.copyWith(duration: step.duration + 60),
      ],
      incidents: const [Incident(id: 'a', type: .accident, startIndex: 1)],
    );

    testWidgets('adds the traffic to all routes again', (tester) async {
      final asked = <NavigationRoute>[];
      final controller = NavigationController(
        requestTraffic: (route) async {
          asked.add(route);
          return slower(route);
        },
        trafficInterval: const Duration(minutes: 1),
      );
      start(controller, alternatives: [other]);
      await tester.pump();
      expect(asked, [northAndEast, other]);
      expect(
        controller.route!.duration,
        closeTo(northAndEast.duration + 120, 1),
      );
      expect(
        controller.alternatives.single.route.duration,
        closeTo(other.duration + 60, 1),
      );
      send(0, 0);
      await tester.pump(const Duration(seconds: 59));
      send(0, 100);
      await tester.pump();
      expect(asked, hasLength(2));
      await tester.pump(const Duration(seconds: 1));
      send(0, 110);
      await tester.pump();
      // The routes without the traffic from before.
      expect(asked.skip(2), [northAndEast, other]);
      expect(
        controller.route!.duration,
        closeTo(northAndEast.duration + 120, 1),
      );
      expect(controller.alerts, hasLength(1));

      controller.chooseAlternative(controller.alternatives.single);
      await tester.pump();
      expect(asked.skip(4), [other, northAndEast]);
      expect(controller.route!.duration, closeTo(other.duration + 60, 1));
      controller.dispose();
    });

    testWidgets('forgets old traffic after updateRoute', (tester) async {
      var isBusy = true;
      final controller = NavigationController(
        requestTraffic: (route) async => isBusy ? slower(route) : route,
        trafficInterval: const Duration(minutes: 1),
      );
      start(controller);
      await tester.pump();
      expect(controller.routeWithoutTraffic, northAndEast);
      final own = controller.routeWithoutTraffic!.copyWith(
        annotations: const [SegmentAnnotation(speed: 9), SegmentAnnotation()],
      );
      controller.updateRoute(own);
      await tester.pump();
      expect(controller.route!.annotations.first.speed, 9);
      expect(controller.route!.duration, closeTo(own.duration + 120, 1));
      isBusy = false;
      await tester.pump(const Duration(minutes: 1));
      send(0, 0);
      await tester.pump();
      expect(controller.route, own);
      expect(controller.alerts, isEmpty);
      controller.dispose();
    });

    testWidgets('keeps the traffic of the routes that work', (tester) async {
      final controller = NavigationController(
        requestTraffic: (route) async =>
            route == other ? throw StateError('offline') : slower(route),
        onError: (error, _) => errors.add(error),
      );
      start(controller, alternatives: [other]);
      await tester.pump();
      expect(
        controller.route!.duration,
        closeTo(northAndEast.duration + 120, 1),
      );
      expect(controller.alternatives.single.route, other);
      expect(errors, [isStateError]);
      controller.dispose();
    });

    testWidgets('reports a route with another line', (tester) async {
      final controller = NavigationController(
        requestTraffic: (_) async => other,
        onError: (error, _) => errors.add(error),
      );
      start(controller);
      await tester.pump();
      expect(errors, [isStateError]);
      expect(controller.route, northAndEast);
      controller.dispose();
    });

    testWidgets('comes together with that of the service', (tester) async {
      var isOffline = false;
      final jam = northAndEast.copyWith(
        annotations: const [
          SegmentAnnotation(congestion: .low),
          SegmentAnnotation(congestion: .low),
        ],
      );
      final controller = NavigationController(
        requestRoute: (_, _) async => [jam],
        alternativesInterval: const Duration(seconds: 10),
        requestTraffic: (route) async =>
            isOffline ? throw StateError('offline') : slower(route),
        onError: (error, _) => errors.add(error),
      );
      start(controller);
      await tester.pump();
      send(0, 0);
      final durations = <int>{};
      controller.addListener(
        () => durations.add(controller.route!.duration.round()),
      );
      await tester.pump(const Duration(seconds: 11));
      send(0, 10);
      await tester.pump();
      expect(controller.route!.annotations.first.congestion, Congestion.low);
      isOffline = true;
      await tester.pump(const Duration(seconds: 11));
      send(0, 20);
      await tester.pump();
      expect(errors, [isStateError]);
      expect(durations, {(northAndEast.duration + 120).round()});
      expect(controller.alerts, hasLength(1));
      controller.dispose();
    });

    testWidgets('keeps the trip after an error or the end', (tester) async {
      final answers = <Completer<NavigationRoute>>[];
      final controller = NavigationController(
        requestTraffic: (_) {
          answers.add(Completer());
          return answers.last.future;
        },
        onError: (error, _) => errors.add(error),
      );
      start(controller);
      send(0, 0);
      answers.single.completeError('offline');
      await tester.pump();
      expect(errors, ['offline']);
      expect(controller.route, northAndEast);

      controller.replaceRoute(other);
      final own = other.copyWith(incidents: const []);
      controller.updateRoute(own);
      answers[1].complete(slower(other));
      await tester.pump();
      // That answer is for the route from before.
      expect(controller.route, own);
      expect(answers, hasLength(3));
      controller.stop();
      answers.last.complete(slower(own));
      await tester.pump();
      expect(controller.route, isNull);
      controller.dispose();
    });
  });

  group('the traffic', () {
    NavigationRoute busy(NavigationRoute route, {double factor = 3}) =>
        route.copyWith(
          annotations: const [
            SegmentAnnotation(congestion: .low),
            SegmentAnnotation(congestion: .severe),
          ],
          steps: [
            for (final step in route.steps)
              step.copyWith(duration: step.duration * factor),
          ],
        );

    testWidgets('updates the time of arrival', (tester) async {
      for (final updatesTraffic in [true, false]) {
        unawaited(locations.close());
        locations = StreamController(sync: true);
        final controller = create(
          requestRoute: () async => [busy(northAndEast)],
          alternativesInterval: const Duration(seconds: 1),
          updatesTraffic: updatesTraffic,
        );
        start(controller);
        await tester.pump(const Duration(seconds: 2));
        send(0, 500);
        final before = controller.state!.durationRemaining;
        final step = controller.state!.step.instruction;
        await tester.pump();
        expect(before, closeTo(150, 1));
        final state = controller.state!;
        expect(
          state.durationRemaining,
          closeTo(updatesTraffic ? 450 : 150, 2),
        );
        expect(state.distanceOnRoute, closeTo(500, 1));
        expect(state.step.instruction, step);
        expect(controller.alerts, hasLength(updatesTraffic ? 1 : 0));
        controller.dispose();
      }
    });

    testWidgets('of the app stays after an answer without any', (tester) async {
      final controller = create(
        requestRoute: () async => [northAndEast],
        alternativesInterval: const Duration(seconds: 1),
      );
      start(controller);
      send(0, 0);
      controller.updateRoute(
        busy(northAndEast).copyWith(
          incidents: const [Incident(id: 'a', type: .accident, startIndex: 1)],
        ),
      );
      final route = controller.route;
      await tester.pump(const Duration(seconds: 2));
      send(0, 50);
      await tester.pump();
      expect(requests, hasLength(1));
      expect(controller.route, route);
      controller.dispose();
    });

    testWidgets('changes the comparison with alternatives', (tester) async {
      final other = routeOf([
        [at(0, 0), at(0, 500), at(1000, 500), at(1000, 1000)],
      ]);
      final controller = create();
      start(controller, alternatives: [other]);
      send(0, 0);
      expect(
        controller.alternatives.single.timeDifference.inSeconds,
        closeTo(0, 5),
      );
      controller.updateRoute(busy(northAndEast));
      // From the fork after 500 m on, 1500 m take three times as long.
      expect(
        controller.alternatives.single.timeDifference.inSeconds,
        closeTo(150 - 450, 15),
      );
      controller.dispose();
    });

    testWidgets('has one alert for a jam that moves', (tester) async {
      final route = routeOf([
        [for (var i = 0; i <= 40; i++) at(0, i * 100)],
      ]);
      NavigationRoute jam(int from, int to) => route.copyWith(
        annotations: [
          for (var i = 0; i < 40; i++)
            SegmentAnnotation(congestion: i >= from && i < to ? .severe : .low),
        ],
      );
      final controller = create()
        ..start(NavigationSession(jam(10, 14)), locations.stream);
      send(0, 300);
      controller.updateRoute(jam(13, 17));
      send(0, 400);
      controller.updateRoute(jam(15, 20));
      send(0, 600);
      expect(events.whereType<AlertAhead>(), hasLength(1));
      controller.dispose();
    });

    testWidgets('leaves out incidents at another time', (tester) async {
      final now = clock.now();
      final controller = create()
        ..start(
          NavigationSession(
            northAndEast.copyWith(
              incidents: [
                Incident(
                  id: 'over',
                  type: .accident,
                  startIndex: 1,
                  endsAt: now.subtract(const Duration(minutes: 1)),
                ),
                Incident(
                  id: 'tomorrow',
                  type: .construction,
                  startIndex: 1,
                  startsAt: now.add(const Duration(days: 1)),
                ),
                // The user needs 100 s.
                Incident(
                  id: 'soon',
                  type: .roadClosure,
                  startIndex: 1,
                  startsAt: now.add(const Duration(seconds: 60)),
                ),
              ],
            ),
          ),
          locations.stream,
        );
      send(0, 0);
      expect(
        [
          for (final alert in controller.alerts.cast<IncidentAlert>())
            alert.incident.id,
        ],
        ['soon'],
      );
      controller.dispose();
    });

    testWidgets('can come from the app', (tester) async {
      final controller = create();
      expect(() => controller.updateRoute(northAndEast), throwsStateError);
      start(controller);
      send(0, 100);
      expect(controller.currentAlert, isNull);
      final lights = [const TrafficControl(type: .trafficLight, distance: 400)];
      controller.updateRoute(
        busy(northAndEast).copyWith(trafficControls: lights),
      );
      expect(controller.currentAlert, isA<TrafficAlert>());
      expect(controller.trafficControls, lights);
      expect(events.whereType<AlertAhead>(), hasLength(1));
      // The same traffic jam in newer data is no news.
      controller.updateRoute(busy(northAndEast, factor: 2));
      expect(events.whereType<AlertAhead>(), hasLength(1));
      expect(
        () => controller.updateRoute(
          routeOf([
            [at(0, 0), at(0, 1000)],
          ]),
        ),
        throwsArgumentError,
      );
      controller.dispose();
    });
  });

  testWidgets('alerts are those of the app', (tester) async {
    final controller = NavigationController(
      onEvent: events.add,
      alertDistance: 200,
      findAlerts: (route) => const [
        CustomAlert(distance: 800, endDistance: 900, text: 'School'),
        CustomAlert(distance: 500, text: 'Ferry'),
      ],
    );
    start(controller);
    String? alertAt(double north) {
      send(0, north);
      return switch (controller.currentAlert) {
        CustomAlert(:final text) => text,
        _ => null,
      };
    }

    expect(alertAt(200), isNull);
    expect(alertAt(350), 'Ferry');
    expect(alertAt(450), 'Ferry');
    expect(alertAt(550), isNull);
    expect(alertAt(850), 'School');
    expect(alertAt(950), isNull);
    expect(controller.alerts, isEmpty);
    expect(events.whereType<AlertAhead>(), hasLength(2));
    controller.dispose();
  });
}
