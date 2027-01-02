import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/trip_state.dart';
import 'package:navigation_engine/src/widgets/navigation_button.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';
import 'package:navigation_engine/src/widgets/navigation_style.dart';

/// The time of arrival, and the time and distance that are left of [state].
///
/// {@category Widgets}
class const TripProgressBar({
  /// The state of the trip, or null before the first location.
  required final TripState? state,

  super.key,

  /// Called when the user ends the navigation. Without it, there is no
  /// button.
  final VoidCallback? onEnd,

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts.
  final NavigationLabels labels = const NavigationLabels(),
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: style.surfaceColor,
      borderRadius: .circular(16),
      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8)],
    ),
    child: Padding(
      padding: const .fromLTRB(20, 8, 8, 8),
      child: Row(
        children: [
          Expanded(child: _content(context)),
          if (onEnd case final onEnd?)
            NavigationButton(
              icon: .close,
              label: labels.end,
              onPressed: onEnd,
              backgroundColor: style.endColor,
              color: style.onEndColor,
              elevated: false,
            )
          else
            const SizedBox(height: 48),
        ],
      ),
    ),
  );

  bool _uses24HourFormat(BuildContext context) {
    final isSet = MediaQuery.alwaysUse24HourFormatOf(context);
    if (isSet || kIsWeb) return isSet || labels.uses24HourFormat;
    return switch (defaultTargetPlatform) {
      .android || .iOS => false,
      _ => labels.uses24HourFormat,
    };
  }

  Widget _content(BuildContext context) {
    final state = this.state;
    if (state == null || state.status == .arrived) {
      return Text(
        state == null ? '' : labels.distance(state.distanceTraveled),
        style: _text(18, .w600),
      );
    }
    final left = Duration(seconds: state.durationRemaining.round());
    final arrival = labels.time(
      .now().add(left),
      use24HourFormat: _uses24HourFormat(context),
    );
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .start,
      children: [
        Text(arrival, style: _text(22, .w700)),
        Text(
          '${labels.duration(left)} · '
          '${labels.distance(state.distanceRemaining)}',
          maxLines: 1,
          overflow: .ellipsis,
          style: _text(15, .w400),
        ),
      ],
    );
  }

  TextStyle _text(double size, FontWeight weight) =>
      style.text(style.onSurfaceColor, size: size, weight: weight);
}
