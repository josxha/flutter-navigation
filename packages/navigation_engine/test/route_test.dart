import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';

import 'routes.dart';

void main() {
  group('parseOsrm', () {
    test('reads a response of Valhalla', () {
      final json = File('test/salzburg.json').readAsStringSync();
      final route = NavigationRoute.parseOsrm(json).first;
      final response = jsonDecode(json) as Map<String, Object?>;
      final expected = (response['routes']! as List).first as Map;
      expect(route.distance, closeTo(expected['distance'] as num, 30));
      expect(route.duration, closeTo(expected['duration'] as num, 1));
      expect(route.steps.first.maneuverType, ManeuverType.depart);
      expect(route.steps.last.maneuverType, ManeuverType.arrive);
      expect(route.steps.first.instruction, isNotEmpty);
      expect(route.steps.first.visualInstructions, isNotEmpty);
      expect(route.steps.first.spokenInstructions, isNotEmpty);
      expect(route.waypoints.first.index, 0);
      expect(route.waypoints.last.index, route.geometry.length - 1);
      expect(
        route.waypoints.last.position.distanceTo(route.geometry.last),
        lessThan(20),
      );
    });

    test('reads legs, waypoints, annotations, incidents and lanes', () {
      // Two legs with two segments each, with a waypoint in the first one.
      Map<String, Object?> leg(String line, {bool hasVia = false}) => {
        'annotation': {
          'duration': [1, 2],
          'maxspeed': [
            {'none': true},
            if (hasVia) {'unknown': true} else {'speed': 50, 'unit': 'km/h'},
          ],
        },
        'via_waypoints': [
          if (hasVia) {'waypoint_index': 1, 'geometry_index': 1},
        ],
        'incidents': [
          {
            'id': 'a',
            'type': 'road_closure',
            'closed': true,
            'geometry_index_start': 1,
            'geometry_index_end': 2,
          },
        ],
        'steps': [
          {
            'geometry': line,
            'duration': 3,
            'name': '',
            'exits': '1; 2',
            'driving_side': 'left',
            'maneuver': {
              'type': 'roundabout',
              'modifier': 'slight left',
              'exit': 2,
            },
            'bannerInstructions': [
              {
                'distanceAlongGeometry': 50,
                'primary': {
                  'type': 'new type',
                  'text': 'A',
                  'components': <Object>[],
                },
                'sub': {
                  'text': '',
                  'components': [
                    {
                      'type': 'lane',
                      'active': true,
                      'directions': ['left', 'straight'],
                      'active_direction': 'left',
                    },
                  ],
                },
              },
            ],
          },
        ],
      };
      final route = NavigationRoute.parseOsrm(
        jsonEncode({
          'code': 'Ok',
          'waypoints': [
            for (var i = 0; i < 4; i++)
              {
                'location': [i, 0],
                'name': 'W$i',
              },
          ],
          'routes': [
            {
              'legs': [
                // (0, 0), (0, 1), (0, 2) and (0, 2), (0, 3), (0, 4).
                leg('???_ibE?_ibE', hasVia: true),
                leg('?_seK?_ibE?_ibE'),
              ],
            },
          ],
        }),
        polylinePrecision: 5,
      ).single;
      expect(
        [for (final point in route.geometry) point.lon],
        [0, 1, 2, 3, 4],
      );
      expect(
        [for (final waypoint in route.waypoints) waypoint.index],
        [0, 1, 2, 4],
      );
      expect(
        [for (final waypoint in route.waypoints) waypoint.isStop],
        [true, false, true, true],
      );
      expect(route.waypoints.last.name, 'W3');
      expect(
        [for (final annotation in route.annotations) annotation.duration],
        [1, 2, 1, 2],
      );
      expect(route.annotations.first.speedLimit, const NoSpeedLimit());
      expect(route.annotations[1].speedLimit, isNull);
      expect(
        route.annotations[3].speedLimit,
        const MaximumSpeed(50, .kilometersPerHour),
      );
      expect(route.durationTo(route.distanceAt(1)), closeTo(1, 0.001));
      expect(route.incidents.last.startIndex, 3);
      expect(route.incidents.last.endIndex, 4);
      expect(route.incidents.last.isClosed, isTrue);
      final step = route.steps.last;
      expect((step.startIndex, step.endIndex), (2, 4));
      expect(step.instruction, isNull);
      expect(step.roadName, isNull);
      expect(step.exits, ['1', '2']);
      expect(step.drivingSide, DrivingSide.left);
      expect(step.maneuverType, ManeuverType.roundabout);
      expect(step.maneuverModifier, ManeuverModifier.slightLeft);
      expect(step.roundaboutExit, 2);
      final banner = step.visualInstructions.single;
      expect(banner.primary.maneuverType, isNull);
      expect(banner.sub!.lanes.single.isActive, isTrue);
      expect(banner.sub!.lanes.single.activeDirection, 'left');
    });

    test('writes the instructions for a response of OSRM', () {
      Map<String, Object?> step(
        String geometry,
        Map<String, Object?> maneuver, {
        String? ref,
      }) => {
        'geometry': geometry,
        'duration': 10,
        'name': '',
        'ref': ref,
        'driving_side': 'right',
        'maneuver': maneuver,
      };
      final route = NavigationRoute.parseOsrm(
        jsonEncode({
          'code': 'Ok',
          'routes': [
            {
              'legs': [
                {
                  'steps': [
                    step('???_ibE', {'type': 'depart'}),
                    step('?_ibE?_ibE', {
                      'type': 'roundabout',
                      'exit': 1,
                      'bearing_before': 350,
                    }, ref: 'B 1'),
                    step('?_seK?_ibE', {
                      'type': 'exit roundabout',
                      'bearing_after': 80,
                    }),
                    step('?_}hQ', {'type': 'arrive'}),
                  ],
                },
              ],
            },
          ],
        }),
        polylinePrecision: 5,
      ).single;
      final banners = [
        for (final step in route.steps) step.visualInstructions.firstOrNull,
      ];
      expect(banners[0]!.primary.text, 'B 1');
      expect(banners[0]!.primary.maneuverType, ManeuverType.roundabout);
      // To the right, counterclockwise.
      expect(banners[0]!.primary.roundaboutDegrees, 90);
      expect(banners[1]!.primary.text, isEmpty);
      expect(banners[2]!.primary.maneuverType, ManeuverType.arrive);
      expect(banners[3], isNull);
      expect(route.steps[1].roadName, 'B 1');
    });

    test('throws a FormatException for anything else', () {
      for (final response in [
        'no json',
        '[]',
        '{}',
        '{"code": "Ok", "routes": [{}]}',
        '{"code": "Ok", "routes": [{"legs": [{"steps": [{}]}]}]}',
        '{"code": "Ok", "routes": [{"legs": []}]}',
      ]) {
        expect(
          () => NavigationRoute.parseOsrm(response),
          throwsFormatException,
          reason: response,
        );
      }
    });
  });

  test('does not accept a broken polyline', () {
    for (final geometry in ['_', '?', ' ?']) {
      final response = jsonEncode({
        'code': 'Ok',
        'routes': [
          {
            'legs': [
              {
                'steps': [
                  {'geometry': geometry},
                ],
              },
            ],
          },
        ],
      });
      expect(
        () => NavigationRoute.parseOsrm(response),
        throwsFormatException,
      );
    }
  });

  test('needs steps that cover the line', () {
    RouteStep step(int start, int end) =>
        RouteStep(startIndex: start, endIndex: end, duration: 1);
    for (final steps in [
      <RouteStep>[],
      [step(0, 1)],
      [step(0, 1), step(0, 2)],
      [step(1, 2)],
    ]) {
      expect(
        () => NavigationRoute(
          geometry: [at(0, 0), at(0, 1), at(0, 2)],
          steps: steps,
        ),
        throwsArgumentError,
      );
    }
  });

  test('has a smooth direction', () {
    final route = routeOf([
      [at(0, 0), at(0, 100), at(100, 100), at(0, 100)],
    ]);
    expect(route.courseAt(0), closeTo(0, 0.1));
    expect(route.courseAt(95), inExclusiveRange(30, 60));
    expect(route.courseAt(150), closeTo(90, 0.1));
    expect(route.courseAt(300), closeTo(270, 0.1));
    // Where both points of the direction are at the same place.
    expect(route.courseAt(195).isFinite, isTrue);
  });

  test('simulates a drive', () async {
    final route = routeOf([
      [at(0, 0), at(0, 100)],
    ]);
    final locations = SimulatedDrive(
      route,
      speedFactor: 2,
      startDistance: 50,
    ).locations(start: start).toList();
    expect(
      [for (final l in locations) l.position.distanceTo(at(0, 0)).round()],
      [50, 70, 90, 100],
    );
    expect(locations[1].time, start.add(const Duration(seconds: 1)));
    expect(locations.first.speed, closeTo(10, 0.1));
    expect(
      await SimulatedDrive(
        route,
        interval: const Duration(milliseconds: 1),
        speedFactor: 2100,
      ).play().length,
      6,
    );
  });

  test('simulates a missed turn', () {
    final route = routeOf([
      [at(0, 0), at(0, 100)],
      [at(0, 100), at(100, 100)],
    ]);
    List<DeviceLocation> drive({
      double startDistance = 0,
      double leavingTurn = 0,
    }) => SimulatedDrive(
      route,
      leavingTurn: leavingTurn,
      interval: const Duration(seconds: 2),
      startDistance: startDistance,
      leavesRouteAt: 100,
      leavingDistance: 50,
    ).locations(start: start).toList();
    final locations = drive();
    expect(
      [for (final l in locations) l.position.distanceTo(at(0, 0)).round()],
      [0, 20, 40, 60, 80, 100, 120, 140, 150],
    );
    expect(locations.last.position.distanceTo(at(0, 150)), lessThan(1));
    expect(locations[6].course, closeTo(0, 0.1));
    expect(locations[6].speed, closeTo(10, 0.1));
    expect(locations.last.speed, 0);
    final west = drive(leavingTurn: -90).last;
    expect(west.position.distanceTo(at(-50, 100)), lessThan(1));
    expect(west.course, closeTo(270, 0.1));
    // The turn is behind the driver.
    expect(
      drive(startDistance: 120).last.position.distanceTo(at(100, 100)),
      lessThan(1),
    );
  });

  test('simulates a drive within the speed limits', () {
    // The service expects 10 m/s everywhere, and the first 50 m allow 5.
    final route = routeOf(
      [
        [at(0, 0), at(0, 50), at(0, 100), at(0, 150)],
      ],
      annotations: const [
        SegmentAnnotation(speedLimit: MaximumSpeed(18, .kilometersPerHour)),
        SegmentAnnotation(speedLimit: MaximumSpeed(72, .kilometersPerHour)),
        SegmentAnnotation(speedLimit: NoSpeedLimit()),
      ],
    );
    List<(int, int)> drive({required bool followsSpeedLimits}) => [
      for (final location in SimulatedDrive(
        route,
        interval: const Duration(seconds: 3),
        followsSpeedLimits: followsSpeedLimits,
      ).locations(start: start))
        (
          location.position.distanceTo(at(0, 0)).round(),
          location.speed!.round(),
        ),
    ];
    expect(drive(followsSpeedLimits: true), [
      (0, 5),
      (15, 5),
      (30, 5),
      (45, 5),
      (70, 10),
      (100, 10),
      (130, 7),
      (150, 0),
    ]);
    expect(drive(followsSpeedLimits: false).first, (0, 10));
  });

  test('takes data from other sources', () {
    const limit = MaximumSpeed(30, .milesPerHour);
    final route = routeOf(
      [
        [at(0, 0), at(0, 100)],
      ],
      annotations: const [
        SegmentAnnotation(duration: 20, congestion: .low, extras: {'a': 1}),
      ],
    );
    final changed = route.copyWith(
      annotations: [
        for (final annotation in route.annotations)
          annotation.copyWith(speedLimit: limit, congestion: .heavy),
      ],
      trafficControls: const [.new(type: .stop, distance: 10)],
    );
    expect(changed.trafficControls, hasLength(1));
    final annotation = changed.copyWith().annotations.single;
    expect(annotation.speedLimit, limit);
    expect(annotation.congestion, Congestion.heavy);
    expect(annotation.duration, 20);
    expect(annotation.extras, {'a': 1});
  });
}
