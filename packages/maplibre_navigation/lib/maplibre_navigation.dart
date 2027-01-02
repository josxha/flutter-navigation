/// Turn-by-turn navigation on a MapLibre map for Flutter.
///
/// Create a `NavigationController`, start it with a route and the locations of
/// the device, and show it with a `NavigationView`.
library;

export 'package:navigation_engine/navigation_engine.dart';

export 'src/camera_zoom.dart';
export 'src/conversions.dart';
export 'src/navigation_layer.dart';
export 'src/navigation_view.dart';
export 'src/route_preview.dart';
export 'src/route_selection_layer.dart' hide farthestPlace;
export 'src/traffic_lines.dart';
export 'src/tunnel_design.dart';
