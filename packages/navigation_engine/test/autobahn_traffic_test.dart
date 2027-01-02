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
    Future<Iterable<String>> Function(NavigationRoute)? requestRoadNumbers,
  }) => AutobahnTrafficService(
    requestRoadNumbers: requestRoadNumbers,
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

  test('asks for further roads, once for each route', () async {
    var calls = 0;
    final service = create(
      requestRoadNumbers: (_) async {
        calls++;
        return ['A 2', 'A 3', 'B 8', 'Ruhrstraße'];
      },
    );
    await Future.wait([service.addTraffic(route), service.addTraffic(route)]);
    await service.addTraffic(route);
    expect(calls, 1);
    expect(
      {for (final url in requests) url.pathSegments[2]},
      {'A3', 'A2'},
    );
  });

  test('still has the roads of the steps without the further ones', () async {
    await create(
      requestRoadNumbers: (_) async => throw const RoutingException('No'),
    ).addTraffic(route);
    expect({for (final url in requests) url.pathSegments[2]}, {'A3'});
    await expectLater(
      create(
        requestRoadNumbers: (_) async => throw const RoutingException('No'),
      ).addTraffic(
        NavigationRoute(
          geometry: route.geometry,
          steps: const [RouteStep(startIndex: 0, endIndex: 40, duration: 1)],
        ),
      ),
      throwsA(isA<RoutingException>()),
    );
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
            '',
            'A3: Hier -> Dort',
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
        ('nights#2027-07-04T19:00:00.000Z', DateTime.utc(2027, 7, 4, 19)),
        (
          'nights#2027-12-06T06:30:00.000Z',
          DateTime.utc(2027, 12, 6, 6, 30),
        ),
        // One site, with summer time until this day.
        (
          'part 0#2027-10-30T22:00:00.000Z',
          DateTime.utc(2027, 10, 30, 22),
        ),
      ],
    );
    expect(busy.incidents.first.endsAt, DateTime.utc(2027, 7, 5, 3));
    expect(busy.incidents.last.endsAt, DateTime.utc(2027, 10, 31, 11));
    expect(busy.incidents.last.endIndex, closeTo(29, 1));
  });

  test('reads times that repeat', () async {
    Future<List<(DateTime?, DateTime?)>> timesOf(
      List<String> description,
    ) async {
      final busy = await create(
        closure: [
          report('a', [at(0, 1000), at(0, 1400)], description: description),
        ],
      ).addTraffic(route);
      return [
        for (final Incident(:startsAt, :endsAt) in busy.incidents)
          (startsAt, endsAt),
      ];
    }

    const nights = [
      // ignore: no_adjacent_strings_in_list, one line of the text
      'Jeden Mittwoch und Mittwoch zwischen '
          'dem 06.01.27 und dem 28.10.27 von 22:00 bis 00:00 Uhr.',
      // ignore: no_adjacent_strings_in_list, one line of the text
      'Jeden Donnerstag und Donnerstag zwischen '
          'dem 07.01.27 und dem 28.10.27 von 00:00 bis 05:00 Uhr.',
    ];
    // A Saturday, and a Tuesday.
    await withClock(Clock.fixed(DateTime.utc(2027, 1, 2, 9)), () async {
      expect(await timesOf(nights), isEmpty);
    });
    await withClock(Clock.fixed(DateTime.utc(2027, 1, 5, 9)), () async {
      expect(await timesOf(nights), [
        (DateTime.utc(2027, 1, 6, 21), DateTime.utc(2027, 1, 7, 4)),
      ]);
      expect(
        await timesOf([
          // ignore: no_adjacent_strings_in_list, one line of the text
          'Jeden Tag '
              'zwischen dem 04.01.27 und dem 05.01.27 von 21:00 bis 05:00 Uhr.',
        ]),
        [
          (DateTime.utc(2027, 1, 4, 20), DateTime.utc(2027, 1, 5, 4)),
          (DateTime.utc(2027, 1, 5, 20), DateTime.utc(2027, 1, 6, 4)),
        ].skip(1),
      );
      expect(
        await timesOf([
          '25.08.26 00:00 Uhr bis zum 31.01.27 24:00 Uhr.',
          '04.01.27 00:00 bis zum 05.01.27 24:00 Uhr.',
        ]),
        [(DateTime.utc(2026, 8, 24, 22), DateTime.utc(2027, 1, 31, 23))],
      );
      // Without a day, in summer time.
      expect(
        await timesOf([
          'Beginn: 25.11.24 um 05:00 Uhr',
          'Ende: 09.01.30 um 20:00 Uhr',
          'Die Baustelle gilt nicht an folgenden Tagen:',
          '04.06.27',
          '(Ende der Gesamtmaßnahme: 09.01.30)',
        ]),
        [
          (DateTime.utc(2024, 11, 25, 4), DateTime.utc(2027, 6, 3, 22)),
          (DateTime.utc(2027, 6, 4, 22), DateTime.utc(2030, 1, 9, 19)),
        ],
      );
      // It is over, and a text that we don't know.
      expect(await timesOf(['04.01.27 von 07:00 bis 16:00 Uhr']), isEmpty);
      expect(await timesOf(['Immer bei Vollmond ab 22:00 Uhr']), isEmpty);
    });
  });

  test('reads closures and warnings', () async {
    final line = [at(0, 1000), at(0, 1400)];
    const since = {'startTimestamp': '2027-01-01T00:00:00Z'};
    final busy = await create(
      closure: [
        report('closed', line, fields: since),
        report(
          'trucks',
          line,
          fields: {...since, 'display_type': 'CLOSURE_LOAD_VZ_16'},
        ),
      ],
      warning: [
        for (final events in [
          ['- Unfall', 'Vollsperrung'],
          ['Vollsperrung'],
          ['1 Fahrstreifen gesperrt'],
          ['- Gegenstand auf der Fahrbahn'],
          ['- Geschwindigkeit reduzieren'],
          ['- Seitenwind'],
          <String>[],
        ])
          report(
            events.join(),
            line,
            description: ['Ereignismeldung:', ...events, '', 'A3: Unfall'],
            fields: since,
          ),
      ],
    ).addTraffic(route);
    expect(
      [
        for (final Incident(:type, :isClosed, :description) in busy.incidents)
          (description, type, isClosed),
      ],
      [
        (null, IncidentType.roadClosure, true),
        ('Unfall, Vollsperrung', IncidentType.accident, true),
        ('Vollsperrung', IncidentType.roadClosure, true),
        ('1 Fahrstreifen gesperrt', IncidentType.laneRestriction, false),
        ('Gegenstand auf der Fahrbahn', IncidentType.roadHazard, false),
        ('Geschwindigkeit reduzieren', null, false),
        ('Seitenwind', IncidentType.weather, false),
        (null, IncidentType.miscellaneous, false),
      ],
    );
    expect(busy.incidents.first.roadNames, ['A3']);
  });

  test('uses the answers that arrive', () async {
    final service = AutobahnTrafficService(
      client: MockClient(
        (request) async => request.url.path.endsWith('closure')
            ? http.Response(
                jsonEncode({
                  'closure': [
                    report(
                      'a',
                      [at(0, 1000), at(0, 1400)],
                      fields: {'startTimestamp': '2027-01-01T00:00:00Z'},
                    ),
                  ],
                }),
                200,
              )
            : http.Response('', 500),
      ),
    );
    expect((await service.addTraffic(route)).incidents, hasLength(1));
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
