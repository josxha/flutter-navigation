import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navigation_engine/navigation_engine.dart';
import 'package:navigation_engine/src/osrm.dart';

import 'routes.dart';

void main() {
  late List<http.Request> requests;
  setUp(() => requests = []);
  MockClient answer(Object? json, {int status = 200}) =>
      MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(utf8.encode(jsonEncode(json)), status);
      });
  Uri url(String path) => Uri.parse('https://example.com/$path');
  Map<String, Object?> sentJson() =>
      jsonDecode(requests.single.body) as Map<String, Object?>;

  Matcher isAt(GeoPoint point) => isA<GeoPoint>().having(
    point.distanceTo,
    'distance',
    lessThan(0.1),
  );
  List<double> lonLat(GeoPoint point) => [point.lon, point.lat];
  Map<String, Object?> step(
    List<GeoPoint> line, {
    String type = 'turn',
    String modifier = 'right',
    String name = 'A street',
  }) => {
    'geometry': encodePolyline(line),
    'distance': 10,
    'duration': type == 'arrive' ? 0 : 30,
    'name': name,
    'maneuver': {'type': type, 'modifier': modifier},
    'intersections': [
      {'location': lonLat(line.first)},
    ],
  };
  Map<String, Object?> leg(List<Map<String, Object?>> steps) => {
    'steps': steps,
    'annotation': {
      'duration': [for (var i = 1; i < steps.length; i++) 30],
    },
  };
  Map<String, Object?> place(GeoPoint point, {int? index, int? matching}) => {
    'location': lonLat(point),
    'name': '',
    'waypoint_index': ?index,
    'matchings_index': ?matching,
  };

  group('a track', () {
    List<DeviceLocation> track(Iterable<double> north) => [
      for (final north in north) location(at(0, north), accuracy: 12),
    ];

    test('gives one route without a stop at each location', () async {
      final (a, b, c, d) = (at(0, 0), at(0, 50), at(0, 100), at(100, 100));
      final routes = await OsrmTrackMatchingService(
        url: url('match/v1/driving'),
        client: answer({
          'code': 'Ok',
          'tracepoints': [
            place(a, matching: 0),
            null,
            place(b, matching: 0),
            place(d, matching: 0),
          ],
          'matchings': [
            {
              'legs': [
                leg([
                  step([a, b], type: 'depart'),
                  step([b, b], type: 'arrive'),
                ]),
                leg([
                  step([b, c], type: 'depart'),
                  step([c, d], name: 'B street'),
                  step([d, d], type: 'arrive', name: 'B street'),
                ]),
              ],
            },
          ],
        }),
      ).matchTrack(track([0, 30, 60, 100]));
      final route = routes.single;
      // The arrival has the last point twice, as in every route of OSRM.
      expect(route.geometry, [a, b, c, d, d].map(isAt));
      expect(
        [
          for (final RouteStep(:maneuverType, :roadName, :duration)
              in route.steps)
            (maneuverType, roadName, duration),
        ],
        [
          (ManeuverType.depart, 'A street', 60),
          (ManeuverType.turn, 'B street', 30),
          (ManeuverType.arrive, 'B street', 0),
        ],
      );
      expect([for (final stop in route.waypoints) stop.index], [0, 4]);
      expect(route.annotations, hasLength(4));

      final Uri(:pathSegments, :queryParameters) = requests.single.url;
      expect(pathSegments.take(3), ['match', 'v1', 'driving']);
      expect(pathSegments.last.split(';'), hasLength(4));
      expect(queryParameters['radiuses'], '12;12;12;12');
    });

    test('gives a route for each part', () async {
      final (a, b, c, d) = (at(0, 0), at(0, 50), at(0, 900), at(0, 950));
      Map<String, Object?> matching(GeoPoint from, GeoPoint to) => {
        'legs': [
          leg([
            step([from, to], type: 'depart'),
            step([to, to], type: 'arrive'),
          ]),
        ],
      };
      final routes = await ValhallaTrackMatchingService(
        url: url('trace_route'),
        client: answer({
          'code': 'Ok',
          'tracepoints': [
            place(a, matching: 0),
            place(b, matching: 0),
            place(c, matching: 1),
            place(d, matching: 1),
            place(d, matching: 2),
            place(d, matching: 2),
          ],
          // There is no way to go in the last one.
          'matchings': [matching(a, b), matching(c, d), matching(d, d)],
        }),
      ).matchTrack(track([0, 50, 900, 950]));
      expect(routes, hasLength(2));
      expect(routes.last.waypoints, hasLength(2));
      final shape = sentJson()['shape']! as List;
      expect(
        [for (final place in shape) (place as Map)['type']],
        [null, 'via', 'via', null],
      );
    });

    /// How far to the north the locations of each request are.
    Future<List<List<double>>> sent(
      List<DeviceLocation> track, {
      int maxLocations = 100,
      double maxRequestDistance = double.infinity,
      double spacing = 30,
    }) async {
      requests.clear();
      await OsrmTrackMatchingService(
        url: url('match/v1/driving'),
        maxLocations: maxLocations,
        maxRequestDistance: maxRequestDistance,
        spacing: spacing,
        client: answer({'code': 'NoMatch', 'message': 'None'}, status: 400),
      ).matchTrack(track);
      return [
        for (final request in requests)
          // Without the first try of each.
          if (!request.url.queryParameters.containsKey('waypoints'))
            [
              for (final pair in request.url.pathSegments.last.split(';'))
                ((double.parse(pair.split(',').last) - at(0, 0).lat) *
                        1000 /
                        (at(0, 1000).lat - at(0, 0).lat))
                    .roundToDouble(),
            ],
      ];
    }

    test('is thinned out', () async {
      expect(await sent(track([for (var i = 0.0; i <= 100; i++) i])), [
        [0, 30, 60, 100],
      ]);
      // The user stands for a while, and the GPS has noise.
      final random = Random(1);
      double noise() => random.nextDouble() * 8 - 4;
      final standing = await sent([
        location(at(0, 0)),
        for (var i = 0; i < 600; i++) location(at(noise(), 50 + noise())),
        location(at(0, 100)),
      ]);
      expect(standing.single, hasLength(3));
      expect(await sent(track([0, 4])), [
        [0, 4],
      ]);
      expect(await sent(track([0])), isEmpty);
      // All of them.
      expect(await sent(track([0, 10, 10, 20]), spacing: 0), [
        [0, 10, 10, 20],
      ]);
      expect(await sent(track([0, 0])), isEmpty);
      expect(await sent([]), isEmpty);
    });

    test('is sent in parts', () async {
      final long = track([for (var i = 0.0; i <= 240; i += 40) i]);
      expect(await sent(long, maxLocations: 3), [
        [0, 40, 80],
        [80, 120, 160],
        [160, 200, 240],
      ]);
      expect(await sent(long, maxRequestDistance: 130), [
        [0, 40, 80, 120],
        [120, 160, 200, 240],
      ]);
      // The user took a ferry, for example.
      expect(await sent(track([0, 50, 900, 950]), maxRequestDistance: 130), [
        [0, 50],
        [900, 950],
      ]);
    });

    test('is one route if its parts fit', () async {
      var lat = 0.0;
      // The roads for the same location can differ.
      var gap = 0.0;
      Future<List<NavigationRoute>> match() => ValhallaTrackMatchingService(
        url: url('trace_route'),
        maxLocations: 2,
        client: MockClient((_) async {
          final (from, to) = (at(0, lat), at(0, lat + 50 - gap));
          lat += 50;
          return http.Response(
            jsonEncode({
              'code': 'Ok',
              'tracepoints': [place(from, matching: 0), place(to, matching: 0)],
              'matchings': [
                {
                  'legs': [
                    {
                      ...leg([
                        {
                          ...step([from, to], type: 'depart'),
                          'bannerInstructions': <Object?>[
                            {
                              'distanceAlongGeometry': 10,
                              'primary': {'text': 'Arrive $lat'},
                            },
                          ],
                          'voiceInstructions': <Object?>[
                            for (final distance in [10, 5])
                              {
                                'distanceAlongGeometry': distance,
                                'announcement': '$distance, $lat',
                              },
                          ],
                        },
                        step([to, to], type: 'arrive'),
                      ]),
                      'annotation': {
                        'speed': [lat],
                      },
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }),
      ).matchTrack(track([0, 50, 100]));

      final route = (await match()).single;
      expect(route.steps, hasLength(2));
      expect(
        route.steps.first.visualInstructions.single.primary.text,
        'Arrive 100.0',
      );
      // Without the one for the start of the second part.
      expect(
        [for (final text in route.steps.first.spokenInstructions) text.text],
        ['5, 100.0'],
      );
      expect(
        [for (final part in route.annotations) part.speed],
        [
          50,
          100,
          null,
        ],
      );

      (lat, gap) = (0, 10);
      final bridged = (await match()).single;
      expect(
        [for (final part in bridged.annotations) part.speed],
        [
          50,
          null,
          100,
          null,
        ],
      );
      (lat, gap) = (0, 40);
      expect(await match(), hasLength(2));
    });

    test('has the turns at a location', () async {
      Future<(ManeuverType?, ManeuverModifier?)?> turn(
        GeoPoint to, {
        String name = 'B street',
      }) async {
        final (a, b) = (at(0, 0), at(0, 50));
        final routes = await OsrmTrackMatchingService(
          url: url('match/v1/driving'),
          client: answer({
            'code': 'Ok',
            'tracepoints': [
              for (final point in [a, b, to]) place(point, matching: 0),
            ],
            'matchings': [
              {
                'legs': [
                  leg([
                    step([a, b], type: 'depart'),
                    step([b, b], type: 'arrive'),
                  ]),
                  leg([
                    step([b, to], type: 'depart', name: name),
                    step([to, to], type: 'arrive', name: name),
                  ]),
                ],
              },
            ],
          }),
        ).matchTrack(track([0, 50, 100]));
        final steps = routes.single.steps;
        if (steps.length == 2) return null;
        final RouteStep(:maneuverType, :maneuverModifier) = steps[1];
        return (maneuverType, maneuverModifier);
      }

      expect(await turn(at(50, 50)), (
        ManeuverType.turn,
        ManeuverModifier.right,
      ));
      expect(await turn(at(-50, 50), name: 'A street'), (
        ManeuverType.turn,
        ManeuverModifier.left,
      ));
      expect(await turn(at(-20, 80)), (
        ManeuverType.turn,
        ManeuverModifier.slightLeft,
      ));
      expect(await turn(at(50, 0)), (
        ManeuverType.turn,
        ManeuverModifier.sharpRight,
      ));
      expect(await turn(at(0, 0), name: 'A street'), (
        ManeuverType.turn,
        ManeuverModifier.uTurn,
      ));
      expect(await turn(at(0, 100)), (
        ManeuverType.newName,
        ManeuverModifier.straight,
      ));
      expect(await turn(at(-20, 80), name: 'A street'), isNull);
    });

    test('is one leg if OSRM finds no gap', () async {
      final json = {
        'code': 'Ok',
        'tracepoints': [
          place(at(0, 0), matching: 0),
          place(at(0, 100), matching: 0),
        ],
        'matchings': [
          {
            'legs': [
              leg([
                step([at(0, 0), at(0, 100)], type: 'depart'),
                step([at(0, 100), at(0, 100)], type: 'arrive'),
              ]),
            ],
          },
        ],
      };
      Future<List<String?>> sent({required bool hasGap}) async {
        requests.clear();
        final routes = await OsrmTrackMatchingService(
          url: url('match/v1/driving'),
          client: MockClient((request) async {
            requests.add(request);
            final isFirst = request.url.queryParameters['waypoints'] != null;
            return hasGap && isFirst
                ? http.Response('{"code": "NoMatch"}', 400)
                : http.Response(jsonEncode(json), 200);
          }),
        ).matchTrack(track([0, 50, 100]));
        expect(routes, hasLength(1));
        return [
          for (final request in requests)
            request.url.queryParameters['waypoints'],
        ];
      }

      expect(await sent(hasGap: false), ['0;2']);
      expect(await sent(hasGap: true), ['0;2', null]);
    });

    test('limits the radius', () async {
      await OsrmTrackMatchingService(
        url: url('match/v1/driving'),
        client: answer({'code': 'NoMatch'}, status: 400),
      ).matchTrack([
        for (final (i, accuracy) in [2.0, 12.4, 200.0, double.nan].indexed)
          location(at(0, i * 50), accuracy: accuracy),
      ]);
      expect(requests.last.url.queryParameters['radiuses'], '5;12;40;40');
    });

    test('throws other errors', () async {
      for (final client in [
        answer({'code': 'TooBig', 'message': 'Too many'}, status: 400),
        answer({'code': 'Ok'}),
        answer({
          'code': 'Ok',
          'tracepoints': <Object?>[],
          'matchings': [<String, Object?>{}, 1],
        }),
        answer({
          'code': 'Ok',
          'tracepoints': [
            place(at(0, 0), matching: 0),
            place(at(0, 50), matching: 0),
          ],
          'matchings': [
            {
              'legs': [
                {
                  'steps': [<String, Object?>{}],
                },
              ],
            },
          ],
        }),
      ]) {
        await expectLater(
          OsrmTrackMatchingService(
            url: url('match/v1/driving'),
            client: client,
          ).matchTrack(track([0, 50])),
          throwsA(isA<RoutingException>()),
        );
      }
    });
  });

  group('the roads of a route', () {
    final route = NavigationRoute(
      geometry: [for (var i = 0; i <= 5; i++) at(0, i * 100)],
      steps: const [RouteStep(startIndex: 0, endIndex: 5, duration: 20)],
    );
    Future<Set<String>> request(Object? json) => ValhallaRoadNumberService(
      url: url('trace_attributes'),
      costing: 'auto',
      maxRequestDistance: 250,
      client: answer(json),
    ).requestRoadNumbers(route);

    test('come from Valhalla, in parts', () async {
      expect(
        await request({
          'edges': [
            {
              'names': ['A 42', 'Emscherschnellweg'],
            },
            <String, Object?>{},
            {
              'names': ['A 3'],
            },
          ],
        }),
        {'A 42', 'Emscherschnellweg', 'A 3'},
      );
      expect(
        [
          for (final request in requests)
            (jsonDecode(request.body) as Map)['encoded_polyline'],
        ],
        [
          for (final (start, end) in [(0, 3), (2, 5), (4, 6)])
            encodePolyline(route.geometry.sublist(start, end)),
        ],
      );
    });

    test('throw without roads', () {
      expect(request({}), throwsA(isA<RoutingException>()));
    });
  });

  group('stops', () {
    final (a, b, c) = (at(0, 0), at(0, 200), at(0, 100));
    final end = at(0, 300);
    final points = [
      for (final position in [a, b, c, end]) RoutePoint(position: position),
    ];
    Map<String, Object?> trip(String key) => {
      'code': 'Ok',
      // In the order of the request.
      'waypoints': [
        place(a, index: 0),
        place(b, index: 2),
        place(c, index: 1),
        place(end, index: 3),
      ],
      key: [
        {
          'legs': [
            for (final (from, to) in [(a, c), (c, b), (b, end)])
              leg([
                step([from, to], type: 'depart'),
                step([to, to], type: 'arrive'),
              ]),
          ],
        },
      ],
    };

    test('get the order of OSRM', () async {
      final OrderedRoute(:route, :order) = await OsrmStopOrderService(
        url: url('trip/v1/driving'),
        parameters: const {'exclude': 'toll'},
        client: answer(trip('trips')),
      ).requestBestOrder(points);
      expect(order, [0, 2, 1, 3]);
      expect([for (final stop in route.waypoints) stop.index], [0, 2, 4, 6]);
      expect(
        route.waypoints[1].position.distanceTo(c),
        lessThan(0.1),
      );
      expect(
        requests.single.url.queryParameters,
        allOf(
          containsPair('source', 'first'),
          containsPair('destination', 'last'),
          containsPair('roundtrip', 'false'),
          containsPair('exclude', 'toll'),
        ),
      );
    });

    test('get the order of Valhalla', () async {
      final OrderedRoute(:order) = await ValhallaStopOrderService(
        url: url('optimized_route'),
        language: 'de-DE',
        headers: const {'X-Key': '1'},
        client: answer(trip('routes')),
      ).requestBestOrder(points);
      expect(order, [0, 2, 1, 3]);
      expect(sentJson()['locations'], hasLength(4));
      expect(sentJson()['language'], 'de-DE');
      expect(requests.single.headers['X-Key'], '1');
    });

    test('can be points that the route only passes through', () async {
      final OrderedRoute(:route) =
          await ValhallaStopOrderService(
            url: url('optimized_route'),
            client: answer(trip('routes')),
          ).requestBestOrder([
            points[0],
            points[1],
            RoutePoint(position: c, isStop: false),
            points[3],
          ]);
      expect(
        [for (final stop in route.waypoints) stop.isStop],
        [true, false, true, true],
      );
      expect(
        [for (final step in route.steps) step.maneuverType],
        [
          ManeuverType.depart,
          ManeuverType.arrive,
          ManeuverType.depart,
          ManeuverType.arrive,
        ],
      );
      expect(route.waypoints[1].index, 1);
    });

    test('throw if the answer does not fit', () async {
      final incomplete = trip('trips')..['waypoints'] = [place(a, index: 0)];
      for (final json in [
        incomplete,
        trip('trips')..['trips'] = const <Object?>[],
        {'code': 'NoTrips', 'message': 'No trip'},
      ]) {
        await expectLater(
          OsrmStopOrderService(
            url: url('trip/v1/driving'),
            client: answer(json),
          ).requestBestOrder(points),
          throwsA(isA<RoutingException>()),
        );
      }
      await expectLater(
        OsrmStopOrderService(
          url: url('trip'),
        ).requestBestOrder([points.first]),
        throwsArgumentError,
      );
    });
  });

  group('the nearest road', () {
    final position = at(0, 0);
    final road = at(30, 0);

    test('comes from OSRM', () async {
      final nearest = await OsrmNearestRoadService(
        url: url('nearest/v1/driving'),
        client: answer({
          'code': 'Ok',
          'waypoints': [
            {...place(road), 'name': 'A street'},
          ],
        }),
      ).findNearestRoad(position);
      expect(nearest!.name, 'A street');
      expect(nearest.distance, closeTo(30, 0.1));
      expect(
        requests.single.url.toString(),
        'https://example.com/nearest/v1/driving/${position.lon},${position.lat}',
      );
      expect(
        await OsrmNearestRoadService(
          url: url('nearest/v1/driving'),
          client: answer({'code': 'NoSegment', 'message': 'None'}, status: 400),
        ).findNearestRoad(position),
        isNull,
      );
    });

    test('comes from Valhalla', () async {
      Future<NearestRoad?> find(Object? json) => ValhallaNearestRoadService(
        url: url('locate'),
        client: answer(json),
      ).findNearestRoad(position);
      Map<String, Object?> edge(GeoPoint place, List<String> names) => {
        'correlated_lat': place.lat,
        'correlated_lon': place.lon,
        'edge_info': {'names': names},
      };
      final nearest = await find([
        {
          'edges': [
            edge(at(50, 0), ['B street']),
            edge(road, ['A street', 'B 1']),
            edge(at(40, 0), []),
          ],
        },
      ]);
      expect(nearest!.name, 'A street');
      expect(nearest.position, road);
      expect(
        await find([
          {'edges': <Object?>[]},
        ]),
        isNull,
      );
      for (final json in [
        <String, Object?>{},
        [
          {
            'edges': [1],
          },
        ],
      ]) {
        await expectLater(find(json), throwsA(isA<RoutingException>()));
      }
    });
  });
}
