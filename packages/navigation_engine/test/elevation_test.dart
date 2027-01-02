import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navigation_engine/navigation_engine.dart';

import 'routes.dart';

void main() {
  group('ElevationProfile', () {
    test('sums up the climbs without the noise', () {
      final profile = ElevationProfile(
        distance: 800,
        elevations: const [100, 102, 100, 110, 109, 120, 100, 101, 99],
      );
      expect((profile.lowest, profile.highest), (99, 120));
      expect((profile.ascent, profile.descent), (20, 21));
      expect(profile.elevationAt(250), 105);
      expect(profile.elevationAt(-1), 100);
      expect(profile.elevationAt(900), 99);
      // The rest of the climb is too small.
      expect(profile.changeFrom(450), (ascent: 0, descent: 21));
      expect(profile.changeFrom(800), (ascent: 0, descent: 0));
    });

    test('leaves out a small climb at the start', () {
      final profile = ElevationProfile(
        distance: 500,
        elevations: const [100, 105, 90, 99, 40, 40],
      );
      expect(profile.changeFrom(0), (ascent: 0, descent: 65));
      expect(profile.changeFrom(150), (ascent: 0, descent: 59));
      final down = ElevationProfile(
        distance: 200,
        elevations: const [100, 95, 110],
      );
      expect(down.changeFrom(0), (ascent: 15, descent: 0));
    });

    test('needs two elevations', () {
      expect(
        () => ElevationProfile(distance: 1, elevations: const [1]),
        throwsArgumentError,
      );
    });
  });

  group('ValhallaElevationService', () {
    late http.Request request;
    Future<ElevationProfile?> send(
      Object? Function(int count) heights, {
      int maxPoints = 4,
      int status = 200,
    }) => ValhallaElevationService(
      url: Uri.parse('https://example.com/height'),
      headers: const {'X-Key': '1'},
      client: MockClient((sent) async {
        request = sent;
        final shape = (jsonDecode(sent.body) as Map)['shape'] as List;
        return http.Response(
          jsonEncode({'height': heights(shape.length)}),
          status,
        );
      }),
    ).requestProfile(northAndEast, maxPoints: maxPoints);

    test('asks for points along the route', () async {
      final profile = await send((count) => List.filled(count, 5));
      expect(profile!.elevations, [5, 5, 5, 5, 5]);
      expect(profile.distance, northAndEast.distance);
      expect(request.headers['X-Key'], '1');
      // Browsers ask for permission before they send JSON.
      expect(request.headers['content-type'], startsWith('text/plain'));
      final shape = (jsonDecode(request.body) as Map)['shape'] as List;
      final end = northAndEast.geometry.last;
      expect(shape.last, {
        'lat': closeTo(end.lat, 1e-9),
        'lon': closeTo(end.lon, 1e-9),
      });

      // One every 30 m.
      await send((count) => List.filled(count, 5), maxPoints: 500);
      expect((jsonDecode(request.body) as Map)['shape'], hasLength(68));
    });

    test('fills gaps', () async {
      expect((await send((_) => [null, 10, null, 20, null]))!.elevations, [
        10,
        10,
        15,
        20,
        20,
      ]);
      expect(await send((count) => List.filled(count, null)), isNull);
    });

    test('throws if the response is not valid', () async {
      for (final heights in [
        null,
        <int>[1],
        'a',
        List.filled(5, 'a'),
      ]) {
        await expectLater(
          send((_) => heights),
          throwsA(isA<RoutingException>()),
        );
      }
      await expectLater(
        send((_) => null, status: 400),
        throwsA(
          isA<RoutingException>().having((e) => e.statusCode, 'status', 400),
        ),
      );
    });
  });
}
