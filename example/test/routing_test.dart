import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/routing.dart';
import 'package:navigation_example/trip_options.dart';

void main() {
  const points = [GeoPoint(lat: 47, lon: 13), GeoPoint(lat: 47.1, lon: 13)];
  const osrm = (
    service: RoutingService.osrm,
    mode: TravelMode.bicycle,
    language: VoiceLanguage.english,
  );

  test('asks the server once for the same route', () async {
    final requests = <http.Request>[];
    await http.runWithClient(
      () async {
        final routes = await Future.wait([
          requestRoute(points, osrm),
          requestRoute(points, osrm),
        ]);
        expect(routes.first, isNotNull);
        expect(await requestRoute(points, osrm), same(routes.first));
        expect(isRouteCached(points, osrm), isTrue);
        expect(requests, hasLength(1));
        await requestRoute(points, osrm, course: 90);
        expect(requests, hasLength(2));
      },
      () => MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(utf8.encode(_osrm), 200);
      }),
    );
    expect(requests.first.url.path, startsWith('/routed-bike/'));
    expect(requests.last.url.queryParameters['bearings'], '90,60;');
  });

  test('asks the server again after an error', () async {
    var status = 503;
    final other = points.reversed.toList();
    await http.runWithClient(
      () async {
        await expectLater(
          requestRoute(other, osrm),
          throwsA(isA<http.ClientException>()),
        );
        status = 400;
        expect(await requestRoute(other, osrm), isNull);
      },
      () => MockClient((_) async => http.Response('', status)),
    );
  });
}

/// A response with the steps north, right in a roundabout, and east.
final String _osrm = jsonEncode({
  'code': 'Ok',
  'waypoints': [
    for (final location in [
      [13, 47],
      [13.1, 47.1],
    ])
      {'name': '', 'location': location, 'distance': 0},
  ],
  'routes': [
    {
      'distance': 300,
      'duration': 30,
      'geometry': '_`hyxA_sqoW_ibE??_ibE',
      'legs': [
        {
          'distance': 300,
          'duration': 30,
          'summary': '',
          'steps': [
            _step({'type': 'depart', 'bearing_after': 0}, name: 'Main Street'),
            _step({
              'type': 'roundabout',
              'modifier': 'right',
              'exit': 1,
              'bearing_before': 0,
              'bearing_after': 45,
            }, ref: 'B 1'),
            _step({
              'type': 'exit roundabout',
              'modifier': 'right',
              'exit': 1,
              'bearing_before': 45,
              'bearing_after': 90,
            }, ref: 'B 1'),
            _step({'type': 'arrive', 'bearing_before': 90}),
          ],
        },
      ],
    },
  ],
});

Map<String, Object?> _step(
  Map<String, Object?> maneuver, {
  String name = '',
  String? ref,
}) => {
  'distance': 100,
  'duration': 10,
  'name': name,
  'ref': ref,
  'mode': 'driving',
  'driving_side': 'right',
  'geometry': '_`hyxA_sqoW_ibE??_ibE',
  'maneuver': {
    'location': [13, 47],
    'bearing_before': 0,
    'bearing_after': 0,
    ...maneuver,
  },
  'intersections': <Object>[],
};
