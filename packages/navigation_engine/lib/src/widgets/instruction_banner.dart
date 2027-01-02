import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/trip_state.dart';
import 'package:navigation_engine/src/widgets/lane_guidance.dart';
import 'package:navigation_engine/src/widgets/maneuver_icon.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';
import 'package:navigation_engine/src/widgets/navigation_style.dart';
import 'package:navigation_engine/src/widgets/step_list.dart';

/// The next maneuver of [state], with its distance and the lanes to take.
///
/// With [onExpandedChanged], a tap shows the steps after it. The list then
/// takes the height that it gets, so limit it, for example with a [Flexible]
/// in a [Column].
///
/// {@category Widgets}
class const InstructionBanner({
  /// The state of the trip, or null before the first location.
  required final TripState? state,

  super.key,

  /// Whether a new route is on its way.
  final bool isRerouting = false,

  /// Whether to show the [StepList] below the next maneuver.
  final bool isExpanded = false,

  /// Called with the new value of [isExpanded] when the user taps the banner.
  /// Without it, the user can't show the next steps.
  final ValueChanged<bool>? onExpandedChanged,

  /// Whether to show the lanes to take.
  final bool showsLanes = true,

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts.
  final NavigationLabels labels = const NavigationLabels(),
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: style.bannerColor,
      borderRadius: .circular(16),
      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8)],
    ),
    child: switch (state) {
      _ when isRerouting => _message(labels.rerouting),
      null => _message(labels.waitingForLocation),
      TripState(status: .arrived) => _message(labels.arrived, type: .arrive),
      TripState(isWrongWay: true) => _message(labels.wrongWay),
      TripState(status: .offRoute) => _message(labels.offRoute),
      final state => _steps(state),
    },
  );

  Widget _steps(TripState state) {
    final onExpandedChanged = this.onExpandedChanged;
    if (StepList.lengthOf(state) == 0) return _instruction(state);
    void toggle() => onExpandedChanged?.call(!isExpanded);
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [
        if (onExpandedChanged == null)
          _instruction(state)
        else
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: .opaque,
              excludeFromSemantics: true,
              onTap: toggle,
              child: Stack(
                children: [
                  _instruction(
                    state,
                    onTap: toggle,
                    tapHint: isExpanded ? labels.hideSteps : labels.showSteps,
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 6,
                    child: Center(child: _handle()),
                  ),
                ],
              ),
            ),
          ),
        if (isExpanded)
          Flexible(
            child: Padding(
              padding: const .symmetric(horizontal: 16),
              child: StepList(state: state, style: style, labels: labels),
            ),
          ),
      ],
    );
  }

  /// Shows that there is more to see.
  Widget _handle() => Container(
    width: 32,
    height: 4,
    decoration: BoxDecoration(
      color: style.onBannerColor.withValues(alpha: 0.5),
      borderRadius: .circular(2),
    ),
  );

  Widget _message(String text, {ManeuverType? type}) => Semantics(
    container: true,
    liveRegion: true,
    child: Padding(
      padding: const .all(16),
      child: Row(
        spacing: 16,
        children: [
          if (type != null)
            ManeuverIcon(type: type, size: 40, color: style.onBannerColor),
          Expanded(child: Text(text, style: _text(20, .w600))),
        ],
      ),
    ),
  );

  Widget _instruction(
    TripState state, {
    VoidCallback? onTap,
    String? tapHint,
  }) {
    final step = state.step;
    final next = state.nextStep;
    final instruction = state.visualInstruction;
    final content = instruction?.primary;
    final drivingSide = step.drivingSide ?? DrivingSide.right;
    final sub = instruction?.sub;
    final lanes = !showsLanes
        ? const <Lane>[]
        : sub != null && sub.lanes.isNotEmpty
        ? sub.lanes
        : content?.lanes ?? const <Lane>[];
    final secondary = instruction?.secondary?.text;
    // Valhalla sends the name of the road in both for some steps.
    final details = secondary != null && secondary != content?.text
        ? secondary
        : switch (next) {
            RouteStep(
              maneuverType: .roundabout || .rotary,
              :final roundaboutExit?,
            ) =>
              labels.roundaboutExit(roundaboutExit),
            _ => null,
          };
    // Screen readers say it whenever it changes. So the distance is not in it.
    final announcement = [
      labels.announcement(content, next),
      ?details,
      if (lanes.isNotEmpty) labels.lanes(lanes) else ?sub?.text,
    ].where((text) => text.isNotEmpty).join(', ');
    final column = Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      spacing: 8,
      children: [
        Row(
          spacing: 16,
          children: [
            if (content != null)
              ManeuverIcon.of(
                content,
                size: 56,
                drivingSide: drivingSide,
                color: style.onBannerColor,
              )
            else if (next != null)
              ManeuverIcon(
                type: next.maneuverType,
                modifier: next.maneuverModifier,
                size: 56,
                drivingSide: drivingSide,
                color: style.onBannerColor,
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: .start,
                children: [
                  Semantics(
                    container: true,
                    child: Text(
                      labels.distance(state.distanceToManeuver),
                      style: _text(28, .w700),
                    ),
                  ),
                  Semantics(
                    container: true,
                    liveRegion: true,
                    button: onTap == null ? null : true,
                    label: announcement,
                    onTap: onTap,
                    onTapHint: tapHint,
                    excludeSemantics: true,
                    child: Column(
                      crossAxisAlignment: .start,
                      children: [
                        Text(
                          labels.instruction(content, next),
                          maxLines: 2,
                          overflow: .ellipsis,
                          style: _text(18, .w500),
                        ),
                        if (details != null)
                          Text(
                            details,
                            maxLines: 1,
                            overflow: .ellipsis,
                            style: _text(15, .w400),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (lanes.isNotEmpty)
          LaneGuidance(
            lanes: lanes,
            drivingSide: drivingSide,
            color: style.onBannerColor,
          )
        else if (sub != null && sub.lanes.isEmpty)
          ExcludeSemantics(
            child: Row(
              spacing: 8,
              children: [
                ManeuverIcon.of(
                  sub,
                  size: 24,
                  drivingSide: drivingSide,
                  color: style.onBannerColor,
                ),
                Expanded(
                  child: Text(
                    sub.text,
                    maxLines: 1,
                    overflow: .ellipsis,
                    style: _text(15, .w500),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    return Padding(padding: const .all(16), child: column);
  }

  TextStyle _text(double size, FontWeight weight) =>
      style.text(style.onBannerColor, size: size, weight: weight);
}
