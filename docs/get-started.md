# Get started

Navigate on a MapLibre map with a simulated drive.

## Install

There is no release on pub.dev yet, so use the packages from git:

```yaml
dependencies:
  maplibre_navigation:
    git:
      url: https://github.com/josxha/flutter-navigation
      path: packages/maplibre_navigation

dependency_overrides:
  navigation_engine:
    git:
      url: https://github.com/josxha/flutter-navigation
      path: packages/navigation_engine
```

Then set up [maplibre](https://maplibre.org/flutter-maplibre/) for your platforms.

## Navigate

```dart
import 'package:maplibre_navigation/maplibre_navigation.dart';

// The response of a routing service.
final route = NavigationRoute.parseOsrm(response).first;

final controller = NavigationController();
controller.start(NavigationSession(route), SimulatedDrive(route).play());

// In a build method:
NavigationView(
  controller: controller,
  mapStyle: const .url(
    'https://tiles.versatiles.org/assets/styles/colorful/style.json',
  ),
  onEnd: () => Navigator.of(context).pop(),
)
```

[Engine](engine.md#get-a-route) explains what to request from the routing service.

## For a real trip

These parts are up to your app, so that the packages need no plugins:

- **Locations**: a stream of `DeviceLocation` instead of `SimulatedDrive`
- **Routes**: requests to a routing service, also when the user
  [leaves the route](widgets.md#a-new-route)
- **Voice**: a text-to-speech engine for the
  [spoken instructions](widgets.md#voice)
- **Background**: keeping the app alive while the screen is off

The [example app](https://github.com/josxha/flutter-navigation/tree/main/example)
does the first three with `geolocator`, `http` and `flutter_tts`.
