import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/distance_units.dart';
import 'package:navigation_engine/src/osrm.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/http_service.dart';
import 'package:navigation_engine/src/routing/osrm_service.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/valhalla_service.dart';
import 'package:navigation_engine/src/trip_recording.dart';

/// Finds the roads that the user drove on from the locations of the device,
/// for example those of a [TripRecording].
///
/// Use [OsrmTrackMatchingService] or [ValhallaTrackMatchingService], or extend
/// this class for another service.
///
/// {@category Routing services}
abstract class TrackMatchingService extends HttpService {
  /// Sets what all services have in common.
  const new({
    required this.maxLocations,
    this.maxRequestDistance = double.infinity,
    this.spacing = 30,
    super.headers,
    super.timeout,
    super.client,
  }) : assert(maxLocations >= 2, 'A track needs two locations'),
       assert(maxRequestDistance > 0, 'There would be no requests');

  /// How many locations to send at once. A longer track needs several requests,
  /// one after the other.
  final int maxLocations;

  /// How many meters of a track to send at once.
  final double maxRequestDistance;

  /// The distance between the locations to send, in meters. The ones between
  /// them are left out, also while the user stands.
  ///
  /// With a larger one, there are fewer requests, but the service can miss
  /// roads and the ends of the track.
  final double spacing;

  /// Creates the request for the roads of [track].
  @protected
  http.Request createRequest(List<DeviceLocation> track);

  /// Sends [part] of a track, and returns the body of the response. Override it
  /// to ask again in another way.
  @protected
  Future<String> sendPart(List<DeviceLocation> part) =>
      _send(createRequest(part));

  Future<String> _send(http.Request request) => send(request, (body) {
    // For its errors.
    readRoutes([body]);
    return body;
  });

  /// Reads the routes along the track from the [bodies] of the responses, one
  /// for each part of the track that has roads. A part starts at the location
  /// where the one before ends, so connect the routes there.
  ///
  /// Throw a [RoutingException] if one has an error instead, and a
  /// [FormatException] if one is not valid.
  @protected
  List<NavigationRoute> readRoutes(List<String> bodies);

  /// Requests the routes along [track], which has the locations in the order of
  /// their time. There are several routes if parts of it can't be connected,
  /// and none if there are no roads for it.
  ///
  /// Throws a [RoutingException] if the service sends an error or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<List<NavigationRoute>> matchTrack(List<DeviceLocation> track) async {
    final bodies = <String>[];
    for (final part in _split(_thinOut(track))) {
      try {
        bodies.add(await sendPart(part));
      } on RoutingException catch (error) {
        // A part can have no roads.
        if (!error.isNoRoute && !_noMatch.contains(error.code)) rethrow;
      }
    }
    return readRoutes(bodies);
  }

  /// The codes of OSRM, and of Valhalla with and without the format of OSRM.
  static const _noMatch = {'NoMatch', '442', '443', '444'};

  /// Compares with the last one that is kept, as the noise of the GPS would add
  /// up while the user stands.
  List<DeviceLocation> _thinOut(List<DeviceLocation> track) {
    if (track.isEmpty) return const [];
    final kept = [track.first];
    for (final location in track.skip(1)) {
      if (location.position.distanceTo(kept.last.position) >= spacing) {
        kept.add(location);
      }
    }
    final last = track.last.position;
    if (last != kept.last.position) {
      // The end counts more than one shortly before it.
      if (kept.length > 1 &&
          last.distanceTo(kept.last.position) < spacing / 2) {
        kept.removeLast();
      }
      kept.add(track.last);
    }
    return kept;
  }

  /// The parts of [track] for one request each.
  Iterable<List<DeviceLocation>> _split(List<DeviceLocation> track) sync* {
    var part = <DeviceLocation>[];
    var length = 0.0;
    for (final location in track) {
      if (part.isNotEmpty) {
        final distance = part.last.position.distanceTo(location.position);
        if (part.length == maxLocations ||
            length + distance > maxRequestDistance) {
          if (part.length > 1) yield part;
          // No request can have a gap that is too long.
          part = [if (distance <= maxRequestDistance) part.last];
          length = 0;
        }
        if (part.isNotEmpty) length += distance;
      }
      part.add(location);
    }
    if (part.length > 1) yield part;
  }
}

/// Matches tracks with an [OSRM](https://project-osrm.org/) server, which takes
/// 100 locations at once by default. Public servers can take fewer.
///
/// {@category Routing services}
class OsrmTrackMatchingService extends TrackMatchingService {
  /// Creates the service for a server.
  const new({
    required this.url,
    this.parameters = const {},
    this.maxRadius = 40,
    super.maxLocations = 100,
    super.maxRequestDistance,
    super.spacing,
    super.headers,
    super.timeout,
    super.client,
  });

  /// The address up to the profile, such as
  /// `https://example.com/match/v1/driving`.
  final Uri url;

  /// Further parameters of the request, as in [OsrmService.parameters].
  final Map<String, String> parameters;

  /// How far away from a location to look for roads at most, in meters. It is
  /// the accuracy of the location if that is less. Some servers refuse a track
  /// with a larger one.
  final int maxRadius;

  /// First asks for one leg from the first to the last location, as OSRM counts
  /// the exits of a roundabout for each leg. It refuses that if the track has a
  /// gap, or if an end is far from all roads.
  @override
  Future<String> sendPart(List<DeviceLocation> part) async {
    if (part.length > 2) {
      try {
        return await _send(
          _createRequest(part, {'waypoints': '0;${part.length - 1}'}),
        );
      } on RoutingException catch (error) {
        if (error.code != 'NoMatch') rethrow;
      }
    }
    return super.sendPart(part);
  }

  @override
  http.Request createRequest(List<DeviceLocation> track) =>
      _createRequest(track, const {});

  http.Request _createRequest(
    List<DeviceLocation> track,
    Map<String, String> legs,
  ) => createOsrmRequest(
    url,
    [for (final location in track) location.position],
    {
      ...osrmRouteParameters,
      'radiuses': [
        for (final DeviceLocation(:accuracy) in track)
          if (accuracy < maxRadius)
            '${max(min(5, maxRadius), accuracy.round())}'
          else
            '$maxRadius',
      ].join(';'),
      ...legs,
      ...parameters,
    },
  );

  @override
  List<NavigationRoute> readRoutes(List<String> bodies) =>
      readOsrmMatchings(bodies);
}

/// Matches tracks with the `trace_route` service of a
/// [Valhalla](https://valhalla.github.io/valhalla/api/map-matching/api-reference/)
/// server, which takes 16,000 locations and 200 km at once by default.
///
/// {@category Routing services}
class ValhallaTrackMatchingService extends TrackMatchingService {
  /// Creates the service for a server.
  const new({
    required this.url,
    this.costing = 'auto',
    this.language = 'en-US',
    this.units = .metric,
    this.options = const {},
    super.maxLocations = 16000,
    super.maxRequestDistance = 190000,
    super.spacing,
    super.headers,
    super.timeout,
    super.client,
  });

  /// The address, such as `https://example.com/trace_route`.
  final Uri url;

  /// How the user traveled, as in [ValhallaService.costing].
  final String costing;

  /// The language of the instructions, such as `en-US`.
  final String language;

  /// The units of the distances in voice instructions.
  final DistanceUnits units;

  /// Further options of the request, as in [ValhallaService.options].
  final Map<String, Object?> options;

  // Without the content type of JSON, as in the service for routes.
  @override
  http.Request createRequest(List<DeviceLocation> track) =>
      http.Request('POST', url)
        ..body = jsonEncode({
          'shape': [
            for (final (i, DeviceLocation(:position)) in track.indexed)
              {
                'lat': position.lat,
                'lon': position.lon,
                if (i > 0 && i < track.length - 1) 'type': 'via',
              },
          ],
          'shape_match': 'map_snap',
          'costing': costing,
          ...valhallaRouteOptions(language, units),
          ...options,
        });

  @override
  List<NavigationRoute> readRoutes(List<String> bodies) =>
      readOsrmMatchings(bodies);
}
