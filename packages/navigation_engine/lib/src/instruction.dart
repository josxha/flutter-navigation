/// Something to say before a maneuver.
///
/// {@category Routes}
final class const SpokenInstruction({
  /// The text for a text-to-speech engine.
  required final String text,

  /// How far before the maneuver to start speaking, in meters.
  required final double distanceBeforeManeuver,

  /// The same as Speech Synthesis Markup Language, if the service sends it.
  final String? ssml,
});

/// Something to show before a maneuver, usually as a banner.
///
/// {@category Routes}
final class const VisualInstruction({
  /// The most important part.
  required final InstructionContent primary,

  /// How far before the maneuver to show it, in meters.
  required final double distanceBeforeManeuver,

  /// Further details.
  final InstructionContent? secondary,

  /// The lanes, or the maneuver that follows right after.
  final InstructionContent? sub,
});

/// One line of a [VisualInstruction].
///
/// {@category Routes}
final class const InstructionContent({
  /// The text to show.
  required final String text,

  /// What kind of maneuver it is, for an icon.
  final ManeuverType? maneuverType,

  /// The direction of the maneuver, for an icon.
  final ManeuverModifier? maneuverModifier,

  /// How many degrees to go around a roundabout. 180 is straight on.
  final double? roundaboutDegrees,

  /// The lanes from left to right.
  final List<Lane> lanes = const [],

  /// The exit numbers, such as `8B`.
  final List<String> exitNumbers = const [],
});

/// A lane before a maneuver.
///
/// {@category Routes}
final class const Lane({
  /// Whether the lane leads along the route.
  required final bool isActive,

  /// Where the lane leads, such as `straight` and `right`.
  required final List<String> directions,

  /// The one of [directions] that the route takes.
  final String? activeDirection,
});

/// The kind of a maneuver. [ManeuverModifier] has its direction.
///
/// {@category Routes}
enum ManeuverType {
  /// A turn.
  turn('turn'),

  /// The road goes on with another name.
  newName('new name'),

  /// The start of a leg.
  depart('depart'),

  /// The end of a leg.
  arrive('arrive'),

  /// Merge into another road.
  merge('merge'),

  /// Take a ramp onto a highway.
  onRamp('on ramp'),

  /// Take a ramp off a highway.
  offRamp('off ramp'),

  /// Keep to one side where the road splits.
  fork('fork'),

  /// Turn where the road ends.
  endOfRoad('end of road'),

  /// Stay on the road.
  continue_('continue'),

  /// Enter a roundabout.
  roundabout('roundabout'),

  /// Enter a large roundabout with its own name.
  rotary('rotary'),

  /// Turn at a small roundabout that works like a junction.
  roundaboutTurn('roundabout turn'),

  /// Nothing to do, only something to know.
  notification('notification'),

  /// Leave a [roundabout].
  exitRoundabout('exit roundabout'),

  /// Leave a [rotary].
  exitRotary('exit rotary');

  const new(this.osrmName);

  /// The name in the OSRM format.
  final String osrmName;
}

/// The direction of a maneuver.
///
/// {@category Routes}
enum ManeuverModifier {
  /// Turn around.
  uTurn('uturn', 180),

  /// Turn right sharply.
  sharpRight('sharp right', 135),

  /// Turn right.
  right('right', 90),

  /// Turn right a little.
  slightRight('slight right', 45),

  /// Go straight on.
  straight('straight', 0),

  /// Turn left a little.
  slightLeft('slight left', -45),

  /// Turn left.
  left('left', -90),

  /// Turn left sharply.
  sharpLeft('sharp left', -135);

  const new(this.osrmName, this.angle);

  /// The name in the OSRM format.
  final String osrmName;

  /// The angle of the turn in degrees, clockwise from straight on.
  final double angle;
}
