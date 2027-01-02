import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/incident.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/road_number_service.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/traffic_service.dart';
import 'package:navigation_engine/src/segment_annotation.dart';
import 'package:navigation_engine/src/traffic_report.dart';

/// What the [AutobahnTrafficService] can load. Each one is a request for each
/// autobahn.
///
/// {@category Traffic and speed limits}
enum AutobahnReport {
  /// Road works.
  roadworks('roadworks'),

  /// Closed roads, entries and exits.
  closures('closure'),

  /// Traffic jams, accidents and other dangers.
  warnings('warning');

  const new(this._path);

  final String _path;
}

/// Adds the traffic jams, road works, closures and warnings of the autobahns in
/// Germany, from the API of the Autobahn GmbH.
///
/// It needs no key. The descriptions are in German. The route needs the
/// numbers of its roads, see [RouteStep.roadNumber], which OSRM and Valhalla
/// send. Those of Valhalla can miss some, see [requestRoadNumbers].
///
/// {@category Traffic and speed limits}
class AutobahnTrafficService extends TrafficService {
  /// Creates the service.
  new({
    Uri? url,
    this.reports = const {.roadworks, .closures, .warnings},
    this.maxAge = const Duration(minutes: 1),
    this.requestRoadNumbers,
    super.headers,
    super.timeout,
    super.client,
  }) : url = url ?? Uri.https('verkehr.autobahn.de', '/o/autobahn');

  /// The address of the API, for example of a proxy.
  final Uri url;

  /// What to load.
  final Set<AutobahnReport> reports;

  /// How long to use an answer again, for example for the other routes of the
  /// same trip.
  final Duration maxAge;

  /// Requests the numbers of further roads on a route, once for each route,
  /// such as [ValhallaRoadNumberService.requestRoadNumbers]. Names and other
  /// roads in the answer don't matter. Without it, only those of the steps
  /// count.
  final Future<Iterable<String>> Function(NavigationRoute route)?
  requestRoadNumbers;

  /// The answers of [requestRoadNumbers] for the line of a route.
  final _roadNumbers = Expando<Future<Iterable<String>>>();

  final _answers = <Uri, (DateTime, Future<List<TrafficReport>>)>{};

  static final _number = RegExp(r'^A ?(\d+[a-z]?)$');

  @override
  Future<NavigationRoute> addTraffic(NavigationRoute route) async {
    // Other countries have an A 1 too.
    if (!route.geometry.any(_isNearGermany)) return route;
    (Object, StackTrace)? error;
    var further = const Iterable<String>.empty();
    try {
      further = await _requestRoadNumbers(route);
    } on Exception catch (exception, trace) {
      // The roads of the steps are still useful.
      error = (exception, trace);
    }
    final roads = {
      for (final number in [
        for (final step in route.steps) ...?step.roadNumber?.split(';'),
        ...further,
      ])
        ?_number.firstMatch(number.trim())?[1],
    };
    final answers = await Future.wait([
      for (final road in roads)
        for (final kind in reports)
          _load(road, kind).then<Object>(
            (reports) => reports,
            // The other answers are still useful.
            onError: (Object error, StackTrace trace) => (error, trace),
          ),
    ]);
    final loaded = answers.whereType<List<TrafficReport>>().toList();
    if (loaded.isEmpty) {
      if (answers.firstOrNull ?? error case (
        final Object error,
        final StackTrace trace,
      )) {
        Error.throwWithStackTrace(error, trace);
      }
    }
    return addTrafficReports(route, [for (final list in loaded) ...list]);
  }

  Future<Iterable<String>> _requestRoadNumbers(NavigationRoute route) async {
    final request = requestRoadNumbers;
    if (request == null) return const [];
    final answer = _roadNumbers[route.geometry] ??= request(route);
    try {
      return await answer;
    } on Exception {
      // Try again the next time.
      _roadNumbers[route.geometry] = null;
      rethrow;
    }
  }

  static bool _isNearGermany(GeoPoint point) =>
      point.lat > 47.2 &&
      point.lat < 55.1 &&
      point.lon > 5.8 &&
      point.lon < 15.1;

  Future<List<TrafficReport>> _load(String road, AutobahnReport kind) {
    final now = clock.now();
    _answers.removeWhere((_, answer) => now.difference(answer.$1) >= maxAge);
    final address = url.replace(
      pathSegments: [
        ...url.pathSegments.where((segment) => segment.isNotEmpty),
        'A$road',
        'services',
        kind._path,
      ],
    );
    if (_answers[address] case (_, final answer)?) return answer;
    final answer = _request(address, kind, road);
    _answers[address] = (now, answer);
    return answer.onError((error, stackTrace) {
      // Try again the next time.
      if (_answers[address]?.$2 == answer) _answers.remove(address);
      Error.throwWithStackTrace(error!, stackTrace);
    });
  }

  Future<List<TrafficReport>> _request(
    Uri address,
    AutobahnReport kind,
    String road,
  ) async {
    try {
      return await send(
        http.Request('GET', address),
        (body) => _readReports(body, kind, road),
      );
    } on RoutingException catch (error) {
      // There is no such autobahn.
      if (error.statusCode == 404 || error.statusCode == 204) return const [];
      rethrow;
    }
  }
}

List<TrafficReport> _readReports(
  String body,
  AutobahnReport kind,
  String road,
) {
  if (jsonDecode(body) case final Map<String, Object?> json) {
    if (json[kind._path] case final List<Object?> items) {
      return [
        for (final item in items)
          if (item is Map<String, Object?>) ?_readReport(item, kind, road),
      ];
    }
  }
  throw FormatException('There is no list of ${kind._path}');
}

TrafficReport? _readReport(
  Map<String, Object?> json,
  AutobahnReport kind,
  String road,
) {
  // A weight limit for trucks.
  if ('${json['display_type']}'.startsWith('CLOSURE_LOAD')) return null;
  final line = switch (json['geometry']) {
    {'type': 'LineString', 'coordinates': final List<Object?> points} => [
      for (final point in points)
        if (point case [final num lon, final num lat, ...])
          GeoPoint(lat: lat.toDouble(), lon: lon.toDouble()),
    ],
    _ => const <GeoPoint>[],
  };
  if (line.isEmpty) return null;
  final texts = [
    if (json['description'] case final List<Object?> lines)
      for (final line in lines)
        if (line is String) line.trim(),
  ];
  final events = [
    for (final text
        in texts
            .skipWhile((text) => text != 'Ereignismeldung:')
            .skip(1)
            .takeWhile((text) => text.isNotEmpty))
      // The numbers are also in fields.
      if (!text.contains(':')) text.replaceFirst(RegExp('^- '), ''),
  ];
  final congestion = switch (json['abnormalTrafficType']) {
    'STATIONARY_TRAFFIC' || 'QUEUING_TRAFFIC' => Congestion.severe,
    'SLOW_TRAFFIC' => Congestion.heavy,
    'HEAVY_TRAFFIC' => Congestion.moderate,
    _ => null,
  };
  final startsAt = DateTime.tryParse('${json['startTimestamp']}');
  final readTimes = _readTimes(texts);
  // Without any time, a closure could be for another day.
  if (readTimes == null && startsAt == null && kind != .warnings) return null;
  final times = readTimes ?? <(DateTime?, DateTime?)>[(startsAt, null)];
  final now = clock.now();
  final id = '${json['identifier']}';
  final description = [
    '${json['title'] ?? ''}'.trim(),
    for (final text in texts)
      if (text.isNotEmpty) text,
  ].join('\n');
  final incidents = [
    for (final (start, end) in times)
      if (end == null || end.isAfter(now))
        Incident(
          // The same after others are over.
          id: start == null || end == null
              ? id
              : '$id#${start.toIso8601String()}',
          type: switch (kind) {
            .roadworks => .construction,
            .closures => .roadClosure,
            .warnings when events.isEmpty && congestion == null =>
              .miscellaneous,
            .warnings =>
              _typeOf(events) ?? (congestion == null ? null : .congestion),
          },
          // Where it is on the route is found later.
          startIndex: 0,
          description: events.isEmpty ? null : events.join(', '),
          longDescription: description,
          startsAt: start,
          endsAt: end,
          isClosed:
              kind == .closures ||
              json['isBlocked'] == 'true' ||
              events.any((text) => text.toLowerCase().contains('vollsperrung')),
          roadNames: ['A$road'],
        ),
  ];
  if (incidents.isEmpty) return null;
  return TrafficReport(
    line: line,
    // It starts or ends on the autobahn, which stays open.
    needsWholeLine: json['display_type'] == 'CLOSURE_ENTRY_EXIT',
    incidents: incidents,
    congestion: congestion,
    delay: 60 * (double.tryParse('${json['delayTimeValue']}') ?? 0),
  );
}

/// The type of the first event that has one.
IncidentType? _typeOf(List<String> events) {
  for (final event in events) {
    final text = event.toLowerCase();
    for (final (words, type) in const <(String, IncidentType)>[
      ('unfall', .accident),
      // Before the closed road, as a lane can be closed too.
      ('fahrstreifen', .laneRestriction),
      ('sperr', .roadClosure),
      ('panne|defekt|liegengeblieben', .disabledVehicle),
      ('baustelle|bauarbeiten', .construction),
      // Not "Geschwindigkeit" and "Kreis".
      (
        r'nebel|glätte|glatt|schnee|\beis\b|sturm|(?<!sch)wind|regen|aquaplaning',
        .weather,
      ),
      (
        r'gegenst|hindernis|\btier|person|schäden|gefahr|falschfahrer|ölspur',
        .roadHazard,
      ),
    ]) {
      if (RegExp(words).hasMatch(text)) return type;
    }
  }
  return null;
}

/// Reads when a message counts from its German text, as the fields only have
/// the start, and road works at night have several times. Null if it has no
/// time, and an empty list if there is none in the next days.
List<(DateTime, DateTime)>? _readTimes(List<String> texts) {
  const date = r'(\d\d)\.(\d\d)\.(\d\d)';
  const time = r'(\d\d):(\d\d)';
  final period = RegExp(
    '^$date (?:von )?$time (?:Uhr )?bis (?:zum $date )?$time',
  );
  final weekly = RegExp(
    '^Jeden (.+) zwischen dem $date und dem $date von $time bis $time',
  );
  final single = RegExp('^(Beginn|Ende): $date um $time');
  // Comes after "Die Baustelle gilt nicht an folgenden Tagen:".
  final dayOff = RegExp('^$date\$');
  // The day at a group of a match, and the time of a day at another group.
  DateTime day(Match match, int i) => DateTime.utc(
    2000 + int.parse(match[i + 2]!),
    int.parse(match[i + 1]!),
    int.parse(match[i]!),
  );
  DateTime at(DateTime day, Match match, int i) => _germanTime(
    day.year,
    day.month,
    day.day,
    int.parse(match[i]!),
    int.parse(match[i + 1]!),
  );

  var hasTimes = false;
  final times = <(DateTime, DateTime)>[];
  final daysOff = <(DateTime, DateTime)>[];
  DateTime? start;
  for (final text in texts) {
    if (period.firstMatch(text) case final match?) {
      hasTimes = true;
      final first = day(match, 1);
      final last = match[6] == null ? first : day(match, 6);
      times.add((at(first, match, 4), at(last, match, 9)));
    } else if (weekly.firstMatch(text) case final match?) {
      hasTimes = true;
      final (first, last) = (day(match, 2), day(match, 5));
      final now = clock.now().toUtc();
      // It can go on for years, but a trip doesn't.
      for (var i = -1; i <= 2; i++) {
        final date = DateTime.utc(now.year, now.month, now.day + i);
        if (date.isBefore(first) || date.isAfter(last)) continue;
        if (!match[1]!.contains('Tag') &&
            !match[1]!.contains(_weekdays[date.weekday - 1])) {
          continue;
        }
        final from = at(date, match, 8);
        final to = at(date, match, 10);
        final nextDay = DateTime.utc(date.year, date.month, date.day + 1);
        times.add((from, to.isAfter(from) ? to : at(nextDay, match, 10)));
      }
    } else if (single.firstMatch(text) case final match?) {
      final time = at(day(match, 2), match, 5);
      if (match[1] == 'Beginn') {
        start = time;
      } else if (start != null) {
        hasTimes = true;
        times.add((start, time));
        start = null;
      }
    } else if (dayOff.firstMatch(text) case final match?) {
      final date = day(match, 1);
      daysOff.add((
        _germanTime(date.year, date.month, date.day, 0, 0),
        _germanTime(date.year, date.month, date.day, 24, 0),
      ));
    }
  }
  if (!hasTimes) return null;

  // The evening and the night after it, for example.
  times.sort((a, b) => a.$1.compareTo(b.$1));
  final joined = <(DateTime, DateTime)>[];
  for (final (from, to) in times) {
    if (joined.lastOrNull case (final start, final end)
        when !from.isAfter(end)) {
      joined.last = (start, to.isAfter(end) ? to : end);
    } else {
      joined.add((from, to));
    }
  }
  return daysOff.fold<List<(DateTime, DateTime)>>(
    joined,
    (times, dayOff) => [
      for (final (from, to) in times) ...[
        if (from.isBefore(dayOff.$1))
          (from, to.isBefore(dayOff.$1) ? to : dayOff.$1),
        if (to.isAfter(dayOff.$2))
          (from.isAfter(dayOff.$2) ? from : dayOff.$2, to),
      ],
    ],
  );
}

const _weekdays = [
  'Montag',
  'Dienstag',
  'Mittwoch',
  'Donnerstag',
  'Freitag',
  'Samstag',
  'Sonntag',
];

/// The time of a clock in Germany, which can be in another time zone than the
/// device.
DateTime _germanTime(int year, int month, int day, int hour, int minute) {
  final winter = DateTime.utc(year, month, day, hour - 1, minute);
  // Summer time is from the last Sunday of March to the one of October, and
  // changes at 1:00 UTC.
  DateTime lastSunday(int month) {
    final last = DateTime.utc(year, month, 31, 1);
    return last.subtract(Duration(days: last.weekday % 7));
  }

  final summer = winter.subtract(const Duration(hours: 1));
  return !summer.isBefore(lastSunday(3)) && summer.isBefore(lastSunday(10))
      ? summer
      : winter;
}
