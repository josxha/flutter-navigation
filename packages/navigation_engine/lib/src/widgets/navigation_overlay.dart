import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/navigation_controller.dart';
import 'package:navigation_engine/src/route_section.dart';
import 'package:navigation_engine/src/segment_annotation.dart';
import 'package:navigation_engine/src/trip_state.dart';
import 'package:navigation_engine/src/widgets/instruction_banner.dart';
import 'package:navigation_engine/src/widgets/navigation_button.dart';
import 'package:navigation_engine/src/widgets/navigation_design.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';
import 'package:navigation_engine/src/widgets/navigation_part.dart';
import 'package:navigation_engine/src/widgets/navigation_style.dart';
import 'package:navigation_engine/src/widgets/part_design.dart';
import 'package:navigation_engine/src/widgets/speed_limit_sign.dart';
import 'package:navigation_engine/src/widgets/speedometer.dart';
import 'package:navigation_engine/src/widgets/step_list.dart';
import 'package:navigation_engine/src/widgets/trip_progress_bar.dart';

/// Everything above the map of a navigation: the next maneuver, the progress
/// of the trip, the road, the speed limit, and buttons for the voice and the
/// camera. A tap on the maneuver shows the next steps.
///
/// Put it above any map in a [Stack], with the size of the map. Gestures
/// between its parts go to the map.
///
/// {@category Widgets}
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
  /// buttons for that. Without enough space, there are none either.
  final ValueChanged<double>? onZoom,

  /// Called when the user ends the navigation. Without it, there is no button
  /// for that.
  final VoidCallback? onEnd,

  /// The parts to leave out.
  final Set<NavigationPart> hidden = const {},

  /// Widgets of your own in place of those of this package.
  final NavigationDesign design = const NavigationDesign(),

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts.
  final NavigationLabels labels = const NavigationLabels(),
}) extends StatefulWidget {
  /// Whether the panels are beside the map instead of above and below it, as
  /// on a tablet or a phone in landscape.
  static bool isWide(Size size) =>
      size.width >= 700 || (size.width >= 560 && size.width > size.height);

  static const double _panelWidth = 380;
  static const double _margin = 12;

  /// The height of a button with the space to the next one.
  static const double _buttonHeight = 48 + _margin;

  /// The height of the name of the road with the space above it.
  static const double _roadHeight = 32 + _margin;

  /// The limit for the size of the text. With more, a phone has no space for
  /// the map.
  static const double _maxTextScale = 1.3;

  /// The parts that need a route.
  static const Set<NavigationPart> _routeParts = {
    .instructions,
    .tripProgress,
    .muteButton,
  };

  static bool _hides(
    NavigationPart part, {
    required Set<NavigationPart> hidden,
    required bool isFreeDrive,
  }) => hidden.contains(part) || (isFreeDrive && _routeParts.contains(part));

  /// How much of a map of [size] the overlay covers at each side, to keep the
  /// user and the route in the rest. [safeArea] is the [MediaQueryData.padding]
  /// around the map.
  ///
  /// Pass the same [hidden] parts and [design] as to the overlay, and
  /// [NavigationController.isFreeDrive]. The panels beside the map
  /// are at the left in every language.
  static EdgeInsets coveredBy(
    Size size, {
    EdgeInsets safeArea = .zero,
    Set<NavigationPart> hidden = const {},
    NavigationDesign design = const NavigationDesign(),
    bool isFreeDrive = false,
  }) {
    double heightOf(PartDesign<NavigationData> design, double standard) =>
        switch (design) {
          CustomDesign(:final height?) => height + _margin,
          _ => standard,
        };
    bool shows(NavigationPart part) =>
        !_hides(part, hidden: hidden, isFreeDrive: isFreeDrive);
    final hasTop = shows(.instructions);
    final hasBottom = shows(.tripProgress);
    return safeArea +
        (isWide(size)
            ? .only(left: hasTop || hasBottom ? _panelWidth + 2 * _margin : 0)
            : .only(
                top: hasTop ? heightOf(design.instructions, 165) : 0,
                bottom: hasBottom ? heightOf(design.tripProgress, 80) : 0,
              ));
  }

  @override
  State<NavigationOverlay> createState() => _NavigationOverlayState();
}

class _NavigationOverlayState extends State<NavigationOverlay> {
  bool _showsSteps = false;

  bool _shows(NavigationPart part) => !NavigationOverlay._hides(
    part,
    hidden: widget.hidden,
    isFreeDrive: widget.controller.isFreeDrive,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SafeArea(
      minimum: const .all(NavigationOverlay._margin),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: NavigationOverlay._maxTextScale,
        child: ListenableBuilder(
          listenable: widget.controller,
          // With the size of the map, as in `coveredBy`.
          builder: (context, _) => _build(
            isWide: NavigationOverlay.isWide(constraints.biggest),
          ),
        ),
      ),
    ),
  );

  /// The widget for a place with several parts. The [standard] one leaves out
  /// the hidden ones itself, and one of the app is only there if it
  /// [hasParts].
  Widget _placeOf(
    PartDesign<NavigationData> design,
    Widget Function() standard, {
    required bool hasParts,
  }) => design is CustomDesign && !hasParts
      ? const SizedBox.shrink()
      : _part(design, standard)!;

  /// The widget of the app for [design], or else the [standard] one.
  Widget? _part(
    PartDesign<NavigationData> design,
    Widget? Function() standard,
  ) => switch (design) {
    StandardDesign() => standard(),
    CustomDesign(:final builder) => Builder(
      builder: (context) => builder(
        context,
        NavigationData(
          controller: widget.controller,
          isFollowing: widget.isFollowing,
          onFollowingChanged: widget.onFollowingChanged,
          onZoom: widget.onZoom,
          onEnd: widget.onEnd,
          style: widget.style,
          labels: widget.labels,
        ),
      ),
    ),
  };

  Widget _build({required bool isWide}) {
    final NavigationOverlay(:controller, :style, :labels, :design) = widget;
    final state = controller.state;
    final banner = !_shows(.instructions)
        ? null
        : _part(
            design.instructions,
            () => InstructionBanner(
              state: state,
              isRerouting: controller.isRerouting,
              isExpanded: _showsSteps && _shows(.steps),
              onExpandedChanged: _shows(.steps)
                  ? (isExpanded) => setState(() => _showsSteps = isExpanded)
                  : null,
              showsLanes: _shows(.lanes),
              style: style,
              labels: labels,
            ),
          );
    final progress = !_shows(.tripProgress)
        ? null
        : _part(
            design.tripProgress,
            () => TripProgressBar(
              state: state,
              onEnd: widget.onEnd,
              style: style,
              labels: labels,
            ),
          );
    final roadName = !_shows(.roadName) && design.roadName is CustomDesign
        ? null
        : _part(
            design.roadName,
            () => _buildGpsSignal() ?? _buildAlert() ?? _buildRoadName(),
          );

    if (isWide) {
      return Row(
        textDirection: .ltr,
        crossAxisAlignment: .start,
        children: [
          if (banner != null || progress != null)
            Padding(
              padding: const .only(right: 12),
              child: SizedBox(
                width: NavigationOverlay._panelWidth,
                child: Column(
                  mainAxisAlignment: .spaceBetween,
                  spacing: 12,
                  children: [
                    Flexible(child: banner ?? const SizedBox()),
                    ?progress,
                  ],
                ),
              ),
            ),
          LayoutBuilder(
            builder: (_, constraints) => _buildSpeeds(constraints.maxHeight),
          ),
          Expanded(
            child: Align(alignment: .bottomCenter, child: roadName),
          ),
          LayoutBuilder(
            builder: (_, constraints) => _buildButtons(constraints.maxHeight),
          ),
        ],
      );
    }
    // The steps cover the map.
    if (_showsSteps &&
        _shows(.steps) &&
        design.instructions is StandardDesign &&
        banner != null &&
        !controller.isRerouting &&
        state != null &&
        state.status == .onRoute &&
        StepList.lengthOf(state) > 0) {
      return Column(
        mainAxisAlignment: .spaceBetween,
        spacing: 12,
        children: [
          Flexible(child: banner),
          ?progress,
        ],
      );
    }
    return Column(
      spacing: 12,
      children: [
        ?banner,
        Expanded(
          child: LayoutBuilder(
            builder: (_, constraints) => _buildBelowBanner(
              constraints.maxHeight,
              roadName: roadName,
            ),
          ),
        ),
        ?progress,
      ],
    );
  }

  /// The parts on the map that fit in [height], between the panels.
  Widget _buildBelowBanner(
    double height, {
    required Widget? roadName,
  }) {
    // The buttons for the voice and the camera matter more than the road.
    final hasRoadName =
        height >=
        2 * NavigationOverlay._buttonHeight + NavigationOverlay._roadHeight;
    final left = hasRoadName ? height - NavigationOverlay._roadHeight : height;
    return Column(
      mainAxisAlignment: .spaceBetween,
      children: [
        Row(
          crossAxisAlignment: .start,
          mainAxisAlignment: .spaceBetween,
          children: [
            _buildSpeeds(left),
            _buildButtons(left),
          ],
        ),
        if (hasRoadName && roadName != null)
          Padding(
            // A map shows its attribution in this corner.
            padding: const .symmetric(horizontal: 36),
            child: Center(child: roadName),
          ),
      ],
    );
  }

  /// The buttons that fit in [height], with the most important ones first.
  Widget _buildButtons(double height) => _placeOf(
    widget.design.buttons,
    () => _buildStandardButtons(height),
    hasParts:
        _hasEndButton ||
        _shows(.muteButton) ||
        _shows(.cameraButton) ||
        _shows(.zoomButtons),
  );

  /// Whether the button that ends the drive is one of the buttons. It is in the
  /// progress of the trip otherwise.
  bool get _hasEndButton =>
      widget.controller.isFreeDrive &&
      !widget.hidden.contains(NavigationPart.tripProgress);

  Widget _buildStandardButtons(double height) {
    final NavigationOverlay(
      :controller,
      :labels,
      :isFollowing,
      :onFollowingChanged,
      :onZoom,
    ) = widget;
    final isMuted = controller.isMuted;
    final fitting =
        (height + NavigationOverlay._margin) ~/ NavigationOverlay._buttonHeight;
    final buttons = [
      if (_shows(.muteButton) && controller.onSpokenInstruction != null)
        _button(
          icon: isMuted ? .muted : .sound,
          label: isMuted ? labels.unmute : labels.mute,
          onPressed: () => controller.isMuted = !isMuted,
        ),
      if (_hasEndButton)
        if (widget.onEnd case final onEnd?)
          _button(icon: .close, label: labels.end, onPressed: onEnd),
      // There is no route to see without one.
      if (_shows(.cameraButton) &&
          onFollowingChanged != null &&
          !(controller.isFreeDrive && isFollowing))
        _button(
          icon: isFollowing ? .overview : .follow,
          label: isFollowing ? labels.overview : labels.recenter,
          onPressed: () => onFollowingChanged(!isFollowing),
        ),
    ];
    return Column(
      mainAxisSize: .min,
      spacing: NavigationOverlay._margin,
      children: [
        ...buttons.take(fitting),
        if (_shows(.zoomButtons) &&
            onZoom != null &&
            buttons.length + 2 <= fitting) ...[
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

  /// The speed limit and the speed of the user, if they fit in [height].
  Widget _buildSpeeds(double height) => _placeOf(
    widget.design.speeds,
    () => _buildStandardSpeeds(height),
    hasParts: _shows(.speed) || _shows(.speedLimit),
  );

  Widget _buildStandardSpeeds(double height) {
    final NavigationOverlay(:style, :labels) = widget;
    final state = widget.controller.state;
    final speedLimit = switch (state) {
      TripState(
        status: .onRoute,
        annotation: SegmentAnnotation(:final MaximumSpeed speedLimit),
      ) =>
        speedLimit,
      _ => null,
    };
    final speed = widget.controller.speed;
    const signHeight = SpeedLimitSign.maxHeight;
    final showsSign =
        _shows(.speedLimit) && speedLimit != null && height >= signHeight;
    final left = showsSign
        ? height - signHeight - NavigationOverlay._margin
        : height;
    return Column(
      mainAxisSize: .min,
      spacing: NavigationOverlay._margin,
      children: [
        if (showsSign)
          SpeedLimitSign(
            speedLimit: speedLimit,
            style: style.copyWith(
              speedLimitDesign:
                  style.speedLimitDesign ??
                  .forCountry(state?.route.countryAt(state.distanceOnRoute)),
            ),
            labels: labels,
          ),
        if (_shows(.speed) && speed != null && left >= Speedometer.size.height)
          Speedometer(
            speed: speed,
            speedLimit: speedLimit,
            style: style,
            labels: labels,
          ),
      ],
    );
  }

  /// A note if the locations are bad.
  Widget? _buildGpsSignal() {
    final NavigationOverlay(:controller, :style, :labels) = widget;
    final text = switch (controller.gpsSignal) {
      .weak => labels.weakGps,
      .lost => labels.noGps,
      // Without a route, there is no banner that says it.
      null when controller.isFreeDrive => labels.waitingForLocation,
      .good || .tunnel || null => null,
    };
    if (text == null || !_shows(.gpsSignal)) return null;
    return Semantics(
      liveRegion: true,
      child: _label(
        text,
        color: style.surfaceColor,
        textColor: style.onSurfaceColor,
      ),
    );
  }

  /// The traffic jam or incident ahead, with the distance until the user is
  /// there.
  Widget? _buildAlert() {
    final NavigationOverlay(:controller, :style, :labels) = widget;
    final alert = controller.currentAlert;
    final state = controller.state;
    if (!_shows(.alerts) || alert == null || state == null) return null;
    final text = labels.alert(alert);
    final distance = alert.distance - state.distanceOnRoute;
    return Semantics(
      liveRegion: true,
      // Without the distance, as screen readers say each change.
      label: text,
      excludeSemantics: true,
      child: _label(
        text,
        distance: distance > 0 ? labels.distance(distance) : null,
        color: style.alertColor,
        textColor: style.onAlertColor,
      ),
    );
  }

  /// The road that the user is on, while the map follows.
  Widget? _buildRoadName() {
    final style = widget.style;
    final state = widget.controller.state;
    if (!_shows(.roadName) ||
        !widget.isFollowing ||
        state == null ||
        state.status != .onRoute) {
      return null;
    }
    final name = state.step.roadName ?? '';
    if (name.isEmpty) return null;
    return _label(name, color: style.routeColor, textColor: style.onRouteColor);
  }

  Widget _label(
    String text, {
    required Color color,
    required Color textColor,
    String? distance,
  }) => DecoratedBox(
    decoration: BoxDecoration(color: color, borderRadius: .circular(16)),
    child: Padding(
      padding: const .symmetric(horizontal: 12, vertical: 4),
      child: DefaultTextStyle(
        style: widget.style.text(textColor, size: 14, weight: .w600),
        child: Row(
          mainAxisSize: .min,
          children: [
            Flexible(child: Text(text, maxLines: 1, overflow: .ellipsis)),
            if (distance != null) Text(' · $distance', maxLines: 1),
          ],
        ),
      ),
    ),
  );
}
