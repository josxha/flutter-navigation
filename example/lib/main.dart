import 'package:maplibre/maplibre.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const ExampleApp());

/// The example app.
class const ExampleApp({
  super.key,

  /// The map. Tests replace it.
  final Widget map = const MapLibreMap(
    options: MapOptions(
      initCamera: .position(
        center: Geographic(lon: 13.045, lat: 47.8),
        zoom: 13,
      ),
      style: .url(
        'https://tiles.versatiles.org/assets/styles/colorful/style.json',
      ),
    ),
  ),
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Flutter Navigation',
    debugShowCheckedModeBanner: false,
    theme: _theme(.light),
    darkTheme: _theme(.dark),
    home: Scaffold(
      appBar: AppBar(title: const Text('Flutter Navigation')),
      body: map,
    ),
  );

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: .fromSeed(
      seedColor: const Color(0xFF0B5D3B),
      brightness: brightness,
    ),
  );
}
