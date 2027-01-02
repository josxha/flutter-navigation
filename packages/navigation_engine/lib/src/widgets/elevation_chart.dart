import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/elevation_profile.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';
import 'package:navigation_engine/src/widgets/navigation_style.dart';

/// The elevations along a route, with the place of the user.
///
/// {@category Elevations}
class const ElevationChart({
  /// The elevations to show.
  required final ElevationProfile profile,

  super.key,

  /// How far along the route the user is in meters, such as
  /// `state.distanceOnRoute`. Null before the trip.
  final double? distanceOnRoute,

  /// The height of the chart without the texts above it.
  final double height = 64,

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts, and the units.
  final NavigationLabels labels = const NavigationLabels(),
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final change = profile.changeFrom(distanceOnRoute ?? 0);
    final ascent = labels.elevation(change.ascent);
    final descent = labels.elevation(change.descent);
    final lowest = labels.elevation(profile.lowest);
    final highest = labels.elevation(profile.highest);
    final text = style.text(style.onSurfaceColor, size: 13);
    return Semantics(
      container: true,
      label: labels.elevationSummary(ascent: ascent, descent: descent),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        spacing: 4,
        children: [
          Wrap(
            alignment: .spaceBetween,
            spacing: 16,
            children: [
              Text('↑ $ascent   ↓ $descent', style: text),
              Text('$lowest – $highest', style: text),
            ],
          ),
          SizedBox(
            height: height,
            child: CustomPaint(
              painter: _ElevationPainter(
                profile: profile,
                distanceOnRoute: distanceOnRoute,
                style: style,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class const _ElevationPainter({
  required final ElevationProfile profile,
  required final double? distanceOnRoute,
  required final NavigationStyle style,
}) extends CustomPainter {
  /// Flat routes don't fill the height, or each bump would look like a
  /// mountain.
  static const _smallestRange = 50.0;

  @override
  void paint(Canvas canvas, Size size) {
    const radius = 5.0;
    final ElevationProfile(:elevations, :lowest, :highest) = profile;
    final range = max(highest - lowest, _smallestRange);
    double yOf(double elevation) =>
        size.height -
        2 -
        (elevation - lowest) / range * (size.height - 2 - radius);
    final last = elevations.length - 1;
    final line = Path()..moveTo(0, yOf(elevations.first));
    for (var i = 1; i <= last; i++) {
      line.lineTo(size.width * i / last, yOf(elevations[i]));
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    void paintPart(double from, double to, Color color) {
      if (to <= from) return;
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(from, 0, to, size.height))
        ..drawPath(
          area,
          Paint()..color = color.withValues(alpha: color.a * 0.3),
        )
        ..drawPath(
          line,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeJoin = StrokeJoin.round,
        )
        ..restore();
    }

    final distance = distanceOnRoute;
    final x = distance == null || profile.distance <= 0
        ? 0.0
        : (distance / profile.distance).clamp(0.0, 1.0) * size.width;
    paintPart(0, x, style.traveledColor);
    paintPart(x, size.width, style.routeColor);
    if (distance == null) return;
    final user = Offset(
      x.clamp(radius, max(radius, size.width - radius)),
      yOf(profile.elevationAt(distance)),
    );
    canvas
      ..drawCircle(user, radius, Paint()..color = style.surfaceColor)
      ..drawCircle(user, radius - 1.5, Paint()..color = style.routeColor);
  }

  @override
  bool shouldRepaint(_ElevationPainter old) =>
      profile != old.profile ||
      distanceOnRoute != old.distanceOnRoute ||
      style != old.style;
}
