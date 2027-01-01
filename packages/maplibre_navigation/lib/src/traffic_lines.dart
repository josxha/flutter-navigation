import 'package:navigation_engine/navigation_engine.dart';

/// The parts of [route] with traffic of the kind [congestion].
List<List<GeoPoint>> createTrafficLines(
  NavigationRoute route,
  Congestion congestion,
) {
  final NavigationRoute(:geometry, :annotations) = route;
  final lines = <List<GeoPoint>>[];
  int? start;
  for (var i = 0; i <= annotations.length; i++) {
    final isSame = annotations.elementAtOrNull(i)?.congestion == congestion;
    if (isSame) {
      start ??= i;
    } else if (start != null) {
      lines.add(geometry.sublist(start, i + 1));
      start = null;
    }
  }
  return lines;
}
