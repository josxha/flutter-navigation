import 'package:navigation_engine/navigation_engine.dart';

/// The parts of [route] for each kind of traffic that causes a delay, to draw
/// them on a map of your own.
///
/// {@category Map}
Map<Congestion, List<List<GeoPoint>>> createTrafficLines(
  NavigationRoute route,
) {
  final NavigationRoute(:geometry, :annotations) = route;
  final lines = <Congestion, List<List<GeoPoint>>>{};
  Congestion? current;
  var start = 0;
  for (var i = 0; i <= annotations.length; i++) {
    final next = i < annotations.length ? annotations[i].congestion : null;
    if (next == current) continue;
    if (current != null && current != .low) {
      (lines[current] ??= []).add(geometry.sublist(start, i + 1));
    }
    (current, start) = (next, i);
  }
  return lines;
}
