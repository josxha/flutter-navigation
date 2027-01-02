import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';
// Apps use it through the services.
import 'package:navigation_engine/src/osrm.dart';

import 'routes.dart';

void main() {
  // 1 km to the north, with a point every 100 m.
  final line = [for (var i = 0; i <= 10; i++) at(0, i * 100)];

  Map<String, Object?> place(GeoPoint point) => {
    'location': [point.lon, point.lat],
  };

  /// A leg along a part of [line], with what is special from a point on.
  Map<String, Object?> leg(
    int start,
    int end,
    Map<int, Map<String, Object?>> intersections, {
    List<String> countries = const [],
  }) => {
    'admins': [
      for (final code in countries) {'iso_3166_1': code},
    ],
    'steps': [
      {
        'geometry': encodePolyline(line.sublist(start, end + 1)),
        'duration': 10,
        'distance': (end - start) * 100,
        'maneuver': {'type': 'depart', ...place(line[start])},
        'intersections': [
          for (final MapEntry(:key, :value) in intersections.entries)
            {...place(line[key]), ...value},
        ],
      },
      {
        'geometry': encodePolyline([line[end], line[end]]),
        'duration': 0,
        'distance': 0,
        'maneuver': {'type': 'arrive', ...place(line[end])},
        'intersections': [place(line[end])],
      },
    ],
  };

  NavigationRoute read(List<Map<String, Object?>> legs, List<int> waypoints) =>
      NavigationRoute.parseOsrm(
        jsonEncode({
          'code': 'Ok',
          'routes': [
            {'legs': legs},
          ],
          'waypoints': [for (final index in waypoints) place(line[index])],
        }),
      ).single;

  List<(RouteSectionType, String?, int, int)> sectionsOf(
    NavigationRoute route,
  ) => [
    for (final RouteSection(:type, :name, :distance, :endDistance)
        in route.sections)
      (type, name, distance.round(), endDistance.round()),
  ];
  List<(String, int)> countriesOf(NavigationRoute route) => [
    for (final RouteCountry(:code, :distance) in route.countries)
      (code, distance.round()),
  ];

  test('a response has the special roads and the countries', () {
    final route = read(
      [
        leg(
          0,
          10,
          const {
            0: {'admin_index': 0},
            2: {
              'admin_index': 0,
              'classes': ['toll', 'motorway', 'unknown'],
              'toll_collection': {'type': 'toll_booth'},
            },
            3: {
              'admin_index': 0,
              'classes': ['toll', 'motorway'],
              'toll_collection': {'type': 'toll_gantry'},
            },
            5: {
              'admin_index': 1,
              'classes': ['toll', 'tunnel'],
              'tunnel_name': 'One',
            },
            6: {
              'admin_index': 1,
              'classes': ['tunnel'],
              'tunnel_name': 'Two',
            },
            8: {'admin_index': 1},
            9: {
              'classes': ['restricted'],
            },
          },
          countries: ['FR', 'IT'],
        ),
      ],
      [0, 10],
    );
    expect(sectionsOf(route), [
      (RouteSectionType.motorway, null, 200, 500),
      (RouteSectionType.toll, null, 200, 600),
      (RouteSectionType.tunnel, 'One', 500, 600),
      (RouteSectionType.tunnel, 'Two', 600, 800),
      (RouteSectionType.restricted, null, 900, 1000),
    ]);
    expect(countriesOf(route), [('FR', 0), ('IT', 500)]);
    expect(route.trafficControls.single.type, TrafficControlType.tollBooth);
    expect(route.trafficControls.single.distance, closeTo(200, 1));

    expect(route.sectionAt(550, .tunnel)!.name, 'One');
    expect(route.sectionAt(499, .tunnel), isNull);
    for (final distance in [550.0, 700.0]) {
      final (:start, :end) = route.stretchAt(distance, .tunnel)!;
      expect(start, closeTo(500, 1));
      expect(end, closeTo(800, 1));
    }
    expect(route.stretchAt(900, .tunnel), isNull);
    expect(route.countryAt(499), 'FR');
    expect(route.countryAt(1000), 'IT');
  });

  test('a road goes on after a stop', () {
    const toll = {
      'admin_index': 0,
      'classes': ['toll'],
    };
    final first = leg(0, 5, {3: toll}, countries: ['CH']);
    final second = leg(
      5,
      10,
      {
        5: toll,
        7: const {'admin_index': 1},
      },
      countries: ['CH', 'IT'],
    );
    final route = read([first, second], [0, 5, 10]);
    expect(sectionsOf(route), [(RouteSectionType.toll, null, 300, 700)]);
    expect(countriesOf(route), [('CH', 300), ('IT', 700)]);

    final track = readOsrmMatchings([
      jsonEncode({
        'code': 'Ok',
        'matchings': [
          {
            'legs': [first, second],
          },
        ],
        'tracepoints': [
          for (final index in [0, 5, 10])
            {...place(line[index]), 'matchings_index': 0},
        ],
      }),
    ]).single;
    expect(sectionsOf(track), sectionsOf(route));
    expect(countriesOf(track), countriesOf(route));
  });

  test('a response of OSRM has the lanes before a maneuver', () {
    final corner = [at(0, 0), at(0, 1000), at(1000, 1000)];
    Map<String, Object?> step(
      List<GeoPoint> line,
      Map<String, Object?> maneuver,
      List<Object?> lanes,
    ) => {
      'geometry': encodePolyline(line),
      'duration': 10,
      'name': 'Road',
      'maneuver': maneuver,
      'intersections': [
        {...place(line.first), 'lanes': lanes},
      ],
    };
    final route = NavigationRoute.parseOsrm(
      jsonEncode({
        'code': 'Ok',
        'waypoints': [place(corner.first), place(corner.last)],
        'routes': [
          {
            'legs': [
              {
                'steps': [
                  step(corner.sublist(0, 2), {'type': 'depart'}, []),
                  step(
                    corner.sublist(1),
                    {'type': 'turn', 'modifier': 'right'},
                    [
                      {
                        'valid': false,
                        'indications': ['left'],
                      },
                      {
                        'valid': true,
                        'indications': ['straight', 'right'],
                      },
                    ],
                  ),
                  step([corner.last, corner.last], {'type': 'arrive'}, []),
                ],
              },
            ],
          },
        ],
      }),
    ).single;
    final [far, near] = route.steps.first.visualInstructions;
    expect(far.sub, isNull);
    expect(near.primary.text, far.primary.text);
    expect(near.distanceBeforeManeuver, 400);
    final [left, right] = near.sub!.lanes;
    expect(left.isActive, isFalse);
    expect(right.isActive, isTrue);
    expect(right.directions, ['straight', 'right']);
    expect(right.activeDirection, 'right');
    expect(route.steps[1].visualInstructions, hasLength(1));
  });

  test('a lane shows the direction that fits best', () {
    String? directionOf(String modifier, List<String> directions) {
      Map<String, Object?> step(
        List<GeoPoint> line,
        Map<String, Object?> maneuver,
      ) => {
        'geometry': encodePolyline(line),
        'duration': 10,
        'maneuver': maneuver,
        'intersections': [
          {
            ...place(line.first),
            'lanes': [
              {'valid': true, 'indications': directions},
            ],
          },
        ],
      };
      return NavigationRoute.parseOsrm(
            jsonEncode({
              'code': 'Ok',
              'waypoints': [place(line.first), place(line.last)],
              'routes': [
                {
                  'legs': [
                    {
                      'steps': [
                        step(line.sublist(0, 6), {'type': 'depart'}),
                        step(line.sublist(5), {
                          'type': 'turn',
                          'modifier': modifier,
                        }),
                      ],
                    },
                  ],
                },
              ],
            }),
          )
          .single
          .steps
          .first
          .visualInstructions
          .last
          .sub!
          .lanes
          .single
          .activeDirection;
    }

    expect(directionOf('left', ['straight', 'slight left']), 'slight left');
    expect(
      directionOf('slight left', ['straight', 'slight right']),
      'straight',
    );
    expect(directionOf('slight left', ['straight', 'left']), 'left');
    expect(directionOf('uturn', ['left', 'sharp left']), 'sharp left');
    expect(directionOf('left', ['none']), isNull);
  });

  test('toll booths and borders are alerts', () {
    final route = northAndEast.copyWith(
      trafficControls: const [
        .new(type: .tollBooth, distance: 900),
        .new(type: .trafficLight, distance: 300),
        .new(type: .tollBooth, distance: 200),
        .new(type: .tollBooth, distance: 250),
      ],
      countries: const [
        RouteCountry(code: 'FR', distance: 0),
        RouteCountry(code: 'IT', distance: 500),
      ],
    );
    final alerts = RouteAlert.of(route);
    expect(
      [for (final alert in alerts) (alert.distance, alert.endDistance)],
      [(200, 250), (500, 500), (900, 900)],
    );
    expect(RouteAlert.tollBoothsOf(route, maxGap: 10), hasLength(3));
    expect(alerts.map(const NavigationLabels().alert), [
      'Toll booth',
      'Border (IT)',
      'Toll booth',
    ]);
    expect(
      NavigationLabels.forLocale(const Locale('de')).alert(alerts[1]),
      'Grenze (IT)',
    );
  });

  group('in a tunnel', () {
    final route = northAndEast.copyWith(
      sections: const [
        RouteSection(type: .tunnel, distance: 200, endDistance: 900),
        RouteSection(type: .tunnel, distance: 900, endDistance: 1500),
      ],
    );
    DateTime after(int seconds) => start.add(Duration(seconds: seconds));

    test('the position moves on up to the end', () {
      for (final estimation in const <PositionEstimation>[
        .lastSpeed(maxDuration: Duration(seconds: 20)),
        .routeSpeed(maxDuration: Duration(seconds: 20)),
      ]) {
        final session = NavigationSession(route, estimation: estimation)
          ..update(location(at(0, 100), speed: 10));
        double estimate(int seconds) =>
            session.estimate(after(seconds))!.distanceOnRoute;
        expect(estimate(20), closeTo(300, 1));
        expect(estimate(110), closeTo(1200, 1));
        expect(estimate(1000), closeTo(1500, 1));
      }
    });

    test('the position goes on after a tunnel within the limit', () {
      final session = NavigationSession(route)
        ..update(location(at(0, 800), speed: 10));
      double estimate(int seconds) =>
          session.estimate(after(seconds))!.distanceOnRoute;
      expect(estimate(80), closeTo(1600, 1));
      expect(estimate(1000), closeTo(1970, 30));
    });

    test('the position can stay', () {
      final session = NavigationSession(route, estimation: const .none())
        ..update(location(at(0, 300), speed: 10));
      expect(session.estimate(after(60))!.distanceOnRoute, closeTo(300, 1));
    });

    for (final expectsTunnels in [true, false]) {
      testWidgets('a bad signal is ${expectsTunnels ? 'normal' : 'bad'}', (
        tester,
      ) async {
        final locations = StreamController<DeviceLocation>(sync: true);
        final events = <GpsSignal>[];
        final controller = NavigationController(
          expectsTunnels: expectsTunnels,
          onEvent: (event) {
            if (event is GpsSignalChanged) events.add(event.signal);
          },
        )..start(NavigationSession(route), locations.stream);
        void send(double east, double north, {double accuracy = 5}) => locations
            .add(location(at(east, north), speed: 10, accuracy: accuracy));
        send(0, 100);
        expect(controller.tunnel, isNull);
        send(0, 300);
        expect(controller.tunnel, route.sections.first);
        expect(controller.gpsSignal, GpsSignal.good);
        await tester.pump(const Duration(seconds: 10));
        expect(
          controller.gpsSignal,
          expectsTunnels ? GpsSignal.tunnel : GpsSignal.lost,
        );
        // The device needs some time after the tunnel.
        send(600, 1000);
        expect(controller.tunnel, isNull);
        send(600, 1000, accuracy: 80);
        expect(
          controller.gpsSignal,
          expectsTunnels ? GpsSignal.tunnel : GpsSignal.weak,
        );
        send(800, 1000);
        send(800, 1000, accuracy: 80);
        expect(controller.gpsSignal, GpsSignal.weak);
        await tester.pump();
        expect(events, [
          GpsSignal.good,
          if (expectsTunnels) GpsSignal.tunnel else GpsSignal.lost,
          GpsSignal.good,
          if (expectsTunnels) GpsSignal.tunnel else GpsSignal.weak,
          GpsSignal.good,
          GpsSignal.weak,
        ]);
        controller.dispose();
        unawaited(locations.close());
      });
    }
  });

  testWidgets('a short tunnel also counts for some time after it', (
    tester,
  ) async {
    final locations = StreamController<DeviceLocation>(sync: true);
    final controller = NavigationController()
      ..start(
        NavigationSession(
          northAndEast.copyWith(
            sections: const [
              RouteSection(type: .tunnel, distance: 300, endDistance: 400),
            ],
          ),
        ),
        locations.stream,
      );
    for (final (north, expected) in const [
      (290.0, GpsSignal.weak),
      (350.0, GpsSignal.tunnel),
      (410.0, GpsSignal.tunnel),
      (590.0, GpsSignal.tunnel),
      (610.0, GpsSignal.weak),
    ]) {
      locations
        ..add(location(at(0, north)))
        ..add(location(at(0, north), accuracy: 80));
      expect(controller.gpsSignal, expected, reason: '$north');
    }
    controller.dispose();
    unawaited(locations.close());
  });

  testWidgets('toll booths of the route stay with other traffic lights', (
    tester,
  ) async {
    for (final (controls, expected) in const [
      (
        [TrafficControl(type: .trafficLight, distance: 100)],
        [TrafficControlType.trafficLight, TrafficControlType.tollBooth],
      ),
      (
        [TrafficControl(type: .tollBooth, distance: 320)],
        [TrafficControlType.tollBooth],
      ),
    ]) {
      final controller =
          NavigationController(requestTrafficControls: (_) async => controls)
            ..start(
              NavigationSession(
                northAndEast.copyWith(
                  trafficControls: const [
                    .new(type: .tollBooth, distance: 300),
                    .new(type: .stop, distance: 200),
                  ],
                ),
              ),
              const Stream.empty(),
            );
      await tester.pump();
      expect([
        for (final control in controller.trafficControls) control.type,
      ], expected);
      expect(
        controller.alerts.whereType<TollBoothAlert>().single.distance,
        controller.trafficControls.last.distance,
      );
      controller.dispose();
    }
  });

  testWidgets('the speed limit has the sign of the country', (tester) async {
    final locations = StreamController<DeviceLocation>.broadcast(sync: true);
    final controller = NavigationController();
    addTearDown(() {
      controller.dispose();
      unawaited(locations.close());
    });
    Future<void> expectSign(
      SpeedLimitDesign expected, {
      String? country,
      SpeedLimitDesign? design,
    }) async {
      controller.start(
        NavigationSession(
          northAndEast.copyWith(
            countries: [
              if (country != null) RouteCountry(code: country, distance: 0),
            ],
          ),
        ),
        locations.stream,
      );
      locations.add(location(at(0, 100), speed: 10));
      await tester.pumpWidget(
        Directionality(
          textDirection: .ltr,
          child: MediaQuery.fromView(
            view: tester.view,
            child: NavigationOverlay(
              controller: controller,
              style: NavigationStyle(speedLimitDesign: design),
            ),
          ),
        ),
      );
      expect(
        find.text('SPEED\nLIMIT'),
        expected == .unitedStates ? findsOne : findsNothing,
      );
      expect(
        find.text('MAXIMUM'),
        expected == .canada ? findsOne : findsNothing,
      );
    }

    await expectSign(.vienna);
    await expectSign(.vienna, country: 'CH');
    await expectSign(.unitedStates, country: 'US');
    await expectSign(.canada, country: 'CA');
    await expectSign(.vienna, country: 'US', design: .vienna);
    await expectSign(.unitedStates, country: 'CH', design: .unitedStates);
    controller.stop();
  });

  testWidgets('the list tells about tolls and ferries', (tester) async {
    final route = northAndEast.copyWith(
      sections: const [
        RouteSection(type: .ferry, distance: 0, endDistance: 100),
        RouteSection(type: .toll, distance: 200, endDistance: 300),
        RouteSection(type: .toll, distance: 400, endDistance: 500),
        RouteSection(type: .tunnel, distance: 400, endDistance: 500),
        RouteSection(type: .restricted, distance: 900, endDistance: 950),
      ],
    );
    Future<void> show(List<RouteSectionType> notes) => tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: RouteList(
            routes: [route],
            selected: route,
            onSelected: (_) {},
            notes: notes,
          ),
        ),
      ),
    );
    await show(RouteList.defaultNotes);
    expect(find.text('Restricted road · Tolls · Ferry'), findsOne);
    expect(find.bySemanticsLabel(RegExp('Tolls · Ferry')), findsOne);
    await show(const [.tunnel]);
    expect(find.text('Tunnel'), findsOne);
    await show(const []);
    expect(find.textContaining('Tolls'), findsNothing);
  });
}
