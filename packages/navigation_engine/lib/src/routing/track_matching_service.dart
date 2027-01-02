import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/distance_units.dart';
import 'package:navigation_engine/src/osrm.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/osrm_service.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/send_request.dart';
import 'package:navigation_engine/src/routing/valhalla_service.dart';
import 'package:navigation_engine/src/trip_recording.dart';

/// Finds the roads that the user drove on from the locations of the device,
/// for example those of a [TripRecording].
///
/// Use [OsrmTrackMatchingService] or [ValhallaTrackMatchingService], or extend
/// this class for another service.
///
/// {@category Routing services}
abstract class TrackMatchingService {
  /// Sets what all services have in common.
  const new({
    required this.maxLocations,
    this.headers = const {},
    this.timeout = const Duration(seconds: 20),
    this.client,
  }) : assert(maxLocations >= 2, 'A track needs two locations');

  /// How many locations the service takes at most. From a longer track, it gets
  /// this many with about the same distance between them.
  final int maxLocations;

  /// Further headers of each request, such as an API key.
  final Map<String, String> headers;

  /// How long to wait for the server.
  final Duration timeout;

  /// Sends the requests. Without it, each request has a client of its own.
  final http.Client? client;

  /// Locations that are closer to each other tell nothing new, in meters.
  static const _minSpacing = 10.0;

  /// Creates the request for the roads of [track].
  @protected
  http.Request createRequest(List<DeviceLocation> track);

  /// Reads the routes along the track from the [body] of a response.
  ///
  /// Throw a [RoutingException] if it has an error instead, and a
  /// [FormatException] if it is not valid.
  @protected
  List<NavigationRoute> readRoutes(String body);

  /// Requests the routes along [track], which has the locations in the order of
  /// their time. There are several routes if parts of it can't be connected,
  /// and none if there are no roads for it.
  ///
  /// Throws a [RoutingException] if the service sends an error or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<List<NavigationRoute>> matchTrack(List<DeviceLocation> track) async {
    final locations = _thinOut(track);
    if (locations.length < 2) return const [];
    try {
      return await sendRequest(
        createRequest(locations)..headers.addAll(headers),
        client: client,
        timeout: timeout,
        read: readRoutes,
      );
    } on RoutingException catch (error) {
      if (error.isNoRoute || _noMatch.contains(error.code)) return const [];
      rethrow;
    }
  }

  /// The codes of OSRM, and of Valhalla with and without the format of OSRM.
  static const _noMatch = {'NoMatch', '442', '443', '444'};

  List<DeviceLocation> _thinOut(List<DeviceLocation> track) {
    if (track.isEmpty) return const [];
    var length = 0.0;
    for (var i = 1; i < track.length; i++) {
      length += track[i - 1].position.distanceTo(track[i].position);
    }
    final spacing = max(_minSpacing, length / (maxLocations - 1));
    final kept = [track.first];
    var since = 0.0;
    for (var i = 1; i < track.length; i++) {
      since += track[i - 1].position.distanceTo(track[i].position);
      if (since < spacing) continue;
      since = 0;
      kept.add(track[i]);
    }
    if (!identical(kept.last, track.last)) {
      // The end counts more than the one before it.
      final isFull = kept.length >= maxLocations || since < _minSpacing;
      if (isFull && kept.length > 1) kept.removeLast();
      if (track.last.position != kept.last.position) kept.add(track.last);
    }
    return kept;
  }
}

/// Matches tracks with an [OSRM](https://project-osrm.org/) server, which takes
/// 100 locations by default. Public servers can take fewer.
///
/// {@category Routing services}
class OsrmTrackMatchingService extends TrackMatchingService {
  /// Creates the service for a server.
  const new({
    required this.url,
    this.parameters = const {},
    super.maxLocations = 100,
    super.headers,
    super.timeout,
    super.client,
  });

  /// The address up to the profile, such as
  /// `https://example.com/match/v1/driving`.
  final Uri url;

  /// Further parameters of the request, as in [OsrmService.parameters].
  final Map<String, String> parameters;

  @override
  http.Request createRequest(List<DeviceLocation> track) => createOsrmRequest(
    url,
    [for (final location in track) location.position],
    {
      ...osrmRouteParameters,
      'radiuses': [
        // A large radius takes the server long.
        for (final location in track)
          '${location.accuracy.clamp(5, 50).round()}',
      ].join(';'),
      ...parameters,
    },
  );

  @override
  List<NavigationRoute> readRoutes(String body) => readOsrmMatchings(body);
}

/// Matches tracks with the `trace_route` service of a
/// [Valhalla](https://valhalla.github.io/valhalla/api/map-matching/api-reference/)
/// server, which takes 16,000 locations by default.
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
  List<NavigationRoute> readRoutes(String body) => readOsrmMatchings(body);
}
