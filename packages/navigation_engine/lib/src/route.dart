import 'dart:math';

import 'package:meta/meta.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/incident.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/osrm.dart';
import 'package:navigation_engine/src/route_section.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/segment_annotation.dart';
import 'package:navigation_engine/src/traffic_control.dart';

/// A route from the start to the destination.
///
/// Get one from a routing service with [parseOsrm], or create it yourself for a
/// service with another format.
///
/// {@category Routes}
final class NavigationRoute {
  /// Creates a route.
  ///
  /// Throws an [ArgumentError] if [steps] don't cover [geometry] without gaps.
  new({
    required this.geometry,
    required this.steps,
    this.waypoints = const [],
    this.annotations = const [],
    this.incidents = const [],
    this.trafficControls = const [],
    this.sections = const [],
    this.countries = const [],
  }) {
    if (geometry.length < 2) {
      throw ArgumentError.value(geometry, 'geometry', 'needs two points');
    }
    var end = 0;
    for (final step in steps) {
      if (step.startIndex != end || step.endIndex < end) {
        throw ArgumentError.value(steps, 'steps', 'must follow each other');
      }
      end = step.endIndex;
    }
    if (steps.isEmpty || end != geometry.length - 1) {
      throw ArgumentError.value(steps, 'steps', 'must cover the geometry');
    }
    if (annotations.isNotEmpty && annotations.length != geometry.length - 1) {
      throw ArgumentError.value(
        annotations,
        'annotations',
        'needs one for each segment',
      );
    }
    var last = 0;
    for (final Waypoint(:index) in waypoints) {
      if (index < last || index >= geometry.length) {
        throw ArgumentError.value(waypoints, 'waypoints', 'must be in order');
      }
      last = index;
    }
  }

  /// Reads the routes of an OSRM response, with the best route first.
  ///
  /// OSRM itself, Valhalla (with `"format": "osrm"`) and the `navigate` API of
  /// GraphHopper use this format. Ask the service for the steps, and for
  /// banner and voice instructions if it has them.
  ///
  /// [polylinePrecision] is the number of decimals in the encoded geometry, 6
  /// for `polyline6` and 5 for `polyline`.
  ///
  /// Pass the [points] of the request if the route only passes through some of
  /// them. OSRM doesn't tell which ones, so this is a guess otherwise.
  ///
  /// Throws a [RoutingException] if the response is an error of the service,
  /// and a [FormatException] if it is not valid.
  static List<NavigationRoute> parseOsrm(
    String response, {
    List<RoutePoint>? points,
    int polylinePrecision = 6,
  }) => readOsrmResponse(response, points, polylinePrecision);

  /// The same route with other data along it, for example with speed limits of
  /// another service.
  ///
  /// The time left comes from the durations of the [steps], and the durations
  /// of the [annotations] only tell how it spreads over a step.
  ///
  /// Throws an [ArgumentError] if the number of [annotations] is not the one of
  /// the segments, or if the [steps] don't cover the [geometry].
  NavigationRoute copyWith({
    List<RouteStep>? steps,
    List<SegmentAnnotation>? annotations,
    List<Incident>? incidents,
    List<TrafficControl>? trafficControls,
    List<RouteSection>? sections,
    List<RouteCountry>? countries,
  }) => NavigationRoute(
    geometry: geometry,
    steps: steps ?? this.steps,
    waypoints: waypoints,
    annotations: annotations ?? this.annotations,
    incidents: incidents ?? this.incidents,
    trafficControls: trafficControls ?? this.trafficControls,
    sections: sections ?? this.sections,
    countries: countries ?? this.countries,
  );

  /// Whether this is [other] with other data, such as after [copyWith]: the
  /// [geometry] is the same object.
  bool hasLineOf(NavigationRoute? other) =>
      identical(geometry, other?.geometry);

  /// The line of the route.
  final List<GeoPoint> geometry;

  /// The steps in order. The first one leaves the start.
  final List<RouteStep> steps;

  /// The points that the user wants to visit, with the start first and the
  /// destination last.
  final List<Waypoint> waypoints;

  /// Data for each segment of [geometry], such as the speed limit. Empty if the
  /// service sends none.
  final List<SegmentAnnotation> annotations;

  /// The traffic incidents.
  final List<Incident> incidents;

  /// The traffic lights and signs in any order, if they come with the route.
  /// For others, the controller has `requestTrafficControls`.
  final List<TrafficControl> trafficControls;

  /// The tunnels, toll roads, motorways, ferries and restricted roads in order,
  /// if the service sends them. Those of different types can overlap.
  final List<RouteSection> sections;

  /// The countries in order, if the service sends them. The first one is the
  /// country of the start.
  final List<RouteCountry> countries;

  /// The distance from the start to each point of [geometry].
  late final List<double> _distances = _sum(
    (i) => geometry[i].distanceTo(geometry[i + 1]),
  );

  /// The time from the start to each point of [geometry] in seconds.
  late final List<double> _durations = () {
    final seconds = List<double>.filled(geometry.length - 1, 0);
    for (final step in steps) {
      final length = distanceAt(step.endIndex) - distanceAt(step.startIndex);
      if (length == 0) continue;
      final annotated = <double>[
        for (var i = step.startIndex; i < step.endIndex; i++)
          ?annotations.elementAtOrNull(i)?.duration,
      ];
      final sum = annotated.fold<double>(0, (a, b) => a + b);
      final complete =
          annotated.length == step.endIndex - step.startIndex && sum > 0;
      for (var i = step.startIndex; i < step.endIndex; i++) {
        // The sum can differ from the step, which also has the time of turns.
        final share = complete
            ? annotated[i - step.startIndex] / sum
            : (distanceAt(i + 1) - distanceAt(i)) / length;
        seconds[i] = share * step.duration;
      }
    }
    return _sum((i) => seconds[i]);
  }();

  List<double> _sum(double Function(int segment) value) {
    final sums = List<double>.filled(geometry.length, 0);
    for (var i = 0; i + 1 < geometry.length; i++) {
      sums[i + 1] = sums[i] + value(i);
    }
    return sums;
  }

  /// The length in meters.
  double get distance => _distances.last;

  /// The estimated time in seconds.
  double get duration => _durations.last;

  /// The distance in meters from the start to the point [index] of [geometry].
  double distanceAt(int index) => _distances[index];

  /// The time in seconds that the first [distance] meters take.
  double durationTo(double distance) =>
      convert(distance, _distances, _durations);

  /// How far the user gets in [seconds], in meters.
  double distanceAfter(double seconds) =>
      convert(seconds, _durations, _distances);

  /// The value of [to] at the place where [from] has [value]. Both grow from
  /// point to point.
  @internal
  static double convert(double value, List<double> from, List<double> to) {
    final i = _segment(from, value);
    final length = from[i + 1] - from[i];
    final t = length == 0 ? 0.0 : ((value - from[i]) / length).clamp(0.0, 1.0);
    return to[i] + (to[i + 1] - to[i]) * t;
  }

  /// The index of the segment of [geometry] that is [distance] meters from the
  /// start.
  int segmentAt(double distance) => _segment(_distances, distance);

  /// The last segment that starts at or before [value].
  static int _segment(List<double> sums, double value) {
    var low = 0;
    var high = sums.length - 2;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (sums[middle] <= value) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low;
  }

  /// The point that is [distance] meters from the start.
  GeoPoint positionAt(double distance) {
    final i = segmentAt(distance);
    final length = _distances[i + 1] - _distances[i];
    if (length == 0) return geometry[i];
    final t = ((distance - _distances[i]) / length).clamp(0.0, 1.0);
    return geometry[i].lerp(geometry[i + 1], t);
  }

  /// The direction of the road in degrees, clockwise from north, [distance]
  /// meters from the start.
  ///
  /// It is the direction from 5 m behind to 15 m ahead, so that it turns
  /// smoothly in curves and doesn't follow every small corner of the line.
  double courseAt(double distance) {
    final at = distance.clamp(0.0, this.distance);
    final from = positionAt(at - 5);
    final to = positionAt(at + 15);
    // Both are at the same place in the middle of a U-turn.
    if (from.distanceTo(to) > 1) return from.courseTo(to);
    return positionAt(at).courseTo(to);
  }

  /// How many meters [position] is from the start of the route, such as for a
  /// [TrafficControl] of your own. Null if it is more than [maxDistance] meters
  /// beside the route.
  double? distanceOf(GeoPoint position, {double maxDistance = 20}) {
    final place = match(
      position,
      from: 0,
      to: distance,
      expected: 0,
      costPerMeter: 0,
    );
    return place.distanceToRoute > maxDistance ? null : place.distance;
  }

  /// Finds the place on the route that fits best to [position], out of the part
  /// between [from] and [to] meters.
  ///
  /// The distance from the route counts most. Where several parts are close,
  /// such as after a U-turn, the place has to fit to the direction of travel
  /// [course], and to be near [expected]: each meter away from it costs
  /// [costPerMeter] meters, and [maxCost] at most.
  @internal
  RouteMatch match(
    GeoPoint position, {
    required double from,
    required double to,
    required double expected,
    required double costPerMeter,
    double maxCost = double.infinity,
    double? course,
  }) {
    var best = const RouteMatch(distance: 0, distanceToRoute: double.infinity);
    var bestCost = double.infinity;
    final radians = (course ?? 0) * pi / 180;
    final (east, north) = (sin(radians), cos(radians));
    var (endX, endY) = (double.nan, double.nan);
    for (var i = segmentAt(from); i + 1 < geometry.length; i++) {
      if (_distances[i] > to) break;
      final (x, y) = endX.isNaN ? position.offsetTo(geometry[i]) : (endX, endY);
      (endX, endY) = position.offsetTo(geometry[i + 1]);
      final dx = endX - x;
      final dy = endY - y;
      final square = dx * dx + dy * dy;
      final start = _distances[i];
      final length = _distances[i + 1] - start;
      // Only the part of the segment that is allowed.
      final first = length == 0 ? 0.0 : max<double>(0, (from - start) / length);
      final last = length == 0 ? 0.0 : min<double>(1, (to - start) / length);
      final nearest = square == 0 ? 0.0 : -(x * dx + y * dy) / square;
      final t = max(first, min(last, nearest));
      final away = sqrt(pow(x + dx * t, 2) + pow(y + dy * t, 2));
      if (away >= bestCost) continue;
      final at = start + length * t;
      var cost = away + min(maxCost, (at - expected).abs() * costPerMeter);
      if (course != null && square > 0) {
        // Nothing for the same direction, and 30 m for the opposite one.
        cost += 15 * (1 - (east * dx + north * dy) / sqrt(square));
      }
      if (cost < bestCost) {
        bestCost = cost;
        best = RouteMatch(distance: at, distanceToRoute: away);
      }
    }
    return best;
  }
}

/// A place on a route, see [NavigationRoute.match].
@internal
final class const RouteMatch({
  /// The distance from the start of the route in meters.
  required final double distance,

  /// The distance between the location and the route in meters.
  required final double distanceToRoute,
});

/// A maneuver, such as a turn, and the way to the next one.
///
/// {@category Routes}
final class const RouteStep({
  /// The index of the point of the route where the step starts, which is the
  /// place of the maneuver.
  required final int startIndex,

  /// The index of the point where the step ends and the next one starts.
  required final int endIndex,

  /// The estimated time in seconds.
  required final double duration,

  /// The written description of the maneuver. OSRM itself sends none.
  final String? instruction,

  /// What kind of maneuver it is.
  final ManeuverType? maneuverType,

  /// The direction of the maneuver.
  final ManeuverModifier? maneuverModifier,

  /// Which exit of a roundabout to take, counted from 1.
  final int? roundaboutExit,

  /// The name of the road, or its number if it has no name.
  final String? roadName,

  /// The number of the road, such as `A 3; E 35`.
  final String? roadNumber,

  /// The names or numbers of the exits.
  final List<String> exits = const [],

  /// The side that traffic drives on.
  final DrivingSide? drivingSide,

  /// What to show along the step, in order. It is about the maneuver at the end
  /// of the step.
  final List<VisualInstruction> visualInstructions = const [],

  /// What to say along the step, in order. It is about the maneuver at the end
  /// of the step.
  final List<SpokenInstruction> spokenInstructions = const [],
}) {
  /// The same step with another [duration], for example because of the traffic.
  RouteStep copyWith({required double duration}) => RouteStep(
    startIndex: startIndex,
    endIndex: endIndex,
    duration: duration,
    instruction: instruction,
    maneuverType: maneuverType,
    maneuverModifier: maneuverModifier,
    roundaboutExit: roundaboutExit,
    roadName: roadName,
    roadNumber: roadNumber,
    exits: exits,
    drivingSide: drivingSide,
    visualInstructions: visualInstructions,
    spokenInstructions: spokenInstructions,
  );
}

/// A place that a route goes to, for a request to a routing service.
///
/// {@category Routes}
class const RoutePoint({
  /// Where the place is.
  required final GeoPoint position,

  /// Whether the user stops here. Otherwise, the route only passes through.
  final bool isStop = true,
});

/// A place that the user wants to visit on a route.
///
/// {@category Routes}
final class const Waypoint({
  required super.position,

  /// The index of the point of the route that is closest to the waypoint.
  required final int index,

  super.isStop,

  /// The name of the road.
  final String? name,
}) extends RoutePoint;

/// Which side of the road traffic drives on.
///
/// {@category Routes}
enum DrivingSide {
  /// Left-hand traffic. Roundabouts go clockwise.
  left,

  /// Right-hand traffic. Roundabouts go counterclockwise.
  right,
}

/// For services that only take a part of a long route at once.
@internal
extension RouteParts on NavigationRoute {
  /// The first and the last index of parts that have at most [maxDistance]
  /// meters, or only one segment. Each starts where the one before ends.
  Iterable<(int, int)> partsOf(double maxDistance) sync* {
    final last = geometry.length - 1;
    for (var start = 0, end = 0; start < last; start = end) {
      end = start + 1;
      while (end < last &&
          distanceAt(end + 1) - distanceAt(start) <= maxDistance) {
        end++;
      }
      yield (start, end);
    }
  }
}
