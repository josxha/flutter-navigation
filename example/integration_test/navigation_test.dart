import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:maplibre_navigation/src/user_arrow.dart';
import 'package:navigation_example/routing.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('follows the drive on the map until the arrival', (tester) async {
    final route = await loadExampleRoute();
    final controller = NavigationController();
    addTearDown(controller.dispose);
    controller.start(
      NavigationSession(route),
      SimulatedDrive(
        route,
        interval: const Duration(milliseconds: 50),
        speedFactor: 40,
      ).play(),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: NavigationView(
          controller: controller,
          // Without tiles, so that the test needs no network.
          // The same zoom everywhere, to compare it.
          zoom: const .fixed(17),
          mapStyle: const .json('{"version":8,"sources":{},"layers":[]}'),
        ),
      ),
    );

    MapController map() =>
        MapController.of(tester.element(find.byType(NavigationLayer)));
    Future<void> pumpUntil(String reason, bool Function() condition) async {
      final timeout = Stopwatch()..start();
      while (!condition()) {
        if (timeout.elapsed > const Duration(seconds: 60)) {
          fail(
            'Timeout: $reason. ${controller.state?.position}, '
            '${map().getCamera()}',
          );
        }
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    // The camera is within 200 m of the user, who drives 240 m per second.
    bool isNearUser() {
      final user = controller.state?.position;
      if (user == null || find.byType(NavigationLayer).evaluate().isEmpty) {
        return false;
      }
      final camera = map().getCamera();
      return camera.zoom > 16.5 &&
          camera.pitch > 40 &&
          (camera.center.lat - user.lat).abs() < 0.002 &&
          (camera.center.lon - user.lon).abs() < 0.003;
    }

    // A tap stops the camera on its way to the user.
    await pumpUntil(
      'the map',
      () => find.byType(NavigationLayer).evaluate().isNotEmpty,
    );
    await tester.tapAt(tester.getCenter(find.byType(NavigationView)));
    await pumpUntil('the camera follows', isNearUser);
    await tester.tap(find.bySemanticsLabel('Zoom in'));
    await pumpUntil(
      'the camera follows closer',
      () => isNearUser() && map().getCamera().zoom > 17.9,
    );
    await tester.tap(find.bySemanticsLabel('Show the whole route'));
    await pumpUntil('the whole route', () => map().getCamera().zoom < 15);
    await pumpUntil('the camera is flat', () => map().getCamera().pitch < 1);
    await tester.tap(find.bySemanticsLabel('Follow my location'));
    await pumpUntil('the camera follows again', isNearUser);
    await pumpUntil('the arrival', () => controller.state?.status == .arrived);
    await tester.pump();
    expect(find.text('You have arrived'), findsOne);

    controller.stop();
    await tester.pump();
    final arrow = tester.widget<UserArrow>(find.byType(UserArrow));
    expect(arrow.user.value, isNull);
    controller.start(
      NavigationSession(route),
      SimulatedDrive(route, startDistance: 1000).play(),
    );
    await pumpUntil('the camera follows the next trip', isNearUser);
    controller.stop();
    await tester.pumpWidget(const SizedBox());
  });
}
