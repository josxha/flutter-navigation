import 'dart:math';

import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/route_alternative.dart';
import 'package:navigation_engine/src/segment_annotation.dart';

/// Gives [current] the times, the traffic and the incidents of [latest], for a
/// user who has done [distance] meters of it.
///
/// [latest] is a newer answer for the same way. It starts at the place of the
/// user, and its line can have other points. Without traffic in it, [current]
/// stays as it is, as its traffic can be from another source.
NavigationRoute updateRouteData(
  NavigationRoute current,
  NavigationRoute latest, {
  required double distance,
}) {
  if (latest.annotations.every((segment) => segment.congestion == null)) {
    return current;
  }
  final left = current.distance - distance;
  final start = RouteAlternative.findPlace(
    current,
    latest,
    distance: distance,
  ).distance;
  final latestLeft = latest.distance - start;
  if (left <= 0 || latestLeft <= 0) return current;

  double toLatest(double at) => start + (at - distance) * latestLeft / left;
  double fromLatest(double at) => distance + (at - start) * left / latestLeft;
  double timeBetween(double from, double to) =>
      latest.durationTo(toLatest(to)) - latest.durationTo(toLatest(from));

  final annotations = <SegmentAnnotation>[];
  for (var i = 0; i + 1 < current.geometry.length; i++) {
    final from = current.distanceAt(i);
    final to = current.distanceAt(i + 1);
    final old =
        current.annotations.elementAtOrNull(i) ?? const SegmentAnnotation();
    if (to <= distance) {
      annotations.add(
        old.copyWith(
          duration: current.durationTo(to) - current.durationTo(from),
        ),
      );
      continue;
    }
    final ahead = max(from, distance);
    final update = latest.annotations.elementAtOrNull(
      latest.segmentAt(toLatest((ahead + to) / 2)),
    );
    annotations.add(
      SegmentAnnotation(
        speedLimit: update?.speedLimit ?? old.speedLimit,
        congestion: update?.congestion,
        speed: update?.speed ?? old.speed,
        distance: old.distance,
        // The time left has to be right, so the part behind the user gets the
        // same speed.
        duration: to == ahead
            ? 0
            : timeBetween(ahead, to) * (to - from) / (to - ahead),
        extras: {...old.extras, ...?update?.extras},
      ),
    );
  }

  int pointAt(int index) {
    final at = fromLatest(latest.distanceAt(index));
    final segment = current.segmentAt(at);
    final isNext =
        at - current.distanceAt(segment) > current.distanceAt(segment + 1) - at;
    return isNext ? segment + 1 : segment;
  }

  return current.copyWith(
    annotations: annotations,
    steps: [
      for (final step in current.steps)
        step.copyWith(
          duration: annotations
              .getRange(step.startIndex, step.endIndex)
              .fold<double>(0, (sum, segment) => sum + segment.duration!),
        ),
    ],
    incidents: [
      for (final incident in latest.incidents)
        incident.copyWith(
          startIndex: pointAt(incident.startIndex),
          endIndex: switch (incident.endIndex) {
            final end? => pointAt(end),
            null => null,
          },
        ),
    ],
  );
}
