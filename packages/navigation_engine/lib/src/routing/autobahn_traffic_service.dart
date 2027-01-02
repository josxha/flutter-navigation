import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/incident.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/route_place.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/send_request.dart';
import 'package:navigation_engine/src/routing/traffic_service.dart';
import 'package:navigation_engine/src/segment_annotation.dart';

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
/// It needs no key. The descriptions are in German. The route needs the numbers
/// of its roads, see [RouteStep.roadNumber], which OSRM and Valhalla send.
///
/// {@category Traffic and speed limits}
class AutobahnTrafficService extends TrafficService {
  /// Creates the service.
  new({
    Uri? url,
    this.reports = const {.roadworks, .closures, .warnings},
    this.maxAge = const Duration(minutes: 1),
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

  final _answers = <Uri, (DateTime, Future<List<_Report>>)>{};

  static final _number = RegExp(r'^A ?(\d+[a-z]?)$');

  @override
  Future<NavigationRoute> addTraffic(NavigationRoute route) async {
    final roads = {
      // Other countries have an A 1 too.
      if (route.geometry.any(_isNearGermany))
        for (final step in route.steps)
          for (final number in step.roadNumber?.split(';') ?? const <String>[])
            ?_number.firstMatch(number.trim())?[1],
    };
    final reports = await Future.wait([
      for (final road in roads)
        for (final kind in this.reports) _load(road, kind),
    ]);
    return _apply(route, [for (final list in reports) ...list]);
  }

  static bool _isNearGermany(GeoPoint point) =>
      point.lat > 47.2 &&
      point.lat < 55.1 &&
      point.lon > 5.8 &&
      point.lon < 15.1;

  Future<List<_Report>> _load(String road, AutobahnReport kind) {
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
    final answer = _request(address, kind);
    _answers[address] = (now, answer);
    return answer.onError((error, stackTrace) {
      // Try again the next time.
      if (_answers[address]?.$2 == answer) _answers.remove(address);
      Error.throwWithStackTrace(error!, stackTrace);
    });
  }

  Future<List<_Report>> _request(Uri address, AutobahnReport kind) async {
    try {
      return await sendRequest(
        http.Request('GET', address)..headers.addAll(headers),
        client: client,
        timeout: timeout,
        read: (body) => _readReports(body, kind),
      );
    } on RoutingException catch (error) {
      // There is no such autobahn.
      if (error.statusCode == 404 || error.statusCode == 204) return const [];
      rethrow;
    }
  }

  static NavigationRoute _apply(NavigationRoute route, List<_Report> reports) {
    final parts = <_Part>[];
    final ids = {for (final incident in route.incidents) incident.id};
    for (final report in reports) {
      // A junction belongs to two roads.
      if (!ids.add(report.id)) continue;
      if (findPartAlong(route, report.line) case (:final start, :final end)) {
        parts.add((report: report, start: start, end: end));
      }
    }
    if (parts.isEmpty) return route;
    parts.sort((a, b) => a.start.compareTo(b.start));

    final incidents = <Incident>[];
    final segments = route.geometry.length - 1;
    final congestion = <int, Congestion>{};
    final delays = <int, double>{};
    for (final part in _joinRoadworks(parts)) {
      final report = part.report;
      final first = route.segmentAt(part.start);
      final last = route.segmentAt(part.end);
      for (final (i, (startsAt, endsAt)) in report.times.indexed) {
        incidents.add(
          Incident(
            id: i == 0 ? report.id : '${report.id}#$i',
            type: report.type,
            startIndex: first,
            endIndex: min(last + 1, segments),
            description: report.description,
            longDescription: report.longDescription,
            startsAt: startsAt,
            endsAt: endsAt,
            isClosed: report.isClosed,
            roadNames: [report.road],
          ),
        );
      }
      if (report.congestion case final level?) {
        for (var i = first; i <= last; i++) {
          final other = congestion[i];
          if (other == null || other.index < level.index) {
            congestion[i] = level;
          }
        }
      }
      if (report.delay > 0) {
        final length = part.end - part.start;
        // The user can drive along a part of the traffic jam only.
        final delay =
            report.delay * min(1, length / max(1, _lengthOf(report.line)));
        for (var i = first; i <= last; i++) {
          final from = max(part.start, route.distanceAt(i));
          final to = min(part.end, route.distanceAt(i + 1));
          if (to > from) {
            delays[i] = (delays[i] ?? 0) + delay * (to - from) / length;
          }
        }
      }
    }

    SegmentAnnotation annotationOf(int i) {
      final old =
          route.annotations.elementAtOrNull(i) ?? const SegmentAnnotation();
      final from = route.distanceAt(i);
      final to = route.distanceAt(i + 1);
      return old.copyWith(
        congestion: congestion[i],
        // The route only uses them if each segment has one.
        duration: delays.isEmpty
            ? null
            : route.durationTo(to) - route.durationTo(from) + (delays[i] ?? 0),
      );
    }

    return route.copyWith(
      incidents: [...route.incidents, ...incidents],
      annotations: [for (var i = 0; i < segments; i++) annotationOf(i)],
      steps: [
        for (final step in route.steps)
          step.copyWith(
            duration: [
              step.duration,
              for (var i = step.startIndex; i < step.endIndex; i++) ?delays[i],
            ].reduce((a, b) => a + b),
          ),
      ],
    );
  }

  /// One site has several reports for its parts, which overlap.
  static List<_Part> _joinRoadworks(List<_Part> parts) {
    final joined = <_Part>[];
    for (final part in parts) {
      final i = part.report.type != .construction
          ? -1
          : joined.lastIndexWhere(
              (other) =>
                  other.report.type == .construction &&
                  other.end >= part.start &&
                  listEquals(other.report.times, part.report.times),
            );
      if (i < 0) {
        joined.add(part);
      } else {
        final (:report, :start, :end) = joined[i];
        joined[i] = (report: report, start: start, end: max(end, part.end));
      }
    }
    return joined;
  }

  static double _lengthOf(List<GeoPoint> line) {
    var length = 0.0;
    for (var i = 0; i + 1 < line.length; i++) {
      length += line[i].distanceTo(line[i + 1]);
    }
    return length;
  }
}

/// A report, and where it is on the route.
typedef _Part = ({_Report report, double start, double end});

/// One of the messages for an autobahn.
class const _Report({
  required final String id,
  required final String road,
  required final IncidentType? type,
  required final List<GeoPoint> line,
  required final String? description,
  required final String longDescription,

  /// When it counts, with at least one entry.
  required final List<(DateTime?, DateTime?)> times,
  required final bool isClosed,
  required final Congestion? congestion,

  /// The seconds that it costs.
  required final double delay,
});

List<_Report> _readReports(String body, AutobahnReport kind) {
  if (jsonDecode(body) case final Map<String, Object?> json) {
    if (json[kind._path] case final List<Object?> items) {
      return [
        for (final item in items)
          if (item is Map<String, Object?>) ?_readReport(item, kind),
      ];
    }
  }
  throw FormatException('There is no list of ${kind._path}');
}

_Report? _readReport(Map<String, Object?> json, AutobahnReport kind) {
  final displayType = '${json['display_type']}';
  // A weight limit for trucks.
  if (displayType.startsWith('CLOSURE_LOAD')) return null;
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
        if (line is String && line.trim().isNotEmpty) line.trim(),
  ];
  // The events are a list, and the numbers in it are also in fields.
  final events = [
    for (final text in texts)
      if (text.startsWith('- ') && !text.contains(':')) text.substring(2),
  ];
  final congestion = switch (json['abnormalTrafficType']) {
    'STATIONARY_TRAFFIC' || 'QUEUING_TRAFFIC' => Congestion.severe,
    'SLOW_TRAFFIC' => Congestion.heavy,
    'HEAVY_TRAFFIC' => Congestion.moderate,
    _ => null,
  };
  final isClosed =
      json['isBlocked'] == 'true' || displayType.startsWith('CLOSURE');
  final times = _readTimes(texts);
  final startsAt = DateTime.tryParse('${json['startTimestamp']}');
  if (times.isEmpty && startsAt == null && json['future'] == true) return null;
  final title = '${json['title'] ?? ''}'.trim();
  return _Report(
    id: '${json['identifier']}',
    road: title.split(RegExp('[ ,|]')).first,
    type: switch (kind) {
      .roadworks => .construction,
      .closures => .roadClosure,
      .warnings when isClosed => .roadClosure,
      .warnings when congestion != null => .congestion,
      .warnings => _typeOf(events),
    },
    line: line,
    description: events.isEmpty ? null : events.join(', '),
    longDescription: [title, ...texts].join('\n'),
    times: times.isEmpty ? [(startsAt, null)] : times,
    isClosed: isClosed,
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
      ('sperr', .roadClosure),
      ('fahrstreifen', .laneRestriction),
      ('panne|defekt|liegengeblieben', .disabledVehicle),
      ('baustelle|bauarbeiten', .construction),
      ('nebel|glätte|glatt|schnee|eis|sturm|wind|regen|aquaplaning', .weather),
      (
        'gegenst|hindernis|tier|person|schäden|gefahr|falschfahrer|ölspur',
        .roadHazard,
      ),
    ]) {
      if (RegExp(words).hasMatch(text)) return type;
    }
  }
  return events.isEmpty ? .miscellaneous : null;
}

/// Reads when a message counts from its German text, as the fields only have
/// the start, and road works at night have several times.
List<(DateTime, DateTime)> _readTimes(List<String> texts) {
  const date = r'(\d\d)\.(\d\d)\.(\d\d)';
  const time = r'(\d\d):(\d\d)';
  final period = RegExp(
    '^$date (?:von )?$time bis (?:zum $date )?$time',
  );
  final single = RegExp('$date um $time');
  DateTime read(Match match, {required int date, required int time}) {
    int group(int i) => int.parse(match[i]!);
    return _germanTime(
      2000 + group(date + 2),
      group(date + 1),
      group(date),
      group(time),
      group(time + 1),
    );
  }

  final times = <(DateTime, DateTime)>[];
  DateTime? start;
  for (final text in texts) {
    if (period.firstMatch(text) case final match?) {
      times.add((
        read(match, date: 1, time: 4),
        read(match, date: match[6] == null ? 1 : 6, time: 9),
      ));
    } else if (single.firstMatch(text) case final match?) {
      final at = read(match, date: 1, time: 4);
      if (text.startsWith('Beginn:')) {
        start = at;
      } else if (text.startsWith('Ende:') && start != null) {
        times.add((start, at));
        start = null;
      }
    }
  }
  return times;
}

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
