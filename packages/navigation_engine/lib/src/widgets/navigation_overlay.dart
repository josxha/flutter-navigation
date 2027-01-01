import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/navigation_controller.dart';
import 'package:navigation_engine/src/segment_annotation.dart';
import 'package:navigation_engine/src/trip_state.dart';
import 'package:navigation_engine/src/widgets/instruction_banner.dart';
import 'package:navigation_engine/src/widgets/navigation_button.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';
import 'package:navigation_engine/src/widgets/navigation_style.dart';
import 'package:navigation_engine/src/widgets/speed_limit_sign.dart';
import 'package:navigation_engine/src/widgets/step_list.dart';
import 'package:navigation_engine/src/widgets/trip_progress_bar.dart';

/// Everything above the map of a navigation: the next maneuver, the progress
/// of the trip, the road, the speed limit, and buttons for the voice and the
/// camera. A tap on the maneuver shows the next steps.
///
/// Put it above any map in a [Stack], with the size of the map. Gestures
/// between its parts go to the map.
class const NavigationOverlay({
  /// The trip to show.
  required final NavigationController controller,

  super.key,

  /// Whether the camera of the map follows the user.
  final bool isFollowing = true,

  /// Called with true when the user wants the map to follow, and with false to
  /// see the whole route. Without it, there is no button for that.
  final ValueChanged<bool>? onFollowingChanged,

  /// Called with how many levels to zoom, 1 or -1. Without it, there are no
  /// buttons for that. A small screen doesn't have them either.
  final ValueChanged<double>? onZoom,

  /// Called when the user ends the navigation. Without it, there is no button
  /// for that.
  final VoidCallback? onEnd,

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts.
  final NavigationLabels labels = const NavigationLabels(),
}) extends StatefulWidget {
  /// Whether the panels are beside the map instead of above and below it, as
  /// on a tablet or a phone in landscape.
  static bool _isWide(Size size) =>
      size.width >= 700 || (size.width >= 560 && size.width > size.height);

  static const double _panelWidth = 380;
  static const double _margin = 12;

  /// From this height on, there is space for the zoom buttons below the
  /// banner.
  static const double _tall = 560;

  /// How much of a map of [size] the overlay covers at each side, to keep the
  /// user and the route in the rest. [safeArea] is the [MediaQueryData.padding]
  /// around the map.
  static EdgeInsets coveredBy(Size size, {EdgeInsets safeArea = .zero}) =>
      safeArea +
      (_isWide(size)
          ? const .only(left: _panelWidth + 2 * _margin)
          : const .only(top: 165, bottom: 80));

  @override
  State<NavigationOverlay> createState() => _NavigationOverlayState();
}

class _NavigationOverlayState extends State<NavigationOverlay> {
  bool _showsSteps = false;

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const .all(NavigationOverlay._margin),
    child: LayoutBuilder(
      builder: (context, constraints) => ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) => _build(
          isWide: NavigationOverlay._isWide(
            const EdgeInsets.all(
              NavigationOverlay._margin,
            ).inflateSize(constraints.biggest),
          ),
          isTall: constraints.maxHeight >= NavigationOverlay._tall,
        ),
      ),
    ),
  );

  Widget _build({required bool isWide, required bool isTall}) {
    final NavigationOverlay(:controller, :style, :labels) = widget;
    final state = controller.state;
    final banner = InstructionBanner(
      state: state,
      isRerouting: controller.isRerouting,
      isExpanded: _showsSteps,
      onExpandedChanged: (isExpanded) =>
          setState(() => _showsSteps = isExpanded),
      style: style,
      labels: labels,
    );
    final progress = TripProgressBar(
      state: state,
      onEnd: widget.onEnd,
      style: style,
      labels: labels,
    );
    final buttons = _buildButtons(hasZoom: isWide || isTall);
    final roadName = _buildRoadName();
    final speedLimit = _buildSpeedLimit();

    if (isWide) {
      return Row(
        crossAxisAlignment: .start,
        children: [
          SizedBox(
            width: NavigationOverlay._panelWidth,
            child: Column(
              mainAxisAlignment: .spaceBetween,
              spacing: 12,
              children: [
                Flexible(child: banner),
                progress,
              ],
            ),
          ),
          Padding(padding: const .only(left: 12), child: speedLimit),
          Expanded(
            child: Align(alignment: .bottomCenter, child: roadName),
          ),
          buttons,
        ],
      );
    }
    // The steps cover the map.
    if (_showsSteps &&
        !controller.isRerouting &&
        state != null &&
        state.status == .onRoute &&
        StepList.lengthOf(state) > 0) {
      return Column(
        mainAxisAlignment: .spaceBetween,
        spacing: 12,
        children: [
          Flexible(child: banner),
          progress,
        ],
      );
    }
    return Column(
      spacing: 12,
      children: [
        banner,
        Row(
          crossAxisAlignment: .start,
          children: [?speedLimit, const Spacer(), buttons],
        ),
        const Spacer(),
        if (roadName != null)
          Padding(
            // A map shows its attribution in this corner.
            padding: const .symmetric(horizontal: 36),
            child: Center(child: roadName),
          ),
        progress,
      ],
    );
  }

  Widget _buildButtons({required bool hasZoom}) {
    final NavigationOverlay(
      :controller,
      :labels,
      :isFollowing,
      :onFollowingChanged,
      :onZoom,
    ) = widget;
    final isMuted = controller.isMuted;
    return Column(
      mainAxisSize: .min,
      spacing: 12,
      children: [
        if (controller.onSpokenInstruction != null)
          _button(
            icon: isMuted ? .muted : .sound,
            label: isMuted ? labels.unmute : labels.mute,
            onPressed: () => controller.isMuted = !isMuted,
          ),
        if (onFollowingChanged != null)
          _button(
            icon: isFollowing ? .overview : .follow,
            label: isFollowing ? labels.overview : labels.recenter,
            onPressed: () => onFollowingChanged(!isFollowing),
          ),
        if (onZoom != null && hasZoom) ...[
          _button(
            icon: .zoomIn,
            label: labels.zoomIn,
            onPressed: () => onZoom(1),
          ),
          _button(
            icon: .zoomOut,
            label: labels.zoomOut,
            onPressed: () => onZoom(-1),
          ),
        ],
      ],
    );
  }

  Widget _button({
    required NavigationIcon icon,
    required String label,
    required VoidCallback onPressed,
  }) => NavigationButton(
    icon: icon,
    label: label,
    onPressed: onPressed,
    backgroundColor: widget.style.surfaceColor,
    color: widget.style.onSurfaceColor,
  );

  /// The speed limit, while the user is on the route.
  Widget? _buildSpeedLimit() {
    final NavigationOverlay(:style, :labels) = widget;
    if (style.speedLimitDesign == null) return null;
    return switch (widget.controller.state) {
      TripState(
        status: .onRoute,
        annotation: SegmentAnnotation(:final MaximumSpeed speedLimit),
      ) =>
        SpeedLimitSign(speedLimit: speedLimit, style: style, labels: labels),
      _ => null,
    };
  }

  /// The road that the user is on, while the map follows.
  Widget? _buildRoadName() {
    final style = widget.style;
    final state = widget.controller.state;
    if (!widget.isFollowing || state == null || state.status != .onRoute) {
      return null;
    }
    final name = state.step.roadName ?? '';
    if (name.isEmpty) return null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.routeColor,
        borderRadius: .circular(16),
      ),
      child: Padding(
        padding: const .symmetric(horizontal: 12, vertical: 4),
        child: Text(
          name,
          maxLines: 1,
          overflow: .ellipsis,
          style: style.text(const Color(0xFFFFFFFF), size: 14, weight: .w600),
        ),
      ),
    );
  }
}
