import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/app_texts.dart';
import 'package:navigation_example/start_panel.dart';
import 'package:navigation_example/trip_options.dart';

void main() {
  for (final language in AppLanguage.values) {
    testWidgets('the options fit on a phone in ${language.label}', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 1600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      AppLanguage? chosen;
      await tester.pumpWidget(
        MaterialApp(
          locale: language.locale,
          supportedLocales: AppLanguage.locales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: StartPanel(
              settings: TripSettings(
                map: .colorful,
                locationSource: .drive,
                language: language,
              ),
              onChanged: (_) {},
              onLanguageChanged: (language) => chosen = language,
              onUseDeviceLocation: (_) {},
              route: null,
              elevations: null,
              isLoading: false,
              message: null,
              onCloseMessage: () {},
              onStart: () {},
              onStartFreeDrive: () {},
            ),
          ),
        ),
      );
      expect(find.text(language.texts.driveHint), findsOne);
      await tester.tap(find.byType(DropdownMenu<AppLanguage>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Polski').hitTestable().last);
      await tester.pumpAndSettle();
      expect(chosen, AppLanguage.polish);
    });
  }
}
