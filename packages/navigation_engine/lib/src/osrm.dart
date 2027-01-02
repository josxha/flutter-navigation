// Ported from Ferrostar, Copyright (c) 2023, Stadia Maps, Inc. See LICENSE.

import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/incident.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/stop_order_service.dart';
import 'package:navigation_engine/src/segment_annotation.dart';
import 'package:navigation_engine/src/traffic_control.dart';

typedef _Json = Map<String, Object?>;

/// What a request for a route has in common, also with other services of OSRM.
@internal
const osrmRouteParameters = {
  'steps': 'true',
  'overview': 'false',
  'geometries': 'polyline6',
  'annotations': 'duration',
};

/// Creates a request to [url] of OSRM, with [points] at the end of the path.
@internal
http.Request createOsrmRequest(
  Uri url,
  List<GeoPoint> points,
  Map<String, String> parameters,
) => http.Request(
  'GET',
  url.replace(
    pathSegments: [
      ...url.pathSegments.where((segment) => segment.isNotEmpty),
      [for (final point in points) '${point.lon},${point.lat}'].join(';'),
    ],
    queryParameters: switch ({...url.queryParameters, ...parameters}) {
      final all when all.isNotEmpty => all,
      _ => null,
    },
  ),
);

/// Reads the routes of an OSRM response.
@internal
List<NavigationRoute> readOsrmResponse(
  String response,
  List<RoutePoint>? points,
  int precision,
) => _readResponse(
  response,
  (json) => [
    for (final route in json.objects('routes'))
      _readRoute(route, json.objects('waypoints'), points, precision),
  ],
);

/// Reads a route at [key] over [count] stops, which the service has ordered.
/// The waypoints are in the order of the request.
@internal
OrderedRoute readOsrmTrip(String response, String key, int count) =>
    _readResponse(response, (json) {
      final waypoints = json.objects('waypoints');
      final places = [
        for (final waypoint in waypoints)
          (waypoint['waypoint_index']! as num).toInt(),
      ];
      final order = [for (var i = 0; i < count; i++) places.indexOf(i)];
      final trips = json.objects(key);
      if (trips.isEmpty) {
        throw const RoutingException(
          'The service returned no route',
          'NoRoute',
        );
      }
      if (trips.length > 1 || places.length != count || order.contains(-1)) {
        throw const FormatException('The route does not have all stops');
      }
      return OrderedRoute(
        route: _readRoute(
          trips.single,
          [for (final i in order) waypoints[i]],
          null,
          6,
        ),
        order: List.unmodifiable(order),
      );
    });

/// Reads the routes along a track, each from its first to its last location.
@internal
List<NavigationRoute> readOsrmMatchings(String response) =>
    _readResponse(response, (json) {
      final tracepoints = (json['tracepoints']! as List).cast<_Json?>();
      final routes = <NavigationRoute>[];
      for (final (i, matching) in json.objects('matchings').indexed) {
        final places = [
          for (final place in tracepoints)
            if (place?['matchings_index'] == i) place!,
        ];
        final joined = _joinLegs(matching);
        // The user stood all the time.
        if (_isPoint(joined)) continue;
        routes.add(_readRoute(joined, [places.first, places.last], null, 6));
      }
      return List.unmodifiable(routes);
    });

/// Reads the places on roads from a response.
@internal
List<({GeoPoint position, String? name})> readOsrmWaypoints(String response) =>
    _readResponse(
      response,
      (json) => [
        for (final waypoint in json.objects('waypoints'))
          (
            position: _readPosition(waypoint['location']! as List),
            name: waypoint.text('name'),
          ),
      ],
    );

bool _isPoint(_Json matching) {
  final points = {
    for (final leg in matching.objects('legs'))
      for (final step in leg.objects('steps'))
        ...decodePolyline(step['geometry']! as String, 6),
  };
  return points.length < 2;
}

/// Makes one leg of all legs of [matching]. OSRM has one between each two
/// locations of a track, as if the user stopped at all of them.
_Json _joinLegs(_Json matching) {
  final legs = matching.objects('legs');
  if (legs.length < 2) return matching;
  final steps = <_Json>[];
  final durations = <Object?>[];
  for (final (i, leg) in legs.indexed) {
    final legSteps = leg.objects('steps');
    for (final (j, step) in legSteps.indexed) {
      // The arrival at a location on the way.
      if (j == legSteps.length - 1 && i < legs.length - 1) continue;
      final previous = steps.lastOrNull;
      if (j > 0 || previous == null) {
        steps.add(step);
      } else if (previous['name'] == step['name'] &&
          previous['ref'] == step['ref']) {
        steps.last = _joinSteps(previous, step);
      } else {
        steps.add({
          ...step,
          'maneuver': {
            ...step['maneuver']! as _Json,
            'type': 'new name',
            'modifier': 'straight',
          },
        });
      }
    }
    if (leg['annotation'] case {'duration': final List<Object?> values}) {
      durations.addAll(values);
    }
  }
  return {
    'legs': [
      <String, Object?>{
        'steps': steps,
        'annotation': <String, Object?>{'duration': durations},
      },
    ],
  };
}

_Json _joinSteps(_Json first, _Json second) {
  num sumOf(String key) => (first[key]! as num) + (second[key]! as num);
  List<GeoPoint> lineOf(_Json step) =>
      decodePolyline(step['geometry']! as String, 6);
  final line = lineOf(first);
  final next = lineOf(second);
  return {
    ...first,
    'distance': sumOf('distance'),
    'duration': sumOf('duration'),
    'geometry': encodePolyline([
      ...line,
      ...line.lastOrNull == next.firstOrNull ? next.skip(1) : next,
    ]),
    'intersections': [
      ...first.objects('intersections'),
      // The first one is the place of the location.
      ...second.objects('intersections').skip(1),
    ],
  };
}

T _readResponse<T>(String response, T Function(_Json json) read) {
  final json = jsonDecode(response);
  if (json is! _Json) throw const FormatException('Not an OSRM response');
  switch (json['code']) {
    case 'Ok':
      break;
    case final String code:
      throw RoutingException(json.text('message') ?? code, code);
    case _:
      throw const FormatException('Not an OSRM response');
  }
  try {
    return read(json);
    // Wrong types and missing values.
    // ignore: avoid_catching_errors
  } on Error catch (error) {
    throw FormatException('Not a valid OSRM response: $error');
  }
}

NavigationRoute _readRoute(
  _Json json,
  List<_Json> waypoints,
  List<RoutePoint>? points,
  int precision,
) {
  final geometry = <GeoPoint>[];
  final steps = <RouteStep>[];
  final annotations = <SegmentAnnotation>[];
  var isAnnotated = false;
  final incidents = <Incident>[];
  final controls = <(TrafficControlType, int)>[];
  // The places of the waypoints. Those without a leg of their own are in
  // `via_waypoints`.
  final stops = <int>[0];
  final vias = <int, int>{};

  for (final leg in json.objects('legs')) {
    final legStart = max(0, geometry.length - 1);
    final legAnnotations = switch (leg['annotation']) {
      final _Json json => _readAnnotations(json),
      _ => const <SegmentAnnotation>[],
    };
    if (legAnnotations.isNotEmpty) isAnnotated = true;
    var legSegment = 0;
    final legSteps = leg.objects('steps');
    for (final (i, step) in legSteps.indexed) {
      final line = decodePolyline(step['geometry']! as String, precision);
      final start = max(0, geometry.length - 1);
      for (final (i, point) in line.indexed) {
        if (i == 0 && geometry.lastOrNull == point) continue;
        geometry.add(point);
        if (geometry.length == 1) continue;
        annotations.add(
          // The first point only adds a segment if the service left a gap.
          (i == 0 ? null : legAnnotations.elementAtOrNull(legSegment++)) ??
              const SegmentAnnotation(),
        );
      }
      steps.add(
        _readStep(
          step,
          start,
          geometry.length - 1,
          next: legSteps.elementAtOrNull(i + 1),
          afterNext: legSteps.elementAtOrNull(i + 2),
        ),
      );
    }
    for (final (i, step) in legSteps.indexed) {
      final RouteStep(:startIndex, :endIndex) =
          steps[steps.length - legSteps.length + i];
      for (final intersection in step.objects('intersections')) {
        final types = [
          for (final MapEntry(:key, :value) in _trafficControls.entries)
            if (intersection[key] == true) value,
        ];
        if (types.isEmpty) continue;
        final position = _readPosition(intersection['location']! as List);
        var nearest = startIndex;
        for (var point = startIndex; point <= endIndex; point++) {
          if (geometry[point].distanceTo(position) <
              geometry[nearest].distanceTo(position)) {
            nearest = point;
          }
        }
        for (final type in types) {
          controls.add((type, nearest));
        }
      }
    }
    final last = geometry.length - 1;
    for (final via in leg.objects('via_waypoints')) {
      vias[(via['waypoint_index']! as num).toInt()] = min(
        last,
        legStart + (via['geometry_index']! as num).toInt(),
      );
    }
    for (final incident in leg.objects('incidents')) {
      incidents.add(_readIncident(incident, legStart, last));
    }
    stops.add(last);
  }

  return NavigationRoute(
    geometry: geometry,
    steps: steps,
    annotations: isAnnotated ? annotations : const [],
    incidents: incidents,
    trafficControls: _placeControls(controls, geometry),
    waypoints: placeWaypoints(
      [
        for (final waypoint in waypoints)
          (
            position: _readPosition(waypoint['location']! as List),
            name: waypoint.text('name'),
          ),
      ],
      points,
      geometry: geometry,
      legEnds: stops,
      vias: vias,
    ),
  );
}

/// The names of the traffic controls at an intersection, in the responses of
/// services that send them.
const Map<String, TrafficControlType> _trafficControls = {
  'traffic_signal': .trafficLight,
  'stop_sign': .stop,
  'yield_sign': .giveWay,
  'railway_crossing': .railwayCrossing,
};

/// Changes the points of [controls] to distances from the start.
List<TrafficControl> _placeControls(
  List<(TrafficControlType, int)> controls,
  List<GeoPoint> geometry,
) {
  final placed = <TrafficControl>[];
  var distance = 0.0;
  var index = 0;
  for (final (type, end) in controls) {
    for (; index < end; index++) {
      distance += geometry[index].distanceTo(geometry[index + 1]);
    }
    placed.add(.new(type: type, distance: distance));
  }
  return placed;
}

/// Finds the place of each of the [waypoints] on the line. [legEnds] are the
/// places of those with a leg, and [vias] those that the service tells for
/// others. The [points] are those of the request.
@internal
List<Waypoint> placeWaypoints(
  List<({GeoPoint position, String? name})> waypoints,
  List<RoutePoint>? points, {
  required List<GeoPoint> geometry,
  required List<int> legEnds,
  Map<int, int> vias = const {},
}) {
  final requested = points?.length == waypoints.length ? points : null;
  final hasAllLegs = legEnds.length == waypoints.length;
  final last = waypoints.length - 1;
  // OSRM doesn't tell which waypoints are without a leg, nor where they are.
  var unknown = waypoints.length - legEnds.length - vias.length;
  var leg = 0;
  var index = 0;

  bool hasLeg(int i, GeoPoint position) {
    if (i == 0 || i == last || hasAllLegs) return true;
    if (vias.containsKey(i)) return false;
    if (requested != null) return requested[i].isStop;
    if (unknown == 0) return true;
    final isLeft = leg < legEnds.length - 1;
    if (isLeft && geometry[legEnds[leg]].distanceTo(position) < _samePlace) {
      return true;
    }
    unknown--;
    return false;
  }

  return [
    for (final (i, (:position, :name)) in waypoints.indexed)
      if (hasLeg(i, position))
        Waypoint(
          position: position,
          index: index = legEnds[leg++],
          isStop: i == 0 || i == last || (requested?[i].isStop ?? true),
          name: name,
        )
      else
        Waypoint(
          position: position,
          index: index =
              vias[i] ??
              _findPlace(
                geometry,
                position,
                // The one before can be on the same segment.
                max(legEnds[leg - 1], index - 1),
                legEnds[leg],
              ),
          isStop: false,
          name: name,
        ),
  ];
}

/// The end of the segment between the points [from] and [to] of the line that
/// [position] is on, so that the user doesn't pass it too early.
///
/// The first one counts if the line passes there several times.
int _findPlace(List<GeoPoint> line, GeoPoint position, int from, int to) {
  var best = to;
  var bestDistance = double.infinity;
  for (var i = from; i < to; i++) {
    final distance = position.distanceToSegment(line[i], line[i + 1]);
    if (distance < bestDistance - _sameDistance) {
      best = i + 1;
      bestDistance = distance;
    }
  }
  return best;
}

/// The distance in meters between the end of a leg and its waypoint. Both come
/// from the same point, with different decimals.
const _samePlace = 2.0;

/// How much closer a later part of the line must be, in meters.
const _sameDistance = 0.5;

RouteStep _readStep(
  _Json json,
  int startIndex,
  int endIndex, {
  required _Json? next,
  required _Json? afterNext,
}) {
  final maneuver = json['maneuver']! as _Json;
  return RouteStep(
    startIndex: startIndex,
    endIndex: endIndex,
    duration: (json['duration']! as num).toDouble(),
    instruction: maneuver.text('instruction'),
    maneuverType: _readType(maneuver['type']),
    maneuverModifier: _readModifier(maneuver['modifier']),
    roundaboutExit: (maneuver['exit'] as num?)?.toInt(),
    roadName: json.text('name') ?? json.text('ref'),
    roadNumber: json.text('ref'),
    exits: [
      for (final exit in json.text('exits')?.split(';') ?? const <String>[])
        exit.trim(),
    ],
    drivingSide: DrivingSide.values.asNameMap()[json['driving_side']],
    visualInstructions: [
      for (final banner in json.objects('bannerInstructions'))
        VisualInstruction(
          primary: _readContent(banner['primary']! as _Json),
          secondary: switch (banner['secondary']) {
            final _Json content => _readContent(content),
            _ => null,
          },
          sub: switch (banner['sub']) {
            final _Json content => _readContent(content),
            _ => null,
          },
          distanceBeforeManeuver: (banner['distanceAlongGeometry']! as num)
              .toDouble(),
        ),
      // OSRM itself sends none.
      if (next != null && json['bannerInstructions'] == null)
        _createBanner(next, afterNext),
    ],
    spokenInstructions: [
      for (final voice in json.objects('voiceInstructions'))
        SpokenInstruction(
          text: voice['announcement']! as String,
          ssml: voice.text('ssmlAnnouncement'),
          distanceBeforeManeuver: (voice['distanceAlongGeometry']! as num)
              .toDouble(),
        ),
    ],
  );
}

/// The instruction for the maneuver of [step], with the name of the road.
VisualInstruction _createBanner(_Json step, _Json? next) {
  final maneuver = step['maneuver']! as _Json;
  final type = _readType(maneuver['type']);
  return VisualInstruction(
    primary: InstructionContent(
      text:
          maneuver.text('instruction') ??
          step.text('name') ??
          step.text('ref') ??
          '',
      maneuverType: type,
      maneuverModifier: _readModifier(maneuver['modifier']),
      roundaboutDegrees: switch ((
        maneuver['bearing_before'],
        // The next step leaves the roundabout.
        (next?['maneuver'] as _Json?)?['bearing_after'],
      )) {
        (final num before, final num after)
            when type == .roundabout || type == .rotary =>
          (step['driving_side'] == 'left'
                  ? 180 + after - before
                  : 180 - after + before) %
              360,
        _ => null,
      }?.toDouble(),
    ),
    distanceBeforeManeuver: double.infinity,
  );
}

InstructionContent _readContent(_Json json) {
  final components = json.objects('components');
  return InstructionContent(
    text: json['text']! as String,
    maneuverType: _readType(json['type']),
    maneuverModifier: _readModifier(json['modifier']),
    roundaboutDegrees: (json['degrees'] as num?)?.toDouble(),
    lanes: [
      for (final component in components)
        if (component['type'] == 'lane')
          Lane(
            isActive: component['active'] == true,
            directions: component.texts('directions'),
            activeDirection: component.text('active_direction'),
          ),
    ],
    exitNumbers: [
      for (final component in components)
        if (component['type'] == 'exit-number') ?component.text('text'),
    ],
  );
}

Incident _readIncident(_Json json, int legStart, int last) => Incident(
  id: '${json['id']}',
  type: IncidentType.values
      .where((type) => type.osrmName == json['type'])
      .firstOrNull,
  startIndex: min(
    last,
    legStart + (json['geometry_index_start']! as num).toInt(),
  ),
  endIndex: switch (json['geometry_index_end']) {
    final num index => min(last, legStart + index.toInt()),
    _ => null,
  },
  description: json.text('description'),
  longDescription: json.text('long_description'),
  startsAt: .tryParse(json.text('start_time') ?? ''),
  endsAt: .tryParse(json.text('end_time') ?? ''),
  impact: IncidentImpact.values.asNameMap()[json['impact']],
  isClosed: json['closed'] == true,
  roadNames: json.texts('affected_road_names'),
);

/// Turns one list for each kind of value into one object for each segment.
List<SegmentAnnotation> _readAnnotations(_Json json) {
  final lists = {
    for (final MapEntry(:key, :value) in json.entries)
      if (value is List) key: value,
  };
  final length = lists.values.fold(0, (length, e) => max(length, e.length));
  return [
    for (var i = 0; i < length; i++)
      _readAnnotation({
        for (final MapEntry(:key, :value) in lists.entries)
          key: ?value.elementAtOrNull(i),
      }),
  ];
}

SegmentAnnotation _readAnnotation(_Json json) => SegmentAnnotation(
  speedLimit: _readSpeedLimit(json.remove('maxspeed')),
  congestion: Congestion.values.asNameMap()[json.remove('congestion')],
  speed: (json.remove('speed') as num?)?.toDouble(),
  distance: (json.remove('distance') as num?)?.toDouble(),
  duration: (json.remove('duration') as num?)?.toDouble(),
  extras: json,
);

SpeedLimit? _readSpeedLimit(Object? json) => switch (json) {
  {'none': true} => const NoSpeedLimit(),
  {'speed': final num speed, 'unit': final String unit} => switch (unit) {
    'km/h' => MaximumSpeed(speed.toDouble(), .kilometersPerHour),
    'mph' => MaximumSpeed(speed.toDouble(), .milesPerHour),
    'knots' => MaximumSpeed(speed.toDouble(), .knots),
    _ => null,
  },
  _ => null,
};

ManeuverType? _readType(Object? name) =>
    ManeuverType.values.where((type) => type.osrmName == name).firstOrNull;

ManeuverModifier? _readModifier(Object? name) => ManeuverModifier.values
    .where((modifier) => modifier.osrmName == name)
    .firstOrNull;

GeoPoint _readPosition(List<Object?> json) => GeoPoint(
  lat: (json[1]! as num).toDouble(),
  lon: (json[0]! as num).toDouble(),
);

/// Decodes the polyline format of Google, with [precision] decimals.
@internal
List<GeoPoint> decodePolyline(String text, int precision) {
  final factor = pow(10, precision);
  final points = <GeoPoint>[];
  var index = 0;
  int next() {
    var result = 0;
    var shift = 0;
    int bits;
    do {
      if (index == text.length) {
        throw const FormatException('The polyline ends too early');
      }
      bits = text.codeUnitAt(index++) - 63;
      if (bits < 0 || bits > 63) {
        throw FormatException('Not a polyline', text, index - 1);
      }
      result |= (bits & 31) << shift;
      shift += 5;
    } while (bits >= 32);
    // Without `~`, which has no negative results in JavaScript.
    return result.isOdd ? -(result >> 1) - 1 : result >> 1;
  }

  var (lat, lon) = (0, 0);
  while (index < text.length) {
    lat += next();
    lon += next();
    points.add(GeoPoint(lat: lat / factor, lon: lon / factor));
  }
  return points;
}

/// Encodes [points] in the polyline format of Google, with 6 decimals.
@internal
String encodePolyline(List<GeoPoint> points) {
  final text = StringBuffer();
  void add(int value) {
    var rest = value < 0 ? -2 * value - 1 : 2 * value;
    while (rest >= 32) {
      text.writeCharCode((rest & 31) + 95);
      rest >>= 5;
    }
    text.writeCharCode(rest + 63);
  }

  var (lastLat, lastLon) = (0, 0);
  for (final point in points) {
    final lat = (point.lat * 1e6).round();
    final lon = (point.lon * 1e6).round();
    add(lat - lastLat);
    add(lon - lastLon);
    (lastLat, lastLon) = (lat, lon);
  }
  return text.toString();
}

extension on _Json {
  List<_Json> objects(String key) =>
      (this[key] as List?)?.cast<_Json>() ?? const [];

  List<String> texts(String key) =>
      (this[key] as List?)?.cast<String>() ?? const [];

  /// The text at [key]. OSRM sends empty ones for a road without a name.
  String? text(String key) => switch (this[key]) {
    final String text when text.isNotEmpty => text,
    _ => null,
  };
}
