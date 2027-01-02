import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/elevation_profile.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/route_alternative.dart';
import 'package:navigation_engine/src/route_section.dart';
import 'package:navigation_engine/src/widgets/arrival_time.dart';
import 'package:navigation_engine/src/widgets/elevation_chart.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';
import 'package:navigation_engine/src/widgets/navigation_style.dart';

/// The time and the distance of [routes], to choose one before the trip. The
/// others have how much longer or shorter they take than the [selected] one.
///
/// With [onStart], there is a button that starts the trip.
///
/// {@category Widgets}
class const RouteList({
  /// The routes to the same destination.
  required final List<NavigationRoute> routes,

  /// The route of [routes] that stands out.
  required final NavigationRoute selected,

  /// Called with the route that the user taps.
  required final ValueChanged<NavigationRoute> onSelected,
  super.key,

  /// Called when the user starts the trip on the [selected] route. Without it,
  /// there is no button.
  final VoidCallback? onStart,

  /// The elevations of the [selected] route, or null to leave them out.
  final ElevationProfile? elevations,

  /// What to note below a route if it has such a section, in this order.
  final List<RouteSectionType> notes = defaultNotes,

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts.
  final NavigationLabels labels = const NavigationLabels(),
}) extends StatelessWidget {
  /// The [notes] by default.
  static const List<RouteSectionType> defaultNotes = [
    .restricted,
    .toll,
    .ferry,
    .motorway,
  ];

  @override
  Widget build(BuildContext context) {
    final differences = Map<NavigationRoute, Duration>.identity();
    for (final alternative in RouteAlternative.of(selected, [
      for (final route in routes)
        if (route != selected) route,
    ])) {
      differences[alternative.route] = alternative.timeDifference;
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.surfaceColor,
        borderRadius: .circular(16),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8)],
      ),
      child: Padding(
        padding: const .all(8),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 4,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: .stretch,
                  spacing: 4,
                  children: [
                    for (final route in routes)
                      if (route == selected)
                        _buildRoute(context, route, null)
                      else if (differences[route] case final difference?)
                        _buildRoute(context, route, difference),
                    if (elevations case final elevations?)
                      Padding(
                        padding: const .all(8),
                        child: ElevationChart(
                          profile: elevations,
                          style: style,
                          labels: labels,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (onStart case final onStart?) _buildStart(onStart),
          ],
        ),
      ),
    );
  }

  /// A route, which is the selected one without a [difference].
  Widget _buildRoute(
    BuildContext context,
    NavigationRoute route,
    Duration? difference,
  ) {
    final time = Duration(seconds: route.duration.round());
    final duration = labels.duration(time);
    final details =
        '${arrivalTime(context, time, labels)} · '
        '${labels.distance(route.distance)}';
    final notes = [
      for (final type in this.notes)
        if (route.sections.any((section) => section.type == type))
          labels.section(type),
    ].join(' · ');
    final isSelected = difference == null;
    return _Tappable(
      label: [
        duration,
        details,
        if (notes.isNotEmpty) notes,
        if (difference != null) labels.alternative(difference),
      ].join(', '),
      isSelected: isSelected,
      onTap: () => onSelected(route),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isSelected ? style.routeColor.withValues(alpha: 0.12) : null,
          borderRadius: .circular(10),
        ),
        child: Padding(
          padding: const .symmetric(horizontal: 12, vertical: 8),
          child: Row(
            spacing: 12,
            children: [
              Container(
                width: 5,
                height: 36,
                decoration: BoxDecoration(
                  color: isSelected ? style.routeColor : style.alternativeColor,
                  borderRadius: .circular(3),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Text(
                      duration,
                      maxLines: 1,
                      overflow: .ellipsis,
                      style: _text(17, .w700),
                    ),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: .ellipsis,
                      style: _text(14, .w400),
                    ),
                    if (notes.isNotEmpty)
                      Text(
                        notes,
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: _text(14, .w400),
                      ),
                  ],
                ),
              ),
              if (difference != null)
                Text(
                  labels.timeDifference(difference),
                  style: _text(15, .w600),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStart(VoidCallback onStart) => _Tappable(
    label: labels.start,
    onTap: onStart,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: style.routeColor,
        borderRadius: .circular(10),
      ),
      child: Padding(
        padding: const .symmetric(horizontal: 12, vertical: 14),
        child: Text(
          labels.start,
          textAlign: .center,
          style: style.text(style.onRouteColor, size: 16, weight: .w600),
        ),
      ),
    ),
  );

  TextStyle _text(double size, FontWeight weight) =>
      style.text(style.onSurfaceColor, size: size, weight: weight);
}

/// A button without a design library, also for the keyboard.
class const _Tappable({
  required final String label,
  required final VoidCallback onTap,
  required final Widget child,

  /// Null if it can't be selected.
  final bool? isSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    selected: isSelected,
    onTap: onTap,
    excludeSemantics: true,
    child: FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => onTap(),
        ),
      },
      child: GestureDetector(behavior: .opaque, onTap: onTap, child: child),
    ),
  );
}
