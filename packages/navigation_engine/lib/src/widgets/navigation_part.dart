/// A part of the navigation that an app can hide.
///
/// {@category Widgets}
enum NavigationPart {
  /// The next maneuver, at the top.
  instructions,

  /// The lanes to take.
  lanes,

  /// The list of the next steps, which a tap on the maneuver shows.
  steps,

  /// The time and distance left, and the button that ends the navigation.
  tripProgress,

  /// The speed limit, if the routing service sends it.
  speedLimit,

  /// The speed of the user, if the device knows it.
  speed,

  /// The name of the road.
  roadName,

  /// The note that the GPS is weak or lost, in place of the name of the road.
  gpsSignal,

  /// The traffic jam or the incident ahead, in place of the name of the road.
  alerts,

  /// The button for the voice.
  muteButton,

  /// The button that switches between the user and the whole route.
  cameraButton,

  /// The buttons that zoom.
  zoomButtons,

  /// The arrow of the user on the map.
  user,

  /// The circle around the user that shows how accurate the location is. It is
  /// also hidden without the [user].
  accuracy,

  /// The arrow on the route at the next maneuver.
  turnArrow,

  /// The other color of the route behind the user.
  traveledRoute,

  /// The traffic on the route, if the routing service sends it.
  traffic,

  /// The traffic lights and signs on the map.
  trafficControls,

  /// The other routes on the map.
  alternatives,
}
