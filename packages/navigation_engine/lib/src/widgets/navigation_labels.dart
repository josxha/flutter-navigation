import 'package:flutter/foundation.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/segment_annotation.dart';

/// The units of the distances and speeds that the widgets show.
enum DistanceUnits {
  /// Kilometers and meters.
  metric,

  /// Miles and feet.
  imperial,
}

/// The texts of the widgets in English.
///
/// Extend it to translate them or to format numbers differently. The
/// instructions come from the routing service, which usually takes a language.
@immutable
class const NavigationLabels({
  /// The units of [distance] and [speed].
  final DistanceUnits units = .metric,
}) {
  /// Shown in place of the instruction after the arrival.
  String get arrived => 'You have arrived';

  /// Shown in place of the instruction for the end of the route, if the routing
  /// service sends no text for it.
  String get destination => 'Your destination';

  /// Shown below the instruction for a roundabout, if the routing service sends
  /// no text there.
  String roundaboutExit(int number) => 'Exit $number';

  /// The text for a maneuver with [content], which the step [next] starts with.
  String instruction(InstructionContent? content, RouteStep? next) {
    final text = content?.text ?? next?.instruction ?? next?.roadName ?? '';
    final type = content?.maneuverType ?? next?.maneuverType;
    return text.isEmpty && type == .arrive ? destination : text;
  }

  /// What screen readers say for the arrow of a maneuver, or an empty text if
  /// the [instruction] is enough.
  String maneuver(ManeuverType? type, ManeuverModifier? modifier) =>
      switch (type) {
        .arrive || .depart => '',
        .roundabout || .rotary || .roundaboutTurn => 'Roundabout',
        .fork || .merge || .onRamp || .offRamp => switch (modifier) {
          .slightLeft || .left || .sharpLeft => 'Keep left',
          .slightRight || .right || .sharpRight => 'Keep right',
          _ => 'Go straight on',
        },
        _ => switch (modifier) {
          .uTurn => 'Turn around',
          .sharpRight => 'Turn right sharply',
          .right => 'Turn right',
          .slightRight => 'Turn right slightly',
          .straight => 'Go straight on',
          .slightLeft => 'Turn left slightly',
          .left => 'Turn left',
          .sharpLeft => 'Turn left sharply',
          null => '',
        },
      };

  /// What screen readers say for [lanes], or an empty text if there are none to
  /// take.
  String lanes(List<Lane> lanes) {
    final active = [
      for (final (index, lane) in lanes.indexed)
        if (lane.isActive) index + 1,
    ];
    return switch (active) {
      [] => '',
      [final lane] => 'Lane $lane of ${lanes.length}',
      _ => 'Lanes ${active.join(', ')} of ${lanes.length}',
    };
  }

  /// What screen readers say for the maneuver with [content], which the step
  /// [next] starts with: the [maneuver] and the [instruction].
  String announcement(InstructionContent? content, RouteStep? next) => [
    maneuver(
      content?.maneuverType ?? next?.maneuverType,
      content?.maneuverModifier ?? next?.maneuverModifier,
    ),
    instruction(content, next),
  ].where((text) => text.isNotEmpty).join(', ');

  /// Shown while a new route is on its way.
  String get rerouting => 'Finding a new route';

  /// Shown while the user is off the route and no new one is on its way.
  String get offRoute => 'Return to the route';

  /// Shown before the first location.
  String get waitingForLocation => 'Waiting for your location';

  /// The button that ends the navigation.
  String get end => 'End navigation';

  /// The button that turns the voice off.
  String get mute => 'Mute the voice';

  /// The button that turns the voice on.
  String get unmute => 'Unmute the voice';

  /// The button that shows the whole route.
  String get overview => 'Show the whole route';

  /// The button that follows the user again.
  String get recenter => 'Follow my location';

  /// The button that zooms in.
  String get zoomIn => 'Zoom in';

  /// The button that zooms out.
  String get zoomOut => 'Zoom out';

  /// The instruction, which shows the next steps.
  String get showSteps => 'Show the next steps';

  /// The instruction, which hides the next steps.
  String get hideSteps => 'Hide the next steps';

  /// On the American speed limit sign, and for screen readers.
  String get speedLimit => 'Speed limit';

  /// The unit of [speed], for screen readers.
  String get speedUnit => switch (units) {
    DistanceUnits.metric => 'km/h',
    DistanceUnits.imperial => 'mph',
  };

  /// The number of a [speed] in [units].
  int speed(MaximumSpeed speed) => speed.valueIn(switch (units) {
    DistanceUnits.metric => .kilometersPerHour,
    DistanceUnits.imperial => .milesPerHour,
  }).round();

  /// A distance of [meters].
  String distance(double meters) {
    final (small, perSmall, large, perLarge) = switch (units) {
      DistanceUnits.metric => ('m', 1.0, 'km', 1000.0),
      DistanceUnits.imperial => ('ft', 0.3048, 'mi', 1609.344),
    };
    // Small units up to 950 m or 950 ft.
    final count = meters / perSmall;
    final step = count < 300 ? 10 : 50;
    final rounded = (count / step).round() * step;
    if (rounded < 1000) return '$rounded $small';
    final largeCount = meters / perLarge;
    return '${largeCount.toStringAsFixed(largeCount < 9.95 ? 1 : 0)} $large';
  }

  /// A time span, such as the rest of the trip.
  String duration(Duration duration) {
    final minutes = (duration.inSeconds / 60).ceil();
    return minutes < 60
        ? '$minutes min'
        : '${minutes ~/ 60} h ${minutes % 60} min';
  }

  /// A time of day, such as the one of the arrival.
  String time(DateTime time, {required bool use24HourFormat}) {
    final minute = time.minute.toString().padLeft(2, '0');
    if (use24HourFormat) return '${time.hour}:$minute';
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    return '$hour:$minute ${time.hour < 12 ? 'AM' : 'PM'}';
  }
}
