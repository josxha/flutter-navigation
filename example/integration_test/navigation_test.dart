import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:maplibre_navigation/src/user_arrow.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/drive/drive_view.dart';
import 'package:navigation_example/routing.dart';
import 'package:navigation_example/trip_options.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('follows the drive on the map until the arrival', (tester) async {
    final route = (await loadExampleRoutes()).first;
    final controller = NavigationController(
      requestTrafficControls: (route) async => [
        for (final type in TrafficControlType.values)
          TrafficControl(
            type: type,
            distance: route.distance - 7000 + 50.0 * type.index,
          ),
      ],
    );
    addTearDown(controller.dispose);
    controller.start(
      NavigationSession(route),
      SimulatedDrive(
        route,
        interval: const Duration(milliseconds: 50),
        speedFactor: 40,
        // The last part is enough.
        startDistance: route.distance - 8000,
      ).play(),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: NavigationView(
          controller: controller,
          tunnelDesign: const TunnelDesign(),
          // The same zoom everywhere, to compare it.
          zoom: const .fixed(17),
          // Without tiles, so that the test needs no network.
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
    NavigationStyle style() =>
        tester.widget<NavigationOverlay>(find.byType(NavigationOverlay)).style;
    expect(style(), const NavigationStyle());
    await pumpUntil('the arrival', () => controller.state?.status == .arrived);
    await tester.pump();
    expect(find.text('You have arrived'), findsOne);

    controller.stop();
    await tester.pump();
    final arrow = tester.widget<UserArrow>(find.byType(UserArrow));
    expect(arrow.user.value, isNull);
    controller.start(
      NavigationSession(
        route.copyWith(
          // Both together are long enough.
          sections: const [
            RouteSection(type: .tunnel, distance: 900, endDistance: 1180),
            RouteSection(type: .tunnel, distance: 1180, endDistance: 1400),
          ],
        ),
      ),
      SimulatedDrive(route, startDistance: 1000).play(),
    );
    await pumpUntil('the camera follows the next trip', isNearUser);
    expect(style(), NavigationStyle.dark);
    controller.stop();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('drives a car with the keyboard', (tester) async {
    final locations = StreamController<DeviceLocation>();
    final controller = NavigationController();
    addTearDown(locations.close);
    addTearDown(controller.dispose);
    final route = (await loadExampleRoutes()).first;
    controller.start(NavigationSession(route), locations.stream);
    var hasEnded = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: AppLanguage.english.locale,
        supportedLocales: AppLanguage.locales,
        home: Scaffold(
          body: DriveView(
            controller: controller,
            start: controller.route!.geometry.first,
            onLocation: locations.add,
            mapStyle: const .json('{"version":8,"sources":{},"layers":[]}'),
            zoom: const .fixed(17),
            pitch: 50,
            labels: const NavigationLabels(),
            style: const NavigationStyle(),
            hidden: const {},
            onEnd: () => hasEnded = true,
          ),
        ),
      ),
    );
    Future<void> pumpFor(Duration duration) async {
      final time = Stopwatch()..start();
      while (time.elapsed < duration) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    await pumpFor(const Duration(seconds: 2));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
    await pumpFor(const Duration(seconds: 4));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
    final driven = route.geometry.first.distanceTo(controller.state!.position);
    expect(driven, greaterThan(5));
    final camera = MapController.of(
      tester.element(find.byType(NavigationLayer)),
    ).getCamera();
    expect(
      camera.center.toGeoPoint().distanceTo(controller.state!.position),
      lessThan(60),
    );

    // The keys of the car don't press the buttons.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await pumpFor(const Duration(milliseconds: 200));
    expect(hasEnded, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('changes to the alternative that the user taps', (tester) async {
    // Both go 1 km north, one of them with a way around in the east.
    NavigationRoute routeOf(List<GeoPoint> line, double duration) =>
        NavigationRoute(
          geometry: line,
          steps: [
            RouteStep(
              startIndex: 0,
              endIndex: line.length - 1,
              duration: duration,
            ),
          ],
        );
    const start = GeoPoint(lat: 47.8, lon: 13);
    const end = GeoPoint(lat: 47.809, lon: 13);
    final route = routeOf(const [start, end], 100);
    final other = routeOf(const [
      start,
      GeoPoint(lat: 47.801, lon: 13),
      GeoPoint(lat: 47.801, lon: 13.004),
      GeoPoint(lat: 47.809, lon: 13.004),
      end,
    ], 220);
    final locations = StreamController<DeviceLocation>();
    final controller = NavigationController();
    addTearDown(locations.close);
    addTearDown(controller.dispose);
    controller.start(
      NavigationSession(route),
      locations.stream,
      alternatives: [other],
    );
    locations.add(
      DeviceLocation(
        position: start,
        accuracy: 5,
        time: DateTime(2027),
        course: 0,
      ),
    );

    Future<void> show({
      Set<NavigationPart> hidden = const {},
      ValueChanged<RouteAlternative>? onAlternativeTap,
    }) => tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: NavigationView(
          controller: controller,
          zoom: const .fixed(15),
          pitch: 0,
          alignment: .center,
          mapStyle: const .json('{"version":8,"sources":{},"layers":[]}'),
          hidden: hidden,
          onAlternativeTap: onAlternativeTap,
        ),
      ),
    );
    final label = find.bySemanticsLabel('Another route, 2 min longer');
    Future<void> tapLabel() async {
      final timeout = Stopwatch()..start();
      while (label.evaluate().isEmpty ||
          label.hitTestable().evaluate().isEmpty) {
        if (timeout.elapsed > const Duration(seconds: 20)) fail('No label');
        await tester.pump(const Duration(milliseconds: 50));
      }
      // The camera still moves.
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.tap(label);
      await tester.pump();
    }

    RouteAlternative? tapped;
    await show(onAlternativeTap: (alternative) => tapped = alternative);
    await tapLabel();
    expect(tapped?.route, other);
    expect(controller.route, route);

    await show(hidden: const {.alternatives});
    await tester.pump();
    expect(label, findsNothing);

    await show();
    await tapLabel();
    expect(controller.route, other);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('selects a route before the trip', (tester) async {
    final routes = await loadExampleRoutes();
    var selected = routes.first;
    var clicks = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: StatefulBuilder(
          builder: (context, setState) => MapLibreMap(
            options: MapOptions(
              style: const .json('{"version":8,"sources":{},"layers":[]}'),
              initCamera: .points([
                for (final route in routes)
                  for (final point in route.geometry) point.toGeographic(),
              ], margin: const .all(60)),
            ),
            onClick: (_) => clicks++,
            children: [
              RouteSelectionLayer(
                routes: routes,
                selected: selected,
                onSelected: (route) => setState(() => selected = route),
              ),
            ],
          ),
        ),
      ),
    );
    final labels = find.bySemanticsLabel(RegExp('^Another route, '));
    final timeout = Stopwatch()..start();
    while (labels.hitTestable().evaluate().length < 2) {
      if (timeout.elapsed > const Duration(seconds: 20)) fail('No labels');
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('+2 min'), findsOne);
    expect(find.text('+4 min'), findsOne);
    await tester.tap(find.text('+2 min'));
    await tester.pump();
    expect(selected, routes[1]);
    await tester.pump(const Duration(milliseconds: 500));
    // The first route is an alternative now.
    expect(find.text('−2 min'), findsOne);
    expect(clicks, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('previews the routes beside the panel', (tester) async {
    final routes = await loadExampleRoutes();
    (NavigationRoute, List<NavigationRoute>)? started;
    Future<void> show(PartDesign<RoutePreviewData> panel) => tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: RoutePreview(
          routes: routes,
          mapStyle: const .json('{"version":8,"sources":{},"layers":[]}'),
          onStart: (route, alternatives) => started = (route, alternatives),
          panel: panel,
        ),
      ),
    );
    await show(const .standard());
    Future<void> pumpUntil(String reason, bool Function() condition) async {
      final timeout = Stopwatch()..start();
      while (!condition()) {
        if (timeout.elapsed > const Duration(seconds: 20)) fail(reason);
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    final layer = find.byType(RouteSelectionLayer);
    await pumpUntil('the map', () => layer.evaluate().isNotEmpty);
    await pumpUntil('all routes are beside the panel', () {
      final map = MapController.of(tester.element(layer));
      final panel = tester.getRect(find.byType(RouteList));
      return [
        for (final route in routes)
          for (final point in route.geometry)
            map.toScreenLocation(point.toGeographic()),
      ].every(
        (place) =>
            (Offset.zero & tester.getSize(find.byType(RoutePreview))).contains(
              place,
            ) &&
            !panel.contains(place),
      );
    });
    final list = find.byType(RouteList);
    await tester.tap(
      find.descendant(of: list, matching: find.text('+2 min')),
    );
    await tester.pump();
    await tester.tap(find.text('Start navigation'));
    expect(started?.$1, routes[1]);
    expect(started?.$2, [routes[0], routes[2]]);

    await show(
      .custom(
        builder: (context, data) => GestureDetector(
          onTap: () => data.onSelected(data.routes.last),
          child: Text('${data.routes.indexOf(data.selected)}'),
        ),
      ),
    );
    await tester.tap(find.text('1'));
    await tester.pump();
    expect(find.text('2'), findsOne);
    expect(list, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('follows the user without a route', (tester) async {
    final locations = StreamController<DeviceLocation>(sync: true);
    final controller = NavigationController()..startFreeDrive(locations.stream);
    addTearDown(() {
      controller.dispose();
      unawaited(locations.close());
    });
    await tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: NavigationView(
          controller: controller,
          zoom: const .fixed(16),
          mapStyle: const .json('{"version":8,"sources":{},"layers":[]}'),
        ),
      ),
    );
    void send(double lat) => locations.add(
      DeviceLocation(
        position: GeoPoint(lat: lat, lon: 13),
        accuracy: 30,
        time: DateTime.now(),
        course: 90,
        speed: 10,
      ),
    );
    send(47);
    Future<void> pumpUntilAt(double lat) async {
      final timeout = Stopwatch()..start();
      while (true) {
        await tester.pump(const Duration(milliseconds: 50));
        final layer = find.byType(NavigationLayer).evaluate().firstOrNull;
        final map = layer == null ? null : MapController.maybeOf(layer);
        final position = map?.getCamera();
        if (position != null &&
            (position.center.lat - lat).abs() < 1e-5 &&
            (position.bearing - 90).abs() < 1) {
          return;
        }
        if (timeout.elapsed > const Duration(seconds: 20)) {
          fail('The camera is at $position');
        }
      }
    }

    await pumpUntilAt(47);
    send(47.001);
    await pumpUntilAt(47.001);
    final style = StyleController.maybeOf(
      tester.element(find.byType(UserArrow)),
    )!;
    expect(
      style.layers.whereType<FillStyleLayer>().map((layer) => layer.id),
      contains(endsWith('-accuracy')),
    );
    await tester.pumpWidget(const SizedBox());
  });
}
