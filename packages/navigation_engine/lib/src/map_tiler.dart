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
          endIndex: start + (step['endIndex']! as num).toInt(),
          next: legSteps.elementAtOrNull(i + 1),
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

RouteStep _readStep(
  _Json json, {
  required int startIndex,
  required int endIndex,
  required _Json? next,
  required bool isFirst,
}) {
  final maneuver = json['maneuver'] as _Json? ?? const {};
  final (type, modifier) = _readType(maneuver['type']);
  final duration = (json['time']! as num).toDouble();
  final instruction = maneuver['instruction'] as String?;
  return RouteStep(
    startIndex: startIndex,
    endIndex: endIndex,
    duration: duration,
    instruction: instruction,
    maneuverType: type,
    maneuverModifier: modifier,
    roundaboutExit: (maneuver['exitNumber'] as num?)?.toInt(),
    roadName: json['streetName'] as String?,
    visualInstructions: [
      if (next != null)
        VisualInstruction(
          primary: _readContent(next),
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
      if (next?['maneuver']
          case {
            'instruction': final String text,
            'type': final Object? type,
          }
          when text.isNotEmpty)
        SpokenInstruction(
          text: text,
          distanceBeforeManeuver: type == 'destination'
              ? _arrivalDistance
              : _speakingDistance((json['length']! as num) * 1000, duration),
        ),
    ],
  );
}

/// How far before the destination to say that the user is there.
const _arrivalDistance = 40.0;

/// Eight seconds before the maneuver, at the average speed of the step.
double _speakingDistance(double distance, double seconds) =>
    seconds > 0 ? (distance / seconds * 8).clamp(30, 300) : 30;

InstructionContent _readContent(_Json step) {
  final maneuver = step['maneuver'] as _Json? ?? const {};
  final (type, modifier) = _readType(maneuver['type']);
  return InstructionContent(
    text:
        maneuver['instruction'] as String? ??
        step['streetName'] as String? ??
        '',
    maneuverType: type,
    maneuverModifier: modifier,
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
  'leftUTurn' || 'rightUTurn' => (.turn, .uTurn),
  'roundaboutEnter' => (.roundabout, null),
  'roundaboutExit' => (.exitRoundabout, null),
  'start' => (.depart, null),
  'destination' => (.arrive, null),
  _ => (null, null),
};
