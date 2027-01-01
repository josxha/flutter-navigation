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
    expect(await errorOf(http.Response('{}', 200)), isFormatException);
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

  test('finds the waypoints without a leg of their own', () {
    final route = NavigationRoute.parseOsrm(_responseWithVia).single;
    expect(
      [for (final w in route.waypoints) (w.index, w.isStop)],
      [(0, true), (1, false), (2, true)],
    );
  });
}

/// Two kilometers to the north.
final String _response = _osrm([
  [13, 47],
  [13, 47.018],
]);

/// The same, with a point to pass through that is 76 m from the road.
final String _responseWithVia = _osrm([
  [13, 47],
  [13.001, 47.0091],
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
