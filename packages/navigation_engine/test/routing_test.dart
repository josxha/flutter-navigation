import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navigation_engine/navigation_engine.dart';

void main() {
  const start = RoutePoint(position: GeoPoint(lat: 47, lon: 13));
  const via = RoutePoint(
    position: GeoPoint(lat: 47.05, lon: 13),
    isStop: false,
  );
  const destination = RoutePoint(position: GeoPoint(lat: 47.1, lon: 13));
  final url = Uri.parse('https://example.com/route?key=1');

  late List<http.Request> requests;
  late http.Response Function() answer;
  final client = MockClient((request) async {
    requests.add(request);
    return answer();
  });
  setUp(() {
    requests = [];
    answer = () => http.Response(_response, 200);
  });

  Object? body() => jsonDecode(requests.last.body);

  test('ValhallaService asks for everything that the engine needs', () async {
    final routing = ValhallaService(
      url: url,
      costing: 'bicycle',
      language: 'de-DE',
      units: .imperial,
      headers: const {'X-Key': '2'},
      options: const {
        'costing_options': {'bicycle': <String, Object?>{}},
        'voice_instructions': false,
      },
      client: client,
    );
    final routes = await routing.requestRoutes(
      const [start, via, destination],
      course: 359.7,
      alternatives: 2,
    );
    expect(routes, hasLength(1));
    expect(requests.single.url, url);
    expect(requests.single.headers['X-Key'], '2');
    // Browsers ask for permission before they send JSON.
    expect(requests.single.headers['content-type'], startsWith('text/plain'));
    expect(body(), {
      'locations': [
        {'lat': 47, 'lon': 13, 'heading': 0},
        {'lat': 47.05, 'lon': 13, 'type': 'via'},
        {'lat': 47.1, 'lon': 13},
      ],
      'costing': 'bicycle',
      'language': 'de-DE',
      'units': 'miles',
      'format': 'osrm',
      'shape_format': 'polyline6',
      'banner_instructions': true,
      'voice_instructions': false,
      'filters': {
        'action': 'include',
        'attributes': ['shape_attributes.speed_limit', 'shape_attributes.time'],
      },
      'costing_options': {'bicycle': <String, Object?>{}},
    });
    await routing.requestRoutes(const [start, destination], alternatives: 2);
    expect(body(), containsPair('alternates', 2));
  });

  test('OsrmService writes the request into the address', () async {
    final routing = OsrmService(
      url: Uri.parse('https://example.com/route/v1/driving/?key=1'),
      parameters: const {'exclude': 'toll'},
      client: client,
    );
    await routing.requestRoutes(const [start, via, destination], course: 90);
    final uri = requests.single.url;
    expect(
      uri.path,
      '/route/v1/driving/13.0,47.0;13.0,47.05;13.0,47.1',
    );
    expect(uri.queryParameters, {
      'key': '1',
      'steps': 'true',
      'overview': 'false',
      'geometries': 'polyline6',
      'annotations': 'duration',
      'bearings': '90,60;;',
      'waypoints': '0;2',
      'exclude': 'toll',
    });
  });

  test('GraphHopperService asks the navigation API', () async {
    final routing = GraphHopperService(
      url: url,
      profile: 'bike',
      client: client,
    );
    await routing.requestRoutes(
      const [start, destination],
      course: 90,
      alternatives: 1,
    );
    expect(body(), {
      'points': [
        [13, 47],
        [13, 47.1],
      ],
      'profile': 'bike',
      'locale': 'en',
      'voice_units': 'metric',
      'type': 'mapbox',
      'headings': [90],
      'ch.disable': true,
      'algorithm': 'alternative_route',
      'alternative_route.max_paths': 2,
    });
  });

  test('GraphHopperService works with the limits of the free plan', () async {
    final routing = GraphHopperService(
      url: url,
      sendsCourse: false,
      client: client,
    );
    await routing.requestRoutes(const [start, destination], course: 90);
    expect(body(), isNot(contains('headings')));
    expect(body(), isNot(contains('ch.disable')));
  });

  test('GraphHopperService tells why there is no route', () async {
    final routing = GraphHopperService(url: url, client: client);
    for (final (message, isNoRoute) in [
      ('Connection between locations not found', true),
      ('Cannot find point 1: 47.1,13.0', true),
      ('The vehicle is unknown', false),
    ]) {
      answer = () => http.Response(
        jsonEncode({'code': 'InvalidInput', 'message': message}),
        422,
      );
      await expectLater(
        routing.requestRoutes(const [start, destination]),
        throwsA(
          isA<RoutingException>()
              .having((e) => e.isNoRoute, message, isNoRoute)
              .having((e) => e.message, 'message', message),
        ),
      );
    }
  });

  test('leaves out an unknown course', () async {
    final routing = OsrmService(url: url, client: client);
    for (final course in [-1.0, double.nan, null]) {
      await routing.requestRoutes(const [start, destination], course: course);
      expect(requests.last.url.queryParameters, isNot(contains('bearings')));
    }
  });

  group('reroute', () {
    final routing = ValhallaService(url: url, client: client);
    Future<NavigationRoute?> reroute({double? speed}) => routing.reroute(
      DeviceLocation(
        position: start.position,
        accuracy: 5,
        time: DateTime(2027),
        course: 90,
        speed: speed,
      ),
      const [Waypoint(position: GeoPoint(lat: 47.1, lon: 13), index: 1)],
    );
    Object? heading() => switch (body()) {
      {'locations': [final Map<String, Object?> first, _]} => first['heading'],
      _ => fail('No locations'),
    };

    test('sends the direction of a user who moves', () async {
      expect(await reroute(speed: 10), isNotNull);
      expect(heading(), 90);
      await reroute(speed: 0);
      expect(heading(), isNull);
    });

    test('does not fill the cache', () async {
      final cache = RouteCache(maxRequests: 1);
      const points = [start, destination];
      final routing = ValhallaService(url: url, client: client, cache: cache);
      await routing.requestRoutes(points);
      await routing.reroute(
        DeviceLocation(
          position: start.position,
          accuracy: 5,
          time: DateTime(2027),
        ),
        const [Waypoint(position: GeoPoint(lat: 47.1, lon: 13), index: 1)],
      );
      expect(requests, hasLength(2));
      expect(routing.isCached(points), isTrue);
    });

    test('returns null if there is no route', () async {
      answer = () => http.Response('{"code":"NoRoute","message":"No"}', 400);
      expect(await reroute(), isNull);
      answer = () => http.Response('{"message":"Wrong key"}', 401);
      await expectLater(reroute(), throwsA(isA<RoutingException>()));
    });
  });

  test('reports errors of every kind of server', () async {
    final routing = ValhallaService(
      url: url,
      client: client,
      timeout: const Duration(milliseconds: 10),
    );
    Future<Object> errorOf(http.Response response) async {
      answer = () => response;
      try {
        await routing.requestRoutes(const [start, destination]);
      } on Object catch (error) {
        return error;
      }
      fail('No error');
    }

    expect(
      await errorOf(http.Response('{"code":"NoRoute","message":"No"}', 400)),
      isA<RoutingException>()
          .having((e) => e.isNoRoute, 'isNoRoute', true)
          .having((e) => e.toString(), 'text', 'No (NoRoute)'),
    );
    expect(
      await errorOf(http.Response('{"error":"Bad","error_code":5}', 400)),
      isA<RoutingException>()
          .having((e) => e.message, 'message', 'Bad')
          .having((e) => e.code, 'code', '5'),
    );
    expect(
      await errorOf(http.Response('<html>', 502)),
      isA<RoutingException>()
          .having((e) => e.message, 'message', 'Status 502')
          .having((e) => e.statusCode, 'statusCode', 502),
    );
    expect(
      await errorOf(http.Response('{"code":"NoRoute","message":"No"}', 200)),
      isA<RoutingException>().having((e) => e.isNoRoute, 'isNoRoute', true),
    );
    expect(
      await errorOf(http.Response('{}', 200)),
      isA<RoutingException>().having((e) => e.isNoRoute, 'isNoRoute', false),
    );
    final slow = ValhallaService(
      url: url,
      client: MockClient((_) => Completer<http.Response>().future),
      timeout: const Duration(milliseconds: 10),
    );
    await expectLater(
      slow.requestRoutes(const [start, destination]),
      throwsA(isA<TimeoutException>()),
    );
    expect(() => routing.requestRoutes(const [start]), throwsArgumentError);
  });

  group('RouteCache', () {
    const points = [start, destination];

    test('answers the same request of all services', () async {
      final cache = RouteCache();
      ValhallaService create(String costing) => ValhallaService(
        url: url,
        costing: costing,
        cache: cache,
        client: client,
      );
      final routes = await Future.wait([
        create('auto').requestRoutes(points),
        create('auto').requestRoutes(points),
      ]);
      expect(routes.first, same(routes.last));
      expect(requests, hasLength(1));
      expect(create('auto').isCached(points), isTrue);
      expect(create('bicycle').isCached(points), isFalse);
      expect(create('auto').isCached(points, course: 90), isFalse);
      await create('bicycle').requestRoutes(points);
      expect(requests, hasLength(2));
      final german = ValhallaService(
        url: url,
        headers: const {'Accept-Language': 'de'},
        cache: cache,
      );
      expect(german.isCached(points), isFalse);
      cache.clear();
      expect(create('auto').isCached(points), isFalse);
    });

    test('forgets errors', () async {
      final routing = ValhallaService(
        url: url,
        cache: RouteCache(),
        client: client,
      );
      answer = () => http.Response('', 503);
      await expectLater(
        routing.requestRoutes(points),
        throwsA(isA<RoutingException>()),
      );
      expect(routing.isCached(points), isFalse);
      answer = () => http.Response(_response, 200);
      expect(await routing.requestRoutes(points), hasLength(1));
    });

    test('forgets old requests, and those used longest ago', () async {
      var now = DateTime(2027);
      await withClock(Clock(() => now), () async {
        final cache = RouteCache(maxRequests: 2);
        Future<void> get(String key) => cache.get(key, () async => const []);
        await get('a');
        await get('b');
        await get('a');
        await get('c');
        expect(['a', 'b', 'c'].map(cache.contains), [true, false, true]);
        now = now.add(const Duration(minutes: 10));
        expect(cache.contains('a'), isFalse);
      });
    });
  });

  group('waypoints without a leg of their own', () {
    List<(int, bool)> read(String response, [List<RoutePoint>? points]) => [
      for (final waypoint in NavigationRoute.parseOsrm(
        response,
        points: points,
      ).single.waypoints)
        (waypoint.index, waypoint.isStop),
    ];

    test('are at the end of their segment', () {
      // The second one is 200 m after the middle of the route.
      expect(
        read(_responseWithVia),
        [(0, true), (2, false), (2, true)],
      );
      expect(
        read(
          _osrm([
            [13, 47],
            [13, 47.009],
            [13, 47.018],
          ]),
        ),
        [(0, true), (1, false), (2, true)],
      );
    });

    test('can be on the same segment', () {
      final response = _osrm([
        [13, 47],
        [13, 47.002],
        [13, 47.007],
        [13, 47.018],
      ]);
      expect(
        read(response),
        [(0, true), (1, false), (1, false), (2, true)],
      );
    });

    test('can be at the end of a leg', () {
      final response = _osrm([
        [13, 47],
        [13, 47.01799],
        [13, 47.018],
      ]);
      const expected = [(0, true), (2, false), (2, true)];
      expect(read(response), expected);
      expect(read(response, const [start, via, destination]), expected);
    });

    /// A second leg of one kilometer, after that of [_osrm].
    String withSecondLeg(List<List<num>> waypoints) {
      final json = jsonDecode(_osrm(waypoints)) as Map<String, Object?>;
      if (json case {'routes': [{'legs': final List<Object?> legs}]}) {
        legs.add({
          'steps': [
            {
              'geometry': _polyline6(const [(47.018, 13.0), (47.027, 13.0)]),
              'duration': 50,
              'name': '',
              'maneuver': {'type': 'depart'},
            },
          ],
        });
      }
      return jsonEncode(json);
    }

    test('are known from the request', () {
      // Both are at the end of the first leg, so only the request can tell.
      final response = withSecondLeg([
        [13, 47],
        [13, 47.01799],
        [13, 47.018],
        [13, 47.027],
      ]);
      expect(
        read(response, const [start, via, destination, destination]),
        [(0, true), (2, false), (2, true), (3, true)],
      );
    });

    test('are no stops either if the service sends a leg for them', () {
      final response = withSecondLeg([
        [13, 47],
        [13, 47.018],
        [13, 47.027],
      ]);
      expect(
        read(response, const [start, via, destination]),
        [(0, true), (2, false), (3, true)],
      );
      expect(read(response), [(0, true), (2, true), (3, true)]);
    });
  });
}

/// Two kilometers to the north.
final String _response = _osrm([
  [13, 47],
  [13, 47.018],
]);

/// The same, with a point to pass through that is beside the second part.
final String _responseWithVia = _osrm([
  [13, 47],
  [13.001, 47.0108],
  [13, 47.018],
]);

String _osrm(List<List<num>> waypoints) => jsonEncode({
  'code': 'Ok',
  'waypoints': [
    for (final location in waypoints) {'name': '', 'location': location},
  ],
  'routes': [
    {
      'legs': [
        {
          'steps': [
            {
              'geometry': _polyline6(const [
                (47.0, 13.0),
                (47.009, 13.0),
                (47.018, 13.0),
              ]),
              'duration': 100,
              'name': '',
              'maneuver': {'type': 'depart'},
            },
          ],
        },
      ],
    },
  ],
});

String _polyline6(List<(double, double)> points) {
  final result = StringBuffer();
  var last = (0, 0);
  void write(int value) {
    var rest = value < 0 ? ~(value << 1) : value << 1;
    for (; rest >= 32; rest >>= 5) {
      result.writeCharCode((32 | (rest & 31)) + 63);
    }
    result.writeCharCode(rest + 63);
  }

  for (final (lat, lon) in points) {
    final next = ((lat * 1e6).round(), (lon * 1e6).round());
    write(next.$1 - last.$1);
    write(next.$2 - last.$2);
    last = next;
  }
  return result.toString();
}
