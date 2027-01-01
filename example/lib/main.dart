import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/start_page.dart';
import 'package:navigation_example/trip_options.dart';

void main() => runApp(const ExampleApp());

/// The example app.
class const ExampleApp({super.key}) extends StatefulWidget {
  @override
  State<ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<ExampleApp> {
  /// What the user chose, or null for the language of the device.
  AppLanguage? _language;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Flutter Navigation',
    debugShowCheckedModeBanner: false,
    locale: _language?.locale,
    supportedLocales: AppLanguage.locales,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: _theme(.light),
    darkTheme: _theme(.dark),
    home: StartPage(
      onLanguageChanged: (language) => setState(() => _language = language),
    ),
  );

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: .fromSeed(
      seedColor: const Color(0xFF0B5D3B),
      brightness: brightness,
    ),
  );
}
