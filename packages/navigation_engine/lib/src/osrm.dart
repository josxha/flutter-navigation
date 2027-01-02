// Ported from Ferrostar, Copyright (c) 2023, Stadia Maps, Inc. See LICENSE.

import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/incident.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/route_section.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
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

/// Reads a route at [key] over [points], which the service has ordered. The
/// waypoints are in the order of the request.
@internal
({NavigationRoute route, List<int> order}) readOsrmTrip(
  String response,
  String key,
  List<RoutePoint> points,
) => _readResponse(response, (json) {
  final waypoints = json.objects('waypoints');
  final places = [
    for (final waypoint in waypoints)
      (waypoint['waypoint_index']! as num).toInt(),
  ];
  final count = points.length;
  final order = [for (var i = 0; i < count; i++) places.indexOf(i)];
  final trips = json.objects(key);
  if (trips.isEmpty) {
    throw const RoutingException('The service returned no route', 'NoRoute');
  }
  final legs = trips.first.objects('legs');
  if (trips.length > 1 ||
      places.length != count ||
      order.contains(-1) ||
      legs.length != count - 1) {
    throw const FormatException('The route does not have all stops');
  }
  final sorted = [for (final i in order) points[i]];
  // The services make a stop of each point.
  final joined = <_Json>[];
  var start = 0;
  for (var i = 0; i < legs.length; i++) {
    if (i < legs.length - 1 && !sorted[i + 1].isStop) continue;
    joined.add(_joinLegs(legs.sublist(start, i + 1)));
    start = i + 1;
  }
  return (
    route: _readRoute(
      {'legs': joined},
      [for (final i in order) waypoints[i]],
      sorted,
      6,
    ),
    order: List.unmodifiable(order),
  );
});

/// Reads the routes along a track, each from its first to its last location.
/// Each of the [responses] is for a part of the track, in order.
@internal
List<NavigationRoute> readOsrmMatchings(List<String> responses) {
  final matchings = <({List<_Json> legs, _Json first, _Json last})>[];
  for (final response in responses) {
    final part = _readResponse(response, (json) {
      final tracepoints = (json['tracepoints']! as List).cast<_Json?>();
      return [
        for (final (i, matching) in json.objects('matchings').indexed)
          if ([
                for (final place in tracepoints)
                  if (place?['matchings_index'] == i) place!,
              ]
              case final places)
            (
              legs: matching.objects('legs'),
              first: places.first,
              last: places.last,
            ),
      ];
    });
    // The first location is the last one of the part before.
    if ((matchings.lastOrNull, part.firstOrNull)
        case (
          final before?,
          final after?,
        )
        when _startsAtEnd(before.last, after.first)) {
      matchings.last = (
        legs: [...before.legs, ...after.legs],
        first: before.first,
        last: after.last,
      );
      part.removeAt(0);
    }
    matchings.addAll(part);
  }
  return _checked(
    () => List.unmodifiable([
      for (final (:legs, :first, :last) in matchings)
        if (_joinLegs(legs) case final leg when !_isPoint(leg))
          _readRoute(
            {
              'legs': [leg],
            },
            [first, last],
            null,
            6,
          ),
    ]),
  );
}

/// The roads next to the same location can differ a bit.
bool _startsAtEnd(_Json last, _Json first) {
  GeoPoint position(_Json place) => _readPosition(place['location']! as List);
  return position(last).distanceTo(position(first)) < 30;
}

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

/// Whether the user stood all the time.
bool _isPoint(_Json leg) =>
    {
      for (final step in leg.objects('steps'))
        ...decodePolyline(step['geometry']! as String, 6),
    }.length <
    2;

/// Makes one leg of all [legs]. Services send one between each two locations
/// of a track, as if the user stopped at all of them.
_Json _joinLegs(List<_Json> legs) {
  if (legs.length == 1) return legs.single;
  final steps = <_JoinedStep>[];
  final annotations = <String, List<Object?>>{};
  final admins = <_Json>[];
  var segments = 0;
  for (final (i, leg) in legs.indexed) {
    // Without the arrival at a location on the way.
    final all = leg.objects('steps');
    final legSteps = [
      for (final step in all.take(all.length - (i < legs.length - 1 ? 1 : 0)))
        _JoinedStep(step, admins.length),
    ];
    if ((steps.lastOrNull, legSteps.firstOrNull) case (
      final before?,
      final first?,
    )) {
      if (first.line.firstOrNull != before.line.lastOrNull) {
        // The line between them, without a value.
        segments++;
      }
      if (before.join(first)) legSteps.removeAt(0);
    }
    if (leg['annotation'] case final _Json json) {
      for (final MapEntry(:key, :value) in json.entries) {
        if (value is! List) continue;
        // Too few or too many would move the ones after them.
        (annotations[key] ??= [])
          ..length = segments
          ..addAll(value);
      }
    }
    for (final step in all.take(all.length - 1)) {
      segments += max(
        0,
        decodePolyline(step['geometry']! as String, 6).length - 1,
      );
    }
    steps.addAll(legSteps);
    admins.addAll(leg.objects('admins'));
  }
  return {
    'steps': [for (final step in steps) step.toJson()],
    'annotation': annotations,
    'admins': admins,
  };
}

/// A step that grows while legs are joined. The legs before its own one have
/// `firstAdmin` administrative areas.
class _JoinedStep(_Json json, int firstAdmin) {
  final _Json _json = {...json};
  final List<GeoPoint> line = decodePolyline(json['geometry']! as String, 6);
  final List<_Json> _intersections = [
    for (final intersection in json.objects('intersections'))
      {
        ...intersection,
        if (intersection['admin_index'] case final num index)
          'admin_index': firstAdmin + index,
      },
  ];

  _Json toJson() => {
    ..._json,
    'geometry': encodePolyline(line),
    'intersections': _intersections,
  };

  /// Adds [next], the first step of the next leg, and returns true. Returns
  /// false if it stays a step, as there is a turn or another road.
  bool join(_JoinedStep next) {
    final turn = _turnTo(next.line);
    // A bend of the same road is no turn.
    final isSameRoad =
        _json.text('name') == next._json.text('name') &&
        (_json.text('name') != null || _json['ref'] == next._json['ref']) &&
        turn.abs() < 45;
    final gap = line.isNotEmpty && line.last != next.line.firstOrNull
        ? [line.last]
        : const <GeoPoint>[];
    final voices = [
      for (final voice in next._json.objects('voiceInstructions'))
        // "Drive north" at the start of a leg.
        if ((voice['distanceAlongGeometry']! as num) <
            (next._json['distance']! as num) - 1)
          voice,
    ];
    if (next._json.containsKey('voiceInstructions')) {
      next._json['voiceInstructions'] = voices;
    }
    if (isSameRoad || next.line.toSet().length < 2) {
      for (final key in const ['distance', 'duration']) {
        _json[key] = (_json[key]! as num) + (next._json[key]! as num);
      }
      // Those of this step are for the arrival.
      for (final key in const ['bannerInstructions', 'voiceInstructions']) {
        if (next._json[key] case final value?) _json[key] = value;
      }
      line.addAll(gap.isEmpty ? next.line.skip(1) : next.line);
      // The first one is the place of the location.
      _intersections.addAll(next._intersections.skip(1));
      return true;
    }
    next.line.insertAll(0, gap);
    next._json['maneuver'] = {
      ...next._json['maneuver']! as _Json,
      'type': turn.abs() < 20 ? 'new name' : 'turn',
      'modifier': _modifierFor(turn),
    }..remove('instruction');
    _json
      ..remove('bannerInstructions')
      ..remove('voiceInstructions');
    return false;
  }

  /// The degrees between the end of this line and the start of [next], to the
  /// right if they are positive. Zero if one of them is too short to tell, as
  /// the turn is then in the step before or after it.
  double _turnTo(List<GeoPoint> next) {
    if (line.isEmpty || next.isEmpty) return 0;
    final (end, start) = (line.last, next.first);
    GeoPoint? farFrom(GeoPoint point, Iterable<GeoPoint> points) =>
        points.where((other) => other.distanceTo(point) >= 1).firstOrNull;
    final from = farFrom(end, line.reversed);
    final to = farFrom(start, next);
    if (from == null || to == null) return 0;
    return (start.courseTo(to) - from.courseTo(end) + 540) % 360 - 180;
  }
}

/// The name of a turn, as OSRM has them.
String _modifierFor(double turn) {
  final side = turn < 0 ? 'left' : 'right';
  return switch (turn.abs()) {
    < 20 => 'straight',
    < 60 => 'slight $side',
    < 120 => side,
    < 165 => 'sharp $side',
    _ => 'uturn',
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
  return _checked(() => read(json));
}

/// Runs [read], and turns the errors of wrong types and missing values into a
/// [FormatException].
T _checked<T>(T Function() read) {
  try {
    return read();
    // The JSON has any form.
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
  final sections = _SectionReader();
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
    final admins = leg.objects('admins');
    for (final (i, step) in legSteps.indexed) {
      final RouteStep(:startIndex, :endIndex) =
          steps[steps.length - legSteps.length + i];
      var from = startIndex;
      for (final intersection in step.objects('intersections')) {
        final types = [
          for (final MapEntry(:key, :value) in _trafficControls.entries)
            if (intersection[key] == true) value,
          // Gantries don't stop the user.
          if (intersection case {'toll_collection': {'type': 'toll_booth'}})
            TrafficControlType.tollBooth,
        ];
        final country = switch (intersection['admin_index']) {
          final num index =>
            admins.elementAtOrNull(index.toInt())?.text('iso_3166_1'),
          _ => null,
        };
        int findPoint() => from = _findPoint(
          geometry,
          _readPosition(intersection['location']! as List),
          from,
          endIndex,
        );
        for (final type in types) {
          controls.add((type, findPoint()));
        }
        sections.add(intersection, country, findPoint);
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

  sections.end(geometry.length - 1);
  final distances = _distancesOf(geometry);

  return NavigationRoute(
    geometry: geometry,
    steps: steps,
    annotations: isAnnotated ? annotations : const [],
    incidents: incidents,
    trafficControls: [
      for (final (type, point) in controls)
        TrafficControl(type: type, distance: distances[point]),
    ],
    sections: sections.place(distances),
    countries: [
      for (final (code, point) in sections.countries)
        RouteCountry(code: code, distance: distances[point]),
    ],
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

/// The point between [from] and [to] that is the closest to [position]. The
/// first one counts if the line passes there several times.
int _findPoint(List<GeoPoint> line, GeoPoint position, int from, int to) {
  var nearest = from;
  var distance = double.infinity;
  for (var i = from; i <= to && distance > _sameDistance; i++) {
    final next = line[i].distanceTo(position);
    if (next < distance) (nearest, distance) = (i, next);
  }
  return nearest;
}

/// The distance in meters from the start to each point of [geometry].
List<double> _distancesOf(List<GeoPoint> geometry) {
  var distance = 0.0;
  return [
    for (final (i, point) in geometry.indexed)
      distance += i == 0 ? 0 : geometry[i - 1].distanceTo(point),
  ];
}

typedef _Section = ({RouteSectionType type, String? name, int start, int end});

/// Collects the special roads and the countries from the intersections of a
/// route, in order. Each one tells about the road up to the next one.
class _SectionReader {
  final _sections = <_Section>[];
  final countries = <(String, int)>[];
  final _open = <RouteSectionType, ({String? name, int start})>{};

  static Map<RouteSectionType, String?> _read(_Json intersection) => {
    for (final type in RouteSectionType.values)
      if (intersection.texts('classes').contains(type.osrmName))
        type: type == .tunnel ? intersection.text('tunnel_name') : null,
  };

  /// Adds the road after [intersection]. It asks for the point of the line only
  /// if the road is another one than before, as finding it takes time.
  void add(_Json intersection, String? country, int Function() findPoint) {
    if (country != null && country != countries.lastOrNull?.$1) {
      countries.add((country, findPoint()));
    }
    final types = _read(intersection);
    for (final type in RouteSectionType.values) {
      final open = _open[type];
      final isIn = types.containsKey(type);
      if (isIn == (open != null) && types[type] == open?.name) continue;
      final point = findPoint();
      if (open != null) _close(type, point);
      if (isIn) _open[type] = (name: types[type], start: point);
    }
  }

  /// Ends the route at its [last] point.
  void end(int last) {
    for (final type in [..._open.keys]) {
      _close(type, last);
    }
    _sections.sort((a, b) => a.start.compareTo(b.start));
  }

  /// The sections with the [distances] of their points.
  List<RouteSection> place(List<double> distances) {
    final placed = <RouteSection>[];
    for (final (:type, :name, :start, :end) in _sections) {
      final (distance, endDistance) = (distances[start], distances[end]);
      if (endDistance <= distance) continue;
      // A stop ends the section, but the road goes on.
      final before = placed.indexWhere(
        (section) =>
            section.type == type &&
            section.name == name &&
            section.endDistance == distance,
      );
      final section = RouteSection(
        type: type,
        name: name,
        distance: before < 0 ? distance : placed[before].distance,
        endDistance: endDistance,
      );
      before < 0 ? placed.add(section) : placed[before] = section;
    }
    return placed;
  }

  void _close(RouteSectionType type, int end) {
    final (:name, :start) = _open.remove(type)!;
    _sections.add((type: type, name: name, start: start, end: end));
  }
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
        ..._createBanners(next, afterNext),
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

/// The instructions for the maneuver of [step], with the name of the road. The
/// lanes only come shortly before it, as the road can have others until then.
List<VisualInstruction> _createBanners(_Json step, _Json? next) {
  final maneuver = step['maneuver']! as _Json;
  final type = _readType(maneuver['type']);
  final modifier = _readModifier(maneuver['modifier']);
  final primary = InstructionContent(
    text:
        maneuver.text('instruction') ??
        step.text('name') ??
        step.text('ref') ??
        '',
    maneuverType: type,
    maneuverModifier: modifier,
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
  );
  final lanes = _readLanes(step, modifier);
  return [
    VisualInstruction(
      primary: primary,
      distanceBeforeManeuver: double.infinity,
    ),
    if (lanes.isNotEmpty)
      VisualInstruction(
        primary: primary,
        sub: InstructionContent(text: '', lanes: lanes),
        distanceBeforeManeuver: _laneDistance,
      ),
  ];
}

/// How many meters before a maneuver to show its lanes, as Valhalla does.
const _laneDistance = 400.0;

/// The lanes before the maneuver of [step].
List<Lane> _readLanes(_Json step, ManeuverModifier? modifier) => [
  for (final lane
      in step.objects('intersections').firstOrNull?.objects('lanes') ??
          const <_Json>[])
    if (lane.texts('indications') case final directions)
      Lane(
        isActive: lane['valid'] == true,
        directions: directions,
        activeDirection: lane['valid'] == true
            ? _findDirection(directions, modifier)
            : null,
      ),
];

/// The one of the [directions] of a lane that fits best to [modifier]. They can
/// differ, as the modifier is from the angle of the road, and the directions
/// are from the signs.
String? _findDirection(List<String> directions, ManeuverModifier? modifier) {
  if (modifier == null) return null;
  String? best;
  var least = double.infinity;
  for (final other in ManeuverModifier.values) {
    if (!directions.contains(other.osrmName)) continue;
    final turn = (other.angle - modifier.angle).abs();
    final difference =
        min(turn, 360 - turn) +
        // Between two with the same difference, the one on the same side.
        (other.angle.sign == modifier.angle.sign ? 0 : 1);
    if (difference < least) (best, least) = (other.osrmName, difference);
  }
  return best;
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
