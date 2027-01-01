import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/start_page.dart';

void main() => runApp(const ExampleApp());

/// The example app.
class const ExampleApp({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Flutter Navigation',
    debugShowCheckedModeBanner: false,
    theme: _theme(.light),
    darkTheme: _theme(.dark),
    home: const StartPage(),
  );

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: .fromSeed(
      seedColor: const Color(0xFF0B5D3B),
      brightness: brightness,
    ),
  );
}
