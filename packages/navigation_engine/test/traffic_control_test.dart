import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navigation_engine/navigation_engine.dart';
import 'package:navigation_engine/src/osrm.dart';

import 'routes.dart';

void main() {
  List<(TrafficControlType, int)> valuesOf(List<TrafficControl> controls) => [
    for (final TrafficControl(:type, :distance) in controls)
      (type, distance.round()),
  ];

  test('encodes a polyline', () {
    const points = [
      GeoPoint(lat: 47.123456, lon: -179.999999),
      GeoPoint(lat: -33.5, lon: 151.2),
      GeoPoint(lat: -33.5, lon: 151.200001),
    ];
    expect(decodePolyline(encodePolyline(points), 6), points);
  });

  test('a route finds the distance of a place', () {
    expect(northAndEast.distanceOf(at(10, 400)), closeTo(400, 0.1));
    expect(northAndEast.distanceOf(at(30, 400)), isNull);
    expect(
      northAndEast.distanceOf(at(30, 400), maxDistance: 50),
      closeTo(400, 0.1),
    );
  });

  test('a response with intersections has traffic controls', () {
    final line = [at(0, 0), at(0, 300), at(0, 600), at(200, 600)];
    Map<String, Object?> intersection(
      GeoPoint position, [
      Map<String, Object?> values = const {},
    ]) => {
      'location': [position.lon, position.lat],
      ...values,
    };
    Map<String, Object?> step(
      List<GeoPoint> line,
      String type,
      List<Object?> intersections,
    ) => {
      'geometry': encodePolyline(line),
      'duration': 10,
      'distance': 100,
      'maneuver': {
        'type': type,
        'location': [line.first.lon, line.first.lat],
      },
      'intersections': intersections,
    };
    final route = NavigationRoute.parseOsrm(
      jsonEncode({
        'code': 'Ok',
        'routes': [
          {
            'legs': [
              {
                'steps': [
                  step(line.sublist(0, 3), 'depart', [
                    intersection(line[0]),
                    intersection(line[1], const {
                      'traffic_signal': true,
                      'stop_sign': false,
                    }),
                  ]),
                  step(line.sublist(2), 'turn', [
                    intersection(line[2], const {'yield_sign': true}),
                    intersection(line[3], const {'railway_crossing': true}),
                  ]),
                  step([line[3], line[3]], 'arrive', const []),
                ],
              },
            ],
          },
        ],
        'waypoints': [
          for (final point in [line.first, line.last])
            {
              'location': [point.lon, point.lat],
            },
        ],
      }),
    ).single;
    expect(valuesOf(route.trafficControls), [
      (TrafficControlType.trafficLight, 300),
      (TrafficControlType.giveWay, 600),
      (TrafficControlType.railwayCrossing, 800),
    ]);
  });

  group('ValhallaTrafficControlService', () {
    late http.Request request;
    Future<List<TrafficControl>> send(Object? answer) =>
        ValhallaTrafficControlService(
          url: Uri.parse('https://example.com/trace_attributes'),
          costing: 'auto',
          headers: const {'X-Key': '1'},
          client: MockClient((sent) async {
            request = sent;
            return http.Response(jsonEncode(answer), 200);
          }),
        ).requestTrafficControls(northAndEast);

    test('finds the traffic lights on the route', () async {
      // The line of Valhalla is a bit beside the route, and has more points.
      final shape = encodePolyline([
        at(4, 0),
        at(4, 300),
        at(4, 700),
        at(4, 720),
        at(4, 1000),
        at(1000, 1004),
      ]);
      final controls = await send({
        'shape': shape,
        'edges': [
          {
            'end_shape_index': 1,
            'traffic_signal': false,
            'end_node': {'traffic_signal': true},
          },
          {'end_shape_index': 2, 'traffic_signal': true},
          // The other side of the same junction.
          {'end_shape_index': 3, 'traffic_signal': true},
          {'end_shape_index': 4, 'traffic_signal': false},
          {'end_shape_index': 5},
        ],
      });
      expect(valuesOf(controls), [
        (TrafficControlType.trafficLight, 300),
        (TrafficControlType.trafficLight, 700),
      ]);
      expect(request.headers['X-Key'], '1');
      expect(request.headers['content-type'], startsWith('text/plain'));
      expect(
        jsonDecode(request.body),
        allOf(
          containsPair('costing', 'auto'),
          containsPair(
            'encoded_polyline',
            encodePolyline(northAndEast.geometry),
          ),
        ),
      );
    });

    test('splits a long route into several requests', () async {
      final sizes = <int>[];
      final controls =
          await ValhallaTrafficControlService(
            url: Uri.parse('https://example.com/trace_attributes'),
            costing: 'auto',
            maxRequestDistance: 700,
            client: MockClient((request) async {
              final {'encoded_polyline': shape as String} =
                  jsonDecode(request.body) as Map<String, Object?>;
              sizes.add(decodePolyline(shape, 6).length);
              return http.Response(
                jsonEncode({
                  'shape': shape,
                  'edges': [
                    {'end_shape_index': 1, 'traffic_signal': true},
                  ],
                }),
                200,
              );
            }),
          ).requestTrafficControls(
            NavigationRoute(
              geometry: [for (var i = 0; i <= 6; i++) at(0, 300.0 * i)],
              steps: const [
                RouteStep(startIndex: 0, endIndex: 6, duration: 60),
              ],
            ),
          );
      expect(sizes, [3, 3, 3]);
      expect(valuesOf(controls), [
        (TrafficControlType.trafficLight, 300),
        (TrafficControlType.trafficLight, 900),
        (TrafficControlType.trafficLight, 1500),
      ]);
    });

    test('throws if the response is not valid', () async {
      for (final answer in [
        null,
        {'shape': ''},
        {
          'shape': encodePolyline([at(0, 0)]),
          'edges': [
            {'end_shape_index': 7},
          ],
        },
      ]) {
        await expectLater(send(answer), throwsA(isA<RoutingException>()));
      }
    });
  });

  test('another service can be used', () async {
    final controls = await _SignService().requestTrafficControls(northAndEast);
    expect(valuesOf(controls), [
      (TrafficControlType.stop, 200),
      (TrafficControlType.giveWay, 210),
    ]);
  });

  testWidgets('the controller sorts those of the route', (tester) async {
    final controller = NavigationController()
      ..start(
        NavigationSession(
          northAndEast.copyWith(
            trafficControls: const [
              .new(type: .stop, distance: 300),
              .new(type: .giveWay, distance: 100),
            ],
          ),
        ),
        const Stream.empty(),
      );
    expect(valuesOf(controller.trafficControls), [
      (TrafficControlType.giveWay, 100),
      (TrafficControlType.stop, 300),
    ]);
    controller.dispose();
  });

  testWidgets('the controller keeps those of the route without a connection', (
    tester,
  ) async {
    final errors = <Object>[];
    final controller =
        NavigationController(
          requestTrafficControls: (_) => Future.error('no connection'),
          onError: (error, _) => errors.add(error),
        )..start(
          NavigationSession(
            northAndEast.copyWith(
              trafficControls: const [.new(type: .stop, distance: 300)],
            ),
          ),
          const Stream.empty(),
        );
    await tester.pump();
    expect(errors, ['no connection']);
    expect(controller.trafficControls, hasLength(1));
    controller.dispose();
  });

  testWidgets('the controller has those ahead of the user', (tester) async {
    const lights = [
      TrafficControl(type: .trafficLight, distance: 100),
      TrafficControl(type: .trafficLight, distance: 500),
    ];
    final answers = <Completer<List<TrafficControl>>>[];
    final locations = StreamController<DeviceLocation>(sync: true);
    addTearDown(locations.close);
    final errors = <Object>[];
    final controller = NavigationController(
      requestTrafficControls: (_) {
        answers.add(Completer());
        return answers.last.future;
      },
      onError: (error, _) => errors.add(error),
    )..start(NavigationSession(northAndEast), locations.stream);
    expect(controller.trafficControls, isEmpty);
    answers[0].complete(lights.reversed.toList());
    await tester.pump();
    expect(controller.trafficControls, lights);
    locations.add(location(at(0, 200)));
    expect(controller.trafficControls, [lights.last]);

    // Each new route has others, and the last answer counts.
    controller
      ..replaceRoute(northAndEast)
      ..replaceRoute(northAndEast);
    expect(controller.trafficControls, isEmpty);
    answers[1].complete(lights);
    await tester.pump();
    expect(controller.trafficControls, isEmpty);
    answers[2].completeError('offline');
    await tester.pump();
    expect(errors, ['offline']);
    controller
      ..replaceRoute(northAndEast)
      ..dispose();
    answers[3].complete(lights);
    await tester.pump();
  });
}

/// Two stop signs of one junction, a sign to give way, and one that is not on
/// the route.
class _SignService extends TrafficControlService {
  _SignService()
    : super(client: MockClient((_) async => http.Response('', 200)));

  @override
  http.Request createRequest(List<GeoPoint> line) =>
      http.Request('GET', Uri.parse('https://example.com'));

  @override
  List<TrafficControl> readTrafficControls(
    String body,
    NavigationRoute route, {
    required double startDistance,
  }) => [
    for (final (type, place) in [
      (TrafficControlType.stop, at(3, 220)),
      (TrafficControlType.stop, at(-3, 200)),
      (TrafficControlType.giveWay, at(0, 210)),
      (TrafficControlType.stop, at(200, 300)),
    ])
      if (route.distanceOf(place) case final distance?)
        .new(type: type, distance: distance),
  ];
}
