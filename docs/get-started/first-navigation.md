# First navigation

Navigate on a MapLibre map with a simulated drive.

![Navigation on a phone](../images/phone.webp){ width="280" }

## Install

```yaml
dependencies:
  maplibre_navigation: ^0.1.0-dev.1
```

Then set up [maplibre](https://maplibre.org/flutter-maplibre/) for your platforms. For another map,
use `navigation_engine` instead.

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

`example.com` stands for your server, see [Data and services](../services/index.md).

## Next steps

- Use the GPS and a voice on [a real trip](real-trip.md).
- Let the user [choose a route](../navigation/choose-route.md) first.
- Change the [colors and widgets](../design/customize.md).

## New versions

New values of enums and new variants of sealed classes don't count as breaking
changes. So add a default case if you `switch` over one of them.
