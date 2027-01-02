import 'dart:math';

import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/incident.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/route_place.dart';
import 'package:navigation_engine/src/segment_annotation.dart';

/// Something about the traffic on a road, which doesn't belong to a route yet.
///
/// {@category Traffic and speed limits}
final class const TrafficReport({
  /// The part of the road, in the direction of the traffic. A single point
  /// counts for both directions.
  required final List<GeoPoint> line,

  /// What happens there, for example once for each night of road works. Their
  /// indexes are replaced with those of the route.
  final List<Incident> incidents = const [],

  /// How much traffic there is.
  final Congestion? congestion,

  /// How many seconds longer it takes to drive along the whole [line].
  final double delay = 0,

  /// Whether it only counts for a route along the whole [line], such as a
  /// closed exit, which also has a part of the road before it.
  final bool needsWholeLine = false,
});

/// Returns [route] with those [reports] that are on its way.
///
/// The lines can be from another map, some meters beside the route. Incidents
/// that the route already has are left out, together with their delay. Road
/// works that overlap at the same time become one incident.
///
/// {@category Traffic and speed limits}
NavigationRoute addTrafficReports(
  NavigationRoute route,
  Iterable<TrafficReport> reports,
) {
  final finder = RoutePartFinder(route);
  final ids = {for (final incident in route.incidents) incident.id};
  final parts = <({TrafficReport report, double start, double end})>[];
  for (final report in reports) {
    if (report.incidents.any((incident) => ids.contains(incident.id))) continue;
    if (finder.find(report.line) case (:final start, :final end)) {
      if (report.needsWholeLine &&
          end - start < 0.8 * RoutePartFinder.lengthOf(report.line)) {
        continue;
      }
      parts.add((report: report, start: start, end: end));
      ids.addAll([for (final incident in report.incidents) incident.id]);
    }
  }
  if (parts.isEmpty) return route;
  parts.sort((a, b) => a.start.compareTo(b.start));

  final segments = route.geometry.length - 1;
  final incidents = <({Incident incident, double start, double end})>[];
  final congestions = <int, Congestion>{};
  final delays = <int, double>{};
  for (final (:report, :start, :end) in parts) {
    for (final incident in report.incidents) {
      final i = incidents.lastIndexWhere(
        (other) => other.end >= start && _isSameSite(other.incident, incident),
      );
      if (i < 0) {
        incidents.add((incident: incident, start: start, end: end));
      } else {
        final other = incidents[i];
        incidents[i] = (
          incident: other.incident,
          start: other.start,
          end: max(other.end, end),
        );
      }
    }
    final first = route.segmentAt(start);
    final last = route.segmentAt(end);
    if (report.congestion case final congestion?) {
      for (var i = first; i <= last; i++) {
        final other = congestions[i];
        if (other == null || other.index < congestion.index) {
          congestions[i] = congestion;
        }
      }
    }
    final length = end - start;
    if (report.delay > 0 && length > 0) {
      // The user can drive along a part of the line only.
      final share = length / RoutePartFinder.lengthOf(report.line);
      final delay = report.delay * min(1, share);
      for (var i = first; i <= last; i++) {
        final from = max(start, route.distanceAt(i));
        final to = min(end, route.distanceAt(i + 1));
        if (to > from) {
          delays[i] = (delays[i] ?? 0) + delay * (to - from) / length;
        }
      }
    }
  }

  SegmentAnnotation annotationOf(int i) {
    final old =
        route.annotations.elementAtOrNull(i) ?? const SegmentAnnotation();
    final from = route.durationTo(route.distanceAt(i));
    final to = route.durationTo(route.distanceAt(i + 1));
    return old.copyWith(
      congestion: congestions[i],
      // The route only uses them if each segment has one.
      duration: delays.isEmpty ? null : to - from + (delays[i] ?? 0),
    );
  }

  return route.copyWith(
    incidents: [
      ...route.incidents,
      for (final (:incident, :start, :end) in incidents)
        incident.copyWith(
          startIndex: route.segmentAt(start),
          endIndex: min(route.segmentAt(end) + 1, segments),
        ),
    ],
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

/// Whether both are reports of the same road works, which can have one for
/// each of their parts.
bool _isSameSite(Incident a, Incident b) =>
    a.type == .construction &&
    b.type == .construction &&
    a.startsAt == b.startsAt &&
    a.endsAt == b.endsAt;
