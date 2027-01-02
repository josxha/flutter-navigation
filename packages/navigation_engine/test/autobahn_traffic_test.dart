import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navigation_engine/navigation_engine.dart';

import 'routes.dart';

void main() {
  /// 4 km to the north on the A 3, with a point every 100 m.
  final route = NavigationRoute(
    geometry: [for (var i = 0; i <= 40; i++) at(0, i * 100)],
    steps: const [
      RouteStep(startIndex: 0, endIndex: 10, duration: 40),
      RouteStep(
        startIndex: 10,
        endIndex: 40,
        duration: 120,
        roadNumber: 'A 3; E 35',
      ),
    ],
  );

  Map<String, Object?> report(
    String id,
    List<GeoPoint> line, {
    List<String> description = const [],
    Map<String, Object?> fields = const {},
  }) => {
    'identifier': id,
    'title': 'A3 | Here - There',
    'display_type': 'WARNING',
    'isBlocked': 'false',
    'future': false,
    'description': description,
    'geometry': {
      'type': 'LineString',
      'coordinates': [
        for (final GeoPoint(:lat, :lon) in line) [lon, lat],
      ],
    },
    ...fields,
  };

  late List<Uri> requests;
  setUp(() => requests = []);

  AutobahnTrafficService create({
    List<Object?> roadworks = const [],
    List<Object?> closure = const [],
    List<Object?> warning = const [],
    int status = 200,
  }) => AutobahnTrafficService(
    client: MockClient((request) async {
      requests.add(request.url);
      final kind = request.url.pathSegments.last;
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            kind: switch (kind) {
              'roadworks' => roadworks,
              'closure' => closure,
              _ => warning,
            },
          }),
        ),
        status,
      );
    }),
  );

  test('asks for the autobahns of the route, once per minute', () async {
    final service = create();
    await withClock(Clock.fixed(start), () async {
      expect(await service.addTraffic(route), route);
      await service.addTraffic(route);
    });
    expect(
      [for (final uri in requests) '$uri'],
      [
        for (final kind in ['roadworks', 'closure', 'warning'])
          'https://verkehr.autobahn.de/o/autobahn/A3/services/$kind',
      ],
    );
    await withClock(
      Clock.fixed(start.add(const Duration(minutes: 1))),
      () => service.addTraffic(route),
    );
    expect(requests, hasLength(6));

    // The A 1 in Austria.
    await service.addTraffic(
      NavigationRoute(
        geometry: const [
          GeoPoint(lat: 46.9, lon: 15.5),
          GeoPoint(lat: 46.8, lon: 15.5),
        ],
        steps: const [
          RouteStep(startIndex: 0, endIndex: 1, duration: 9, roadNumber: 'A 1'),
        ],
      ),
    );
    expect(requests, hasLength(6));
  });

  test('adds a traffic jam with its delay', () async {
    final busy = await create(
      warning: [
        report(
          'jam',
          // Starts before the part of the route, 5 m beside it.
          [at(5, 2000), at(5, 3000)],
          description: [
            'Beginn: 02.01.27 um 01:34 Uhr',
            'Ereignismeldung:',
            '- Stockender Verkehr',
            '- Reisezeitverlust: 5 Minuten (abnehmend)',
          ],
          fields: {
            'abnormalTrafficType': 'SLOW_TRAFFIC',
            'delayTimeValue': '5',
            'startTimestamp': '2027-01-02T00:34:00Z',
          },
        ),
        // The other direction, and another road.
        report('other', [at(-10, 3000), at(-10, 2000)]),
        report('crossing', [at(-500, 2050), at(500, 2050)]),
      ],
    ).addTraffic(route);

    final incident = busy.incidents.single;
    expect(incident.id, 'jam');
    expect(incident.type, IncidentType.congestion);
    expect(incident.startIndex, closeTo(20, 1));
    expect(incident.endIndex, closeTo(30, 1));
    expect(incident.description, 'Stockender Verkehr');
    expect(incident.startsAt, DateTime.utc(2027, 1, 2, 0, 34));
    expect(busy.annotations[25].congestion, Congestion.heavy);
    expect(busy.annotations[10].congestion, isNull);
    expect(busy.duration, closeTo(route.duration + 300, 1));
    expect(busy.durationTo(1900), closeTo(route.durationTo(1900), 1));
    expect(busy.durationTo(2500), closeTo(route.durationTo(2500) + 150, 2));
    expect(RouteAlert.of(busy).single, isA<TrafficAlert>());
  });

  test('a route along a part of a traffic jam gets a part of it', () async {
    final busy = await create(
      warning: [
        report(
          'jam',
          [at(0, -3000), at(0, 1000)],
          fields: {
            'abnormalTrafficType': 'STATIONARY_TRAFFIC',
            'delayTimeValue': '8',
          },
        ),
      ],
    ).addTraffic(route);
    expect(busy.incidents.single.startIndex, 0);
    expect(busy.duration, closeTo(route.duration + 120, 5));
    expect(busy.annotations.first.congestion, Congestion.severe);
  });

  test('reads the times of road works in Germany', () async {
    final busy = await create(
      roadworks: [
        report(
          'nights',
          [at(0, 1000), at(0, 1400)],
          description: [
            '04.07.27 21:00 bis zum 05.07.27 05:00 Uhr.',
            '06.12.27 von 07:30 bis 16:00 Uhr',
            '(Ende der Gesamtmaßnahme: 22.09.29)',
          ],
          fields: {'future': true},
        ),
        for (final (i, from) in [2000, 2400].indexed)
          report(
            'part $i',
            [at(0, from.toDouble()), at(0, from + 500)],
            description: [
              'Beginn: 31.10.27 um 00:00 Uhr',
              'Ende: 31.10.27 um 12:00 Uhr',
            ],
          ),
      ],
    ).addTraffic(route);
    expect(
      [for (final Incident(:id, :startsAt) in busy.incidents) (id, startsAt)],
      [
        ('nights', DateTime.utc(2027, 7, 4, 19)),
        ('nights#1', DateTime.utc(2027, 12, 6, 6, 30)),
        // One site, with summer time until this day.
        ('part 0', DateTime.utc(2027, 10, 30, 22)),
      ],
    );
    expect(busy.incidents.first.endsAt, DateTime.utc(2027, 7, 5, 3));
    expect(busy.incidents.last.endsAt, DateTime.utc(2027, 10, 31, 11));
    expect(busy.incidents.last.endIndex, closeTo(29, 1));
  });

  test('reads closures and warnings', () async {
    final line = [at(0, 1000), at(0, 1400)];
    final busy = await create(
      closure: [
        report('closed', line, fields: {'display_type': 'CLOSURE'}),
        report('trucks', line, fields: {'display_type': 'CLOSURE_LOAD_VZ_16'}),
        report('later', line, fields: {'future': true}),
      ],
      warning: [
        for (final text in ['Unfall', 'Gegenstand auf der Fahrbahn', 'Etwas'])
          report(text, line, description: ['- $text']),
      ],
    ).addTraffic(route);
    expect(
      {
        for (final Incident(:id, :type, :isClosed) in busy.incidents)
          id: (type, isClosed),
      },
      {
        'closed': (IncidentType.roadClosure, true),
        'Unfall': (IncidentType.accident, false),
        'Gegenstand auf der Fahrbahn': (IncidentType.roadHazard, false),
        'Etwas': (null, false),
      },
    );
  });

  test('throws errors, except for an unknown road', () async {
    expect(await create(status: 404).addTraffic(route), route);
    final broken = create(status: 500);
    await expectLater(
      broken.addTraffic(route),
      throwsA(isA<RoutingException>()),
    );
    // It is not kept.
    final count = requests.length;
    await expectLater(
      broken.addTraffic(route),
      throwsA(isA<RoutingException>()),
    );
    expect(requests.length, count + 3);
  });
}
