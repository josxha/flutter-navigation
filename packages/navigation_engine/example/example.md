# Example

Follow a simulated drive without a map:

```dart
import 'package:navigation_engine/navigation_engine.dart';

Future<void> main() async {
  // The address of your Valhalla server.
  final routing = ValhallaService(url: Uri.parse('https://example.com/route'));
  final routes = await routing.requestRoutes(const [
    RoutePoint(position: GeoPoint(lat: 47.8128, lon: 13.0471)),
    RoutePoint(position: GeoPoint(lat: 47.7947, lon: 13.0498)),
  ]);

  final session = NavigationSession(routes.first);
  await for (final location in SimulatedDrive(routes.first).play()) {
    final state = session.update(location);
    final meters = state.distanceToManeuver.round();
    print('$meters m: ${state.visualInstruction?.primary.text}');
  }
}
```

The [example app](https://github.com/josxha/flutter-navigation/tree/main/example) shows the widgets on a map,
and runs [in your browser](https://josxha.github.io/flutter-navigation/demo/).
