/// How well the device knows where the user is.
///
/// {@category Navigation}
enum GpsSignal {
  /// The locations arrive, and are accurate enough.
  good,

  /// The locations arrive, but are too inaccurate to use, such as between high
  /// buildings.
  weak,

  /// No locations arrive, such as in a building.
  lost,

  /// The same as [lost] or [weak], but the route is in a tunnel there. So it is
  /// no reason to worry, and the widgets don't show it.
  tunnel,
}
