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

final routing = ValhallaService(url: Uri.parse('https://example.com/route'));
final routes = await routing.requestRoutes([start, destination]);
final route = routes.first;

final controller = NavigationController(requestRoute: routing.reroute);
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

[Routes](routing.md) explains the routing services.

## New versions

New values of enums and new variants of sealed classes don't count as breaking
changes. So add a default case if you `switch` over one of them.

## For a real trip

These parts need plugins with native code, so they are up to your app:

- **Locations**: a stream of `DeviceLocation` instead of `SimulatedDrive`
- **Voice**: a text-to-speech engine for the
  [spoken instructions](widgets.md#voice)
- **Background**: keeping the app alive while the screen is off

The [example app](https://github.com/josxha/flutter-navigation/tree/main/example)
does the first two with `geolocator` and `flutter_tts`.
