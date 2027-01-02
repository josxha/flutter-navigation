import 'dart:async';

import 'package:clock/clock.dart';
import 'package:navigation_engine/src/route.dart';

/// Keeps the routes of the latest requests in memory, for the same request to
/// come again. Several routing services can share one.
///
/// It also shares a request that is still running, and forgets one that fails.
///
/// {@category Routing services}
class RouteCache {
  /// Creates an empty cache.
  new({this.maxRequests = 20, this.maxAge = const Duration(minutes: 10)});

  /// How many requests to keep. The one that was used longest ago goes first.
  final int maxRequests;

  /// How long to keep the routes, as the traffic changes.
  final Duration maxAge;

  /// The requests, with the latest one last.
  final Map<String, ({Future<List<NavigationRoute>> routes, DateTime time})>
  _entries = {};

  /// Whether there are routes for [key], or a request for them is running.
  bool contains(String key) {
    final entry = _entries[key];
    return entry != null && clock.now().difference(entry.time) < maxAge;
  }

  /// The routes for [key], from [request] if there are none yet.
  Future<List<NavigationRoute>> get(
    String key,
    Future<List<NavigationRoute>> Function() request,
  ) {
    final known = contains(key) ? _entries[key] : null;
    final entry = known ?? (routes: request(), time: clock.now());
    _entries
      ..remove(key)
      ..[key] = entry;
    if (known == null) {
      // The caller handles the error.
      entry.routes
          .then<void>(
            (_) {},
            onError: (Object _) {
              if (identical(_entries[key]?.routes, entry.routes)) {
                _entries.remove(key);
              }
            },
          )
          .ignore();
      while (_entries.length > maxRequests) {
        _entries.remove(_entries.keys.first);
      }
    }
    return entry.routes;
  }

  /// Forgets all routes.
  void clear() => _entries.clear();
}
