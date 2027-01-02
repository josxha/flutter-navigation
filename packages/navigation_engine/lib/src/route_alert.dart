import 'dart:math';

import 'package:clock/clock.dart';
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/incident.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/segment_annotation.dart';

/// Something ahead on the route that the user should know about.
///
/// {@category Traffic and speed limits}
@immutable
sealed class const RouteAlert({
  /// Where it starts, in meters from the start of the route.
  required final double distance,

  /// Where it ends, in meters from the start of the route.
  required final double endDistance,
}) {
  /// The traffic jams and incidents of [route], with the next one first.
  static List<RouteAlert> of(NavigationRoute route) {
    final traffic = trafficOf(route);
    return [
      ...traffic,
      for (final alert in incidentsOf(route))
        // The traffic already says it.
        if (alert.incident.type != .congestion ||
            !traffic.any((other) => other._overlaps(alert)))
          alert,
    ]..sort((a, b) => a.distance.compareTo(b.distance));
  }

  /// The parts of [route] with [minCongestion] or more, from [minLength] meters
  /// on. Parts that are less than [maxGap] meters apart are one.
  static List<TrafficAlert> trafficOf(
    NavigationRoute route, {
    Congestion minCongestion = .heavy,
    double minLength = 100,
    double maxGap = 200,
  }) {
    final alerts = <TrafficAlert>[];
    for (final (i, annotation) in route.annotations.indexed) {
      final congestion = annotation.congestion;
      if (congestion == null || congestion.index < minCongestion.index) {
        continue;
      }
      final distance = route.distanceAt(i);
      final endDistance = route.distanceAt(i + 1);
      final last = alerts.lastOrNull;
      if (last != null && distance - last.endDistance < maxGap) {
        alerts.last = TrafficAlert(
          distance: last.distance,
          endDistance: endDistance,
          congestion:
              Congestion.values[max(last.congestion.index, congestion.index)],
        );
      } else {
        alerts.add(
          TrafficAlert(
            distance: distance,
            endDistance: endDistance,
            congestion: congestion,
          ),
        );
      }
    }
    return [
      for (final alert in alerts)
        if (alert.endDistance - alert.distance >= minLength) alert,
    ];
  }

  /// The incidents of [route] that matter to a driver.
  static List<IncidentAlert> incidentsOf(NavigationRoute route) => [
    for (final incident in route.incidents)
      if (incident.type != .massTransit && incident.type != .otherNews)
        IncidentAlert(
          distance: route.distanceAt(incident.startIndex),
          endDistance: route.distanceAt(
            max(incident.startIndex, incident.endIndex ?? 0),
          ),
          incident: incident,
        ),
  ];

  bool _overlaps(RouteAlert other) =>
      distance <= other.endDistance && other.distance <= endDistance;

  /// Whether [other] is a newer version of this one.
  bool _isSame(RouteAlert other);
}

/// Much traffic ahead.
///
/// {@category Traffic and speed limits}
final class const TrafficAlert({
  required super.distance,
  required super.endDistance,

  /// How much traffic there is in the worst place.
  required final Congestion congestion,
}) extends RouteAlert {
  @override
  bool _isSame(RouteAlert other) => other is TrafficAlert && _overlaps(other);
}

/// An incident ahead, such as an accident.
///
/// {@category Traffic and speed limits}
final class const IncidentAlert({
  required super.distance,
  required super.endDistance,

  /// What happened.
  required final Incident incident,
}) extends RouteAlert {
  @override
  bool _isSame(RouteAlert other) =>
      other is IncidentAlert && other.incident.id == incident.id;
}

/// Anything else, from your own data.
///
/// {@category Traffic and speed limits}
final class const CustomAlert({
  required super.distance,

  /// What the widgets show.
  required final String text,
  double? endDistance,
}) extends RouteAlert {
  this : super(endDistance: endDistance ?? distance);

  @override
  bool _isSame(RouteAlert other) =>
      other is CustomAlert && other.text == text && _overlaps(other);
}

/// The alerts of a trip, and which of them the user already knows.
class RouteAlerts {
  NavigationRoute? _route;
  List<RouteAlert> _alerts = const [];
  List<RouteAlert> _known = [];

  /// Forgets everything, as the trip is over.
  void clear() {
    _route = null;
    _alerts = const [];
    _known = [];
  }

  /// Changes to the [alerts] of [route], which is another one or has new data.
  /// The user still knows those that are at the same place.
  void update(NavigationRoute route, List<RouteAlert> alerts) {
    if (_route case final previous? when !route.hasLineOf(previous)) {
      _known = [
        for (final alert in _known) ?_moveTo(alert, from: previous, to: route),
      ];
    }
    _route = route;
    _alerts = [...alerts]..sort((a, b) => a.distance.compareTo(b.distance));
    // Compare the next version with this one, as a traffic jam can move.
    _known = [
      for (final known in _known)
        ...switch (_alerts.where(known._isSame).toList()) {
          [] => [known],
          final newer => newer,
        },
    ];
  }

  /// Finds [alert] on another route. Null if it isn't there.
  static RouteAlert? _moveTo(
    RouteAlert alert, {
    required NavigationRoute from,
    required NavigationRoute to,
  }) {
    // An incident is known by its id.
    if (alert is IncidentAlert) return alert;
    final start = to.distanceOf(from.positionAt(alert.distance));
    final end = to.distanceOf(from.positionAt(alert.endDistance));
    // The new route can join or leave the road within it. One place is enough
    // to find it again.
    final distance = start ?? end;
    if (distance == null) return null;
    final endDistance = max(distance, end ?? distance);
    return switch (alert) {
      TrafficAlert(:final congestion) => TrafficAlert(
        distance: distance,
        endDistance: endDistance,
        congestion: congestion,
      ),
      CustomAlert(:final text) => CustomAlert(
        distance: distance,
        endDistance: endDistance,
        text: text,
      ),
      IncidentAlert() => alert,
    };
  }

  /// Those that don't end before [distance]. Incidents that are over, or start
  /// after the user has passed them, are left out.
  List<RouteAlert> from(double distance) => [
    for (final alert in _alerts)
      if (alert.endDistance >= distance && _isCurrent(alert, distance)) alert,
  ];

  bool _isCurrent(RouteAlert alert, double distance) {
    if (alert is! IncidentAlert) return true;
    final Incident(:startsAt, :endsAt) = alert.incident;
    final now = clock.now();
    if (endsAt != null && endsAt.isBefore(now)) return false;
    if (startsAt == null || !startsAt.isAfter(now)) return true;
    final route = _route!;
    final seconds =
        route.durationTo(alert.endDistance) - route.durationTo(distance);
    return !startsAt.isAfter(now.add(Duration(seconds: seconds.round())));
  }

  /// The one to show at [distance]: the next one that starts within [reach]
  /// meters, or the last one that the user is in.
  RouteAlert? currentAt(double distance, double reach) {
    RouteAlert? current;
    for (final alert in from(distance)) {
      if (alert.distance > distance + reach) break;
      current = alert;
      if (alert.distance > distance) break;
    }
    return current;
  }

  /// Returns those that start within [reach] meters from [distance] for the
  /// first time.
  List<RouteAlert> announce(double distance, double reach) {
    final news = [
      for (final alert in from(distance))
        if (alert.distance <= distance + reach &&
            !_known.any((known) => known._isSame(alert)))
          alert,
    ];
    _known.addAll(news);
    return news;
  }
}
