import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';

import 'routes.dart';

void main() {
  /// North for 500 m, then east for 500 m.
  final corner = routeOf([
    [at(0, 0), at(0, 500)],
    [at(0, 500), at(500, 500)],
  ]);

  /// Drives along [route], and checks the place on it after each location.
  void expectFollows(
    NavigationRoute route, {
    bool Function(double distance)? isMissing,
    int seed = 1,
  }) {
    final session = NavigationSession(route);
    for (final (distance, location) in drive(route, seed: seed)) {
      if (isMissing?.call(distance) ?? false) continue;
      final state = session.update(location);
      if (state.status == .arrived) {
        expect(distance, greaterThan(route.distance - 50));
        return;
      }
      expect(state.status, TripStatus.onRoute, reason: 'at $distance m');
      expect(
        state.distanceOnRoute,
        closeTo(distance, 25),
        reason: 'at $distance m',
      );
    }
    fail('The user never arrived');
  }

  group('follows the route', () {
    final salzburg = NavigationRoute.parseOsrm(
      File('test/salzburg.json').readAsStringSync(),
    ).first;
    final out = [
      [at(0, 0), at(0, 500)],
      [at(0, 500), at(400, 500)],
    ];
    final back = [
      for (final line in out.reversed) line.reversed.toList(),
    ];

    test('with an inaccurate GPS', () {
      for (var seed = 0; seed < 20; seed++) {
        expectFollows(salzburg, seed: seed);
      }
    });

    test('without any location near a maneuver', () {
      for (final step in salzburg.steps) {
        final maneuver = salzburg.distanceAt(step.endIndex);
        for (final gap in [40, 300]) {
          // The user has to come back before the destination.
          if (maneuver + gap > salzburg.distance - 50) continue;
          expectFollows(
            salzburg,
            isMissing: (distance) =>
                distance > 0 && (distance - maneuver).abs() < gap,
          );
        }
      }
    });

    test('out and back on the same road', () {
      for (var seed = 0; seed < 20; seed++) {
        expectFollows(routeOf([...out, ...back]), seed: seed);
      }
    });

    test('twice around the block', () {
      final block = [
        [at(0, 0), at(0, 300)],
        [at(0, 300), at(300, 300)],
        [at(300, 300), at(300, 0)],
        [at(300, 0), at(0, 0)],
      ];
      for (var seed = 0; seed < 20; seed++) {
        expectFollows(routeOf([...block, ...block]), seed: seed);
      }
    });

    test('across the 180th meridian', () {
      const west = GeoPoint(lat: -17, lon: 179.995);
      const east = GeoPoint(lat: -17, lon: -179.995);
      expectFollows(
        routeOf([
          [west, east],
        ]),
      );
    });

    test('from the middle', () {
      final session = NavigationSession(corner);
      final state = session.update(location(at(200, 503)));
      expect(state.distanceOnRoute, closeTo(700, 1));
      expect(state.stepIndex, 1);
    });
  });

  group('off the route', () {
    test('is reported with the first location that is too far away', () {
      final session = NavigationSession(corner)..update(location(at(0, 200)));
      expect(session.update(location(at(45, 210))).status, TripStatus.onRoute);
      final state = session.update(location(at(60, 220), course: 90));
      expect(state.status, TripStatus.offRoute);
      expect(state.distanceToRoute, closeTo(60, 1));
      expect(state.position, at(60, 220));
      expect(state.course, 90);
      expect(state.visualInstruction, isNull);
      expect(state.spokenInstruction, isNull);
    });

    test('needs an accurate location, also to end', () {
      final session = NavigationSession(corner)..update(location(at(0, 200)));
      TripStatus update(double east, double accuracy) =>
          session.update(location(at(east, 210), accuracy: accuracy)).status;
      expect(update(60, 20), TripStatus.onRoute);
      expect(update(60, 10), TripStatus.offRoute);
      expect(update(0, 20), TripStatus.offRoute);
      expect(update(0, 10), TripStatus.onRoute);
    });

    test('ends farther along the route after a shortcut', () {
      final session = NavigationSession(corner)
        ..update(location(at(0, 200)))
        ..update(location(at(100, 300)))
        ..update(location(at(200, 400)));
      expect(session.state!.status, TripStatus.offRoute);
      final state = session.update(location(at(300, 500)));
      expect(state.status, TripStatus.onRoute);
      expect(state.distanceOnRoute, closeTo(800, 1));
    });

    test('ends on the part that the user already passed', () {
      final session = NavigationSession(corner)
        ..update(location(at(0, 400)))
        ..update(location(at(-100, 300)));
      expect(session.state!.status, TripStatus.offRoute);
      final state = session.update(location(at(0, 100)));
      expect(state.status, TripStatus.onRoute);
      expect(state.distanceOnRoute, closeTo(100, 1));
    });

    test('ends on the way back of the route', () {
      final route = routeOf([
        [at(0, 0), at(0, 1000)],
        [at(0, 1000), at(0, 0)],
      ]);
      final session = NavigationSession(route)
        ..update(location(at(0, 400)))
        ..update(location(at(100, 700)))
        ..update(location(at(100, 720)));
      expect(session.state!.status, TripStatus.offRoute);
      final state = session.update(
        location(at(0, 700), course: 180, speed: 10),
      );
      expect(state.distanceOnRoute, closeTo(1300, 1));
    });

    test('does not end past a stop that the user skipped', () {
      // To a stop at the end of a side road, and back.
      final route = routeOf(
        [
          [at(0, 0), at(0, 500)],
          [at(0, 500), at(400, 500)],
          [at(400, 500), at(0, 500)],
          [at(0, 500), at(0, 1000)],
        ],
        stops: [1],
      );
      final session = NavigationSession(route);
      for (var north = 0.0; north <= 700; north += 14) {
        session.update(location(at(0, north)));
      }
      expect(session.state!.status, TripStatus.offRoute);
      expect(session.state!.remainingWaypoints, hasLength(2));
    });

    group('in the wrong direction', () {
      test('is reported after 50 m, and ends when the user turns', () {
        final session = NavigationSession(corner)..update(location(at(0, 300)));
        TripState drive(double north, double course) => session.update(
          location(at(0, north), course: course, speed: 10),
        );
        expect(drive(280, 180).status, TripStatus.onRoute);
        expect(drive(260, 180).status, TripStatus.onRoute);
        final state = drive(240, 180);
        expect(state.status, TripStatus.offRoute);
        expect(state.isWrongWay, isTrue);
        expect(state.position, at(0, 240));
        expect(state.course, 180);
        // The trip goes on with it after a restart.
        final saved = NavigationSession(corner, savedTrip: session.toJson());
        expect(saved.state!.isWrongWay, isTrue);
        // Standing changes nothing.
        expect(session.update(location(at(0, 239))).isWrongWay, isTrue);
        final back = drive(250, 0);
        expect(back.status, TripStatus.onRoute);
        expect(back.isWrongWay, isFalse);
        expect(back.distanceOnRoute, closeTo(250, 1));
      });

      test('goes on with the way back of the route', () {
        // The user turns before the end of the way out.
        final session = NavigationSession(
          routeOf([
            [at(0, 0), at(0, 1000)],
            [at(0, 1000), at(0, 0)],
          ]),
        )..update(location(at(0, 800), course: 0, speed: 10));
        for (final north in [780.0, 760.0, 740.0]) {
          session.update(location(at(0, north), course: 180, speed: 10));
        }
        final state = session.state!;
        expect(state.status, TripStatus.onRoute);
        expect(state.distanceOnRoute, closeTo(1260, 1));
      });

      test('is reported to a pedestrian', () {
        for (final speed in [null, 1.4]) {
          final session = NavigationSession(corner)
            ..update(location(at(0, 300)));
          DeviceLocation walk(double north) => location(
            at(0, north),
            course: speed == null ? null : 180,
            speed: speed,
          );
          for (var north = 300.0; north > 260; north -= 1.4) {
            expect(session.update(walk(north)).isWrongWay, isFalse);
          }
          for (var north = 260.0; north > 230; north -= 1.4) {
            session.update(walk(north));
          }
          expect(session.state!.isWrongWay, isTrue, reason: 'speed $speed');
          // Also far behind the place where it was noticed.
          for (var north = 230.0; north > 100; north -= 1.4) {
            expect(session.update(walk(north)).isWrongWay, isTrue);
          }
        }
      });

      test('stays around a corner', () {
        final session = NavigationSession(corner)
          ..update(location(at(100, 500), course: 90, speed: 10));
        for (var east = 86.0; east > 0; east -= 14) {
          session.update(location(at(east, 500), course: 270, speed: 10));
        }
        expect(session.state!.isWrongWay, isTrue);
        for (final (east, north, course) in [
          (2.0, 497.0, 250.0),
          (0.0, 485.0, 200.0),
          (0.0, 471.0, 180.0),
          (0.0, 300.0, 180.0),
        ]) {
          final state = session.update(
            location(at(east, north), course: course, speed: 10),
          );
          expect(state.isWrongWay, isTrue, reason: 'at $east, $north');
        }
        // A side road is no wrong direction, but still off the route.
        for (final east in [20.0, 40.0, 60.0, 80.0]) {
          session.update(location(at(east, 300), course: 90, speed: 10));
        }
        expect(session.state!.isWrongWay, isFalse);
        expect(session.state!.status, TripStatus.offRoute);
      });

      test('needs accurate locations', () {
        final session = NavigationSession(corner)..update(location(at(0, 400)));
        for (final north in [373.0, 346.0, 300.0]) {
          final state = session.update(location(at(0, north), accuracy: 45));
          expect(state.status, TripStatus.onRoute);
        }
      });

      test('is reported on the way back of the route', () {
        for (final stops in [
          <int>[],
          [0],
        ]) {
          final session = NavigationSession(
            routeOf([
              [at(0, 0), at(0, 1000)],
              [at(0, 1000), at(0, 0)],
            ], stops: stops),
          )..update(location(at(0, 900), course: 0, speed: 10));
          for (var north = 920.0; north <= 1000; north += 20) {
            session.update(location(at(0, north), course: 0, speed: 10));
          }
          for (var north = 980.0; north >= 500; north -= 20) {
            session.update(location(at(0, north), course: 180, speed: 10));
          }
          expect(session.state!.distanceOnRoute, closeTo(1500, 1));
          for (var north = 520.0; north <= 620; north += 20) {
            session.update(location(at(0, north), course: 0, speed: 10));
          }
          expect(session.state!.isWrongWay, isTrue);
          expect(session.state!.distanceOnRoute, closeTo(1460, 1));
        }
      });

      test('can be ignored', () {
        final session = NavigationSession(
          corner,
          offRouteRule: const OffRouteRule(maxWrongWay: null),
        )..update(location(at(0, 300)));
        for (var north = 280.0; north > 100; north -= 20) {
          session.update(location(at(0, north), course: 180, speed: 10));
        }
        expect(session.state!.status, TripStatus.onRoute);
      });
    });

    test('follows a rule of the app', () {
      final session = NavigationSession(corner, offRouteRule: const _Never())
        ..update(location(at(0, 200)));
      expect(
        session.update(location(at(300, 200))).status,
        TripStatus.onRoute,
      );
    });
  });

  group('instructions', () {
    test('change with the distance to the maneuver', () {
      final session = NavigationSession(corner);
      var state = session.update(location(at(0, 0)));
      expect(
        state.visualInstruction,
        corner.steps.first.visualInstructions.first,
      );
      expect(state.spokenInstruction, isNull);
      expect(
        session.update(location(at(0, 390))).spokenInstruction,
        isNull,
      );
      state = session.update(location(at(0, 405)));
      expect(
        state.visualInstruction,
        corner.steps.first.visualInstructions.last,
      );
      final spoken = state.spokenInstruction;
      expect(spoken!.text, 'Maneuver 0');
      expect(
        session.update(location(at(0, 420))).spokenInstruction,
        same(spoken),
      );
    });

    test('do not change back and forth at a maneuver', () {
      final session = NavigationSession(corner)
        ..update(location(at(0, 490)))
        ..update(location(at(3, 501)));
      expect(session.state!.stepIndex, 1);
      final state = session.update(location(at(0, 490)));
      expect(state.stepIndex, 1);
      // Back for real.
      session.update(location(at(0, 475)));
      expect(session.update(location(at(0, 460))).stepIndex, 0);
    });
  });

  group('progress', () {
    test('has the distance and the time that are left', () {
      final state = NavigationSession(corner).update(location(at(0, 200)));
      expect(state.distanceToManeuver, closeTo(300, 1));
      expect(state.durationToManeuver, closeTo(30, 0.1));
      expect(state.distanceRemaining, closeTo(800, 1));
      expect(state.durationRemaining, closeTo(80, 0.1));
      expect(state.course, closeTo(0, 0.1));
      expect(state.position.distanceTo(at(0, 200)), lessThan(0.01));
    });

    test('uses the time of each segment', () {
      final route = routeOf(
        [
          [at(0, 0), at(0, 100), at(0, 200)],
        ],
        annotations: const [
          // Scaled to the 20 seconds of the step.
          SegmentAnnotation(duration: 9),
          SegmentAnnotation(
            duration: 1,
            speedLimit: MaximumSpeed(50, .kilometersPerHour),
          ),
        ],
      );
      final session = NavigationSession(route);
      expect(
        session.update(location(at(0, 50))).durationRemaining,
        closeTo(11, 0.1),
      );
      final state = session.update(location(at(0, 110)));
      expect(state.durationRemaining, closeTo(1.8, 0.1));
      expect(
        state.annotation!.speedLimit,
        const MaximumSpeed(50, .kilometersPerHour),
      );
    });

    test('visits the stops, and ends at the destination', () {
      final route = routeOf(
        [
          [at(0, 0), at(0, 500)],
          [at(0, 500), at(500, 500)],
        ],
        stops: [0],
      );
      final session = NavigationSession(route);
      expect(
        session.update(location(at(0, 460))).remainingWaypoints,
        hasLength(2),
      );
      expect(
        session.update(location(at(0, 480))).remainingWaypoints,
        hasLength(1),
      );
      session.update(location(at(200, 500)));
      expect(
        session.update(location(at(460, 500))).status,
        TripStatus.onRoute,
      );
      final state = session.update(location(at(480, 500)));
      expect(state.status, TripStatus.arrived);
      expect(state.remainingWaypoints, isEmpty);
      // Nothing changes after the arrival.
      expect(
        session.update(location(at(0, 0))).status,
        TripStatus.arrived,
      );
    });

    test('does not arrive at the start of a round trip', () {
      final route = routeOf([
        [at(0, 0), at(0, 300)],
        [at(0, 300), at(300, 0)],
        [at(300, 0), at(0, 0)],
      ]);
      for (final course in [0.0, 90.0, 180.0, 270.0]) {
        // From a parking lot next to the start.
        final session = NavigationSession(route)
          ..update(location(at(-70, -20)));
        expect(session.state!.status, TripStatus.offRoute);
        final state = session.update(
          location(at(-8, 2), course: course, speed: 3),
        );
        expect(state.status, TripStatus.onRoute, reason: 'course $course');
        expect(state.distanceOnRoute, lessThan(20));
      }
    });
  });

  group('without GPS', () {
    DateTime after(int seconds) => start.add(Duration(seconds: seconds));

    test('moves on with the last speed for a limited time', () {
      final session = NavigationSession(
        corner,
        estimation: const .lastSpeed(maxDuration: Duration(seconds: 40)),
      )..update(location(at(0, 200), speed: 15));
      var state = session.estimate(after(10))!;
      expect(state.isEstimated, isTrue);
      expect(state.distanceOnRoute, closeTo(350, 1));
      state = session.estimate(after(30))!;
      expect(state.stepIndex, 1);
      expect(state.distanceOnRoute, closeTo(650, 1));
      expect(
        session.estimate(after(1000))!.distanceOnRoute,
        closeTo(800, 1),
      );
      expect(session.state!.distanceOnRoute, closeTo(200, 1));
    });

    test('measures the speed if the device reports none', () {
      final session = NavigationSession(corner)
        ..update(location(at(0, 100)))
        ..update(location(at(0, 120), seconds: 1, speed: -1));
      expect(session.estimate(after(6))!.distanceOnRoute, closeTo(220, 1));
    });

    test('goes on with the speed of the route', () {
      // The route takes 1 s for 10 m.
      final session = NavigationSession(
        corner,
        estimation: const .routeSpeed(maxDuration: Duration(seconds: 50)),
      )..update(location(at(0, 400), speed: 3));
      double estimate(int seconds) =>
          session.estimate(after(seconds))!.distanceOnRoute;
      expect(estimate(5), closeTo(450, 1));
      expect(estimate(40), closeTo(800, 1));
      expect(estimate(50), closeTo(900, 1));
      expect(estimate(1000), closeTo(900, 1));
    });

    test('does not move a user who stood', () {
      final session = NavigationSession(
        corner,
        estimation: const .routeSpeed(),
      )..update(location(at(0, 400), speed: 0));
      expect(session.estimate(after(60))!.distanceOnRoute, closeTo(400, 1));
    });

    test('can stay at the last location', () {
      final session = NavigationSession(corner, estimation: const .none())
        ..update(location(at(0, 200), speed: 10));
      for (final state in [
        session.estimate(after(60))!,
        session.update(location(at(300, 100), seconds: 5, accuracy: 800)),
      ]) {
        expect(state.isEstimated, isFalse);
        expect(state.distanceOnRoute, closeTo(200, 1));
      }
    });

    test('never arrives', () {
      final session = NavigationSession(corner)
        ..update(location(at(400, 500), speed: 30));
      final state = session.estimate(after(60))!;
      expect(state.status, TripStatus.onRoute);
      expect(state.distanceRemaining, closeTo(0, 0.1));
    });

    test('does not use an inaccurate location', () {
      final session = NavigationSession(corner)
        ..update(location(at(0, 200), speed: 10));
      final state = session.update(
        location(at(300, 100), seconds: 5, accuracy: 800),
      );
      expect(state.isEstimated, isTrue);
      expect(state.distanceOnRoute, closeTo(250, 1));
    });

    test('goes on behind the tunnel', () {
      final session = NavigationSession(corner)
        ..update(location(at(0, 200), speed: 10))
        ..estimate(after(60));
      final state = session.update(location(at(250, 500), seconds: 60));
      expect(state.isEstimated, isFalse);
      expect(state.distanceOnRoute, closeTo(750, 1));
    });
  });

  test('goes on with a saved trip', () {
    final session = NavigationSession(corner)
      ..update(location(at(0, 100)))
      ..update(location(at(0, 510), seconds: 41, course: 10));
    final saved = jsonDecode(jsonEncode(session.toJson())) as Map;
    final resumed = NavigationSession(corner, savedTrip: saved.cast());
    expect(resumed.toJson(), session.toJson());
    expect(resumed.state!.stepIndex, 1);
    expect(resumed.state!.startedAt, start);
    final next = location(at(100, 500), seconds: 50);
    expect(
      resumed.update(next).distanceOnRoute,
      session.update(next).distanceOnRoute,
    );
    expect(
      () => NavigationSession(
        routeOf([
          [at(0, 0), at(0, 50)],
        ]),
        savedTrip: saved.cast(),
      ),
      throwsFormatException,
    );
  });

  test('keeps the start and the distance on a new route', () {
    final session = NavigationSession(corner)
      ..update(location(at(0, 0)))
      ..update(location(at(200, 0), seconds: 20));
    expect(session.state!.status, TripStatus.offRoute);
    final state = session.changeRoute(
      routeOf([
        [at(200, 0), at(200, 500)],
      ]),
    )!;
    expect(state.status, TripStatus.onRoute);
    expect(state.startedAt, start);
    expect(state.distanceTraveled, closeTo(200, 1));
    expect(state.distanceRemaining, closeTo(500, 1));
  });
}

final class const _Never() extends OffRouteRule {
  @override
  bool isOffRoute(
    DeviceLocation location, {
    required double distanceToRoute,
    required bool wasOffRoute,
  }) => false;
}
