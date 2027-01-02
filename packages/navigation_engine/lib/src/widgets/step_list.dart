import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/trip_state.dart';
import 'package:navigation_engine/src/widgets/maneuver_icon.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';
import 'package:navigation_engine/src/widgets/navigation_style.dart';

/// The maneuvers after the next one of [state], with the distance from one to
/// the next. It scrolls if it gets less space than it needs.
///
/// {@category Widgets}
class const StepList({
  /// The state of the trip.
  required final TripState state,

  super.key,

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts.
  final NavigationLabels labels = const NavigationLabels(),
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final steps = _stepsOf(state).toList();
    return ListView.separated(
      shrinkWrap: true,
      primary: false,
      padding: .zero,
      itemCount: steps.length,
      separatorBuilder: (_, _) => Container(
        height: 1,
        color: style.onBannerColor.withValues(alpha: 0.2),
      ),
      itemBuilder: (_, index) => _buildStep(steps[index]),
    );
  }

  /// How many maneuvers come after the next one.
  static int lengthOf(TripState state) => _stepsOf(state).length;

  /// The indices of the steps after the current one. Each leads to the maneuver
  /// at its end, so the arrival at the end of the route is none.
  static Iterable<int> _stepsOf(TripState state) =>
      Iterable<int>.generate(state.route.steps.length)
          .skip(state.stepIndex + 1)
          .where((index) => _lengthOf(state.route, index) > 0);

  static double _lengthOf(NavigationRoute route, int index) {
    final RouteStep(:startIndex, :endIndex) = route.steps[index];
    return route.distanceAt(endIndex) - route.distanceAt(startIndex);
  }

  Widget _buildStep(int index) {
    final route = state.route;
    final step = route.steps[index];
    final next = route.steps.elementAtOrNull(index + 1);
    final content = step.visualInstructions.firstOrNull?.primary;
    return Padding(
      padding: const .symmetric(vertical: 10),
      child: Row(
        spacing: 16,
        children: [
          SizedBox(
            width: 32,
            child: content == null
                ? null
                : ManeuverIcon.of(
                    content,
                    size: 32,
                    drivingSide: step.drivingSide ?? .right,
                    color: style.onBannerColor,
                  ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text(
                  labels.distance(_lengthOf(route, index)),
                  style: _text(16, .w700),
                ),
                Text(
                  labels.instruction(content, next),
                  semanticsLabel: labels.announcement(content, next),
                  maxLines: 2,
                  overflow: .ellipsis,
                  style: _text(15, .w400),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _text(double size, FontWeight weight) =>
      style.text(style.onBannerColor, size: size, weight: weight);
}
