# Example

```dart
import 'package:flutter/widgets.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';

/// Drives along a route in a simulation.
class NavigationScreen extends StatefulWidget {
  const NavigationScreen({
    required this.start,
    required this.destination,
    super.key,
  });

  final GeoPoint start;
  final GeoPoint destination;

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  // The address of your Valhalla server.
  final _routing = ValhallaService(url: Uri.parse('https://example.com/route'));
  late final _controller = NavigationController(requestRoute: _routing.reroute);

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final routes = await _routing.requestRoutes([
      RoutePoint(position: widget.start),
      RoutePoint(position: widget.destination),
    ]);
    if (!mounted) return;
    _controller.start(
      NavigationSession(routes.first),
      SimulatedDrive(routes.first).play(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NavigationView(
    controller: _controller,
    mapStyle: const .url(
      'https://tiles.versatiles.org/assets/styles/colorful/style.json',
    ),
    onEnd: () => Navigator.of(context).pop(),
  );
}
```

The [example app](https://github.com/josxha/flutter-navigation/tree/main/example) shows everything else,
and runs [in your browser](https://josxha.github.io/flutter-navigation/demo/).
