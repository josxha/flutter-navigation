import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/osrm.dart';
import 'package:navigation_engine/src/route.dart';

typedef _Json = Map<String, Object?>;

/// Reads the routes over [points] from a response of the Directions API of
/// MapTiler, with the line as a list of coordinates.
@internal
List<NavigationRoute> readMapTilerResponse(
  String response,
  List<RoutePoint> points,
) {
  try {
    final json = jsonDecode(response) as _Json;
    return [
      _readRoute(json['route']! as _Json, points),
      for (final route in json['alternates'] as List? ?? const <Object?>[])
        _readRoute(route! as _Json, points),
    ];
    // Wrong types and missing values.
    // ignore: avoid_catching_errors
  } on Error catch (error) {
    throw FormatException('Not a valid MapTiler response: $error');
  }
}

NavigationRoute _readRoute(_Json json, List<RoutePoint> points) {
  final geometry = <GeoPoint>[];
  final steps = <RouteStep>[];
  final legEnds = <int>[0];

  for (final leg in (json['legs']! as List).cast<_Json>()) {
    final line = [
      for (final point in (leg['geometry']! as List).cast<List<Object?>>())
        GeoPoint(
          lat: (point[1]! as num).toDouble(),
          lon: (point[0]! as num).toDouble(),
        ),
    ];
    // A leg starts with the last point of the one before.
    final isConnected = geometry.lastOrNull == line.first;
    final start = isConnected ? geometry.length - 1 : geometry.length;
    geometry.addAll(isConnected ? line.skip(1) : line);
    final legSteps = (leg['steps']! as List).cast<_Json>();
    for (final (i, step) in legSteps.indexed) {
      steps.add(
        _readStep(
          step,
          startIndex: steps.lastOrNull?.endIndex ?? 0,
          endIndex: start + _indexOf(step),
          next: legSteps.elementAtOrNull(i + 1),
          geometry: geometry,
          nextEndIndex: switch (legSteps.elementAtOrNull(i + 1)) {
            null => null,
            final next => start + _indexOf(next),
          },
          isFirst: steps.isEmpty,
        ),
      );
    }
    legEnds.add(geometry.length - 1);
  }

  return NavigationRoute(
    geometry: geometry,
    steps: steps,
    waypoints: placeWaypoints(
      [for (final point in points) (position: point.position, name: null)],
      points,
      geometry: geometry,
      legEnds: legEnds,
    ),
  );
}

int _indexOf(_Json step) => (step['endIndex']! as num).toInt();

RouteStep _readStep(
  _Json json, {
  required int startIndex,
  required int endIndex,
  required _Json? next,
  required int? nextEndIndex,
  required List<GeoPoint> geometry,
  required bool isFirst,
}) {
  final maneuver = json['maneuver'] as _Json? ?? const {};
  final (type, modifier) = _readType(maneuver['type']);
  final duration = (json['time']! as num).toDouble();
  final instruction = maneuver['instruction'] as String?;
  final nextManeuver = next?['maneuver'] as _Json? ?? const {};
  final (nextType, nextModifier) = _readType(nextManeuver['type']);
  final nextInstruction = nextManeuver['instruction'] as String?;
  final roundabout = nextType == .roundabout && nextEndIndex != null
      ? _readRoundabout(geometry, endIndex, nextEndIndex)
      : null;
  return RouteStep(
    startIndex: startIndex,
    endIndex: endIndex,
    duration: duration,
    instruction: instruction,
    maneuverType: type,
    maneuverModifier: modifier,
    roundaboutExit: (maneuver['exitNumber'] as num?)?.toInt(),
    roadName: json['streetName'] as String?,
    drivingSide: roundabout?.side,
    visualInstructions: [
      if (next != null)
        VisualInstruction(
          primary: InstructionContent(
            text: nextInstruction ?? next['streetName'] as String? ?? '',
            maneuverType: nextType,
            maneuverModifier: nextModifier,
            roundaboutDegrees: roundabout?.degrees,
          ),
          distanceBeforeManeuver: double.infinity,
        ),
    ],
    spokenInstructions: [
      // No maneuver comes before the start.
      if (isFirst && instruction != null && instruction.isNotEmpty)
        SpokenInstruction(
          text: instruction,
          distanceBeforeManeuver: double.infinity,
        ),
      if (nextInstruction != null && nextInstruction.isNotEmpty)
        SpokenInstruction(
          text: nextInstruction,
          distanceBeforeManeuver: nextType == .arrive
              ? _arrivalDistance
              : _speakingDistance(geometry, startIndex, endIndex, duration),
        ),
    ],
  );
}

/// How far before the destination to say that the user is there. If the trip
/// ends before that, the engine says it then.
const _arrivalDistance = 40.0;

/// How far before the maneuver to speak, at the average speed of a step that
/// takes some [seconds].
double _speakingDistance(
  List<GeoPoint> geometry,
  int start,
  int end,
  double seconds,
) {
  var distance = 0.0;
  for (var i = start; i < end; i++) {
    distance += geometry[i].distanceTo(geometry[i + 1]);
  }
  final speed = seconds > 0 ? distance / seconds : 0.0;
  // 7 seconds on foot, 10 in a city and 14 on a highway, which needs more time
  // to change the lane.
  return (speed * (6.5 + speed / 4)).clamp(30, 500);
}

/// How the line goes around the roundabout between the points [start] and
/// [end]. Null if it has no direction before or after it.
({double degrees, DrivingSide side})? _readRoundabout(
  List<GeoPoint> geometry,
  int start,
  int end,
) {
  if (start == 0 || end + 1 >= geometry.length) return null;
  final before = geometry[start - 1].courseTo(geometry[start]);
  final after = geometry[end].courseTo(geometry[end + 1]);
  // Left-hand traffic goes around clockwise.
  var turned = 0.0;
  for (var i = start + 1; i < end; i++) {
    final from = geometry[i - 1].courseTo(geometry[i]);
    final to = geometry[i].courseTo(geometry[i + 1]);
    turned += (to - from + 540) % 360 - 180;
  }
  final isLeft = turned > 0;
  return (
    degrees: (isLeft ? 180 + after - before : 180 - after + before) % 360,
    side: isLeft ? .left : .right,
  );
}

(ManeuverType?, ManeuverModifier?) _readType(Object? name) => switch (name) {
  'continue' => (.continue_, .straight),
  'slightLeftTurn' => (.turn, .slightLeft),
  'slightRightTurn' => (.turn, .slightRight),
  'leftTurn' => (.turn, .left),
  'rightTurn' => (.turn, .right),
  'sharpLeftTurn' => (.turn, .sharpLeft),
  'sharpRightTurn' => (.turn, .sharpRight),
  // The icon always shows the side that is usual for the traffic.
  'leftUTurn' || 'rightUTurn' => (.turn, .uTurn),
  'roundaboutEnter' => (.roundabout, null),
  // No icon of a roundabout, as the direction is not known.
  'roundaboutExit' => (null, null),
  'start' => (.depart, null),
  'destination' => (.arrive, null),
  _ => (null, null),
};
