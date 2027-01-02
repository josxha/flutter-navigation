import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/route_editor.dart';
import 'package:navigation_example/route_editor_card.dart';

void main() {
  const start = GeoPoint(lat: 47.80, lon: 13);
  const first = GeoPoint(lat: 47.81, lon: 13);
  const second = GeoPoint(lat: 47.82, lon: 13);
  const end = GeoPoint(lat: 47.83, lon: 13);
  const added = GeoPoint(lat: 47.805, lon: 13);

  NavigationRoute routeOver(List<GeoPoint> stops) => NavigationRoute(
    geometry: [start, ...stops],
    steps: [RouteStep(startIndex: 0, endIndex: stops.length, duration: 300)],
    waypoints: [
      for (final (index, stop) in [start, ...stops].indexed)
        Waypoint(position: stop, index: index),
    ],
  );

  late NavigationController controller;
  late RouteEditor editor;
  late List<NavigationRoute> Function(List<GeoPoint> stops) answer;
  late StreamController<DeviceLocation> locations;
  late int requests;
  List<GeoPoint> stops() => [for (final stop in editor.stops) stop.position];

  void setUpTrip() {
    answer = (stops) => [routeOver(stops)];
    requests = 0;
    locations = StreamController<DeviceLocation>(sync: true);
    controller =
        NavigationController(
          requestRoute: (_, waypoints) async {
            requests++;
            return answer([for (final stop in waypoints) stop.position]);
          },
        )..start(
          NavigationSession(routeOver(const [first, second, end])),
          locations.stream,
        );
    locations.add(
      DeviceLocation(position: start, accuracy: 5, time: DateTime(2027)),
    );
    editor = RouteEditor(controller);
    addTearDown(() {
      editor.dispose();
      controller.dispose();
      unawaited(locations.close());
    });
  }

  testWidgets('adds, moves and removes stops', (tester) async {
    setUpTrip();
    expect(stops(), [first, second, end]);
    editor.add(added);
    // They are visible before the route is there.
    expect(stops(), [added, first, second, end]);
    expect(editor.isLoading, isTrue);
    // The next change is on top of it.
    await tester.pump(const Duration(milliseconds: 900));
    editor.move(0, 3);
    await tester.pump(const Duration(milliseconds: 900));
    expect(requests, 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(requests, 1);
    expect(editor.isLoading, isFalse);
    expect(stops(), [first, second, end, added]);
    editor.removeAt(3);
    await tester.pump(const Duration(seconds: 1));
    expect(stops(), [first, second, end]);
    expect(controller.route!.geometry, [start, first, second, end]);
    controller.stop();
  });

  testWidgets('shows the stops and why a change failed', (tester) async {
    setUpTrip();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RouteEditorCard(
            editor: editor,
            controller: controller,
            onClose: () {},
          ),
        ),
      ),
    );
    expect(find.text('Stop 1'), findsOne);
    expect(find.text('Destination'), findsOne);
    await tester.tap(find.byTooltip('Remove').first);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(stops(), [second, end]);

    answer = (_) => const [];
    editor.add(added);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('There is no route between these points.'), findsOne);
    expect(editor.isLoading, isFalse);
    // The user can remove what is wrong, and keeps the rest.
    expect(stops(), [added, second, end]);
    answer = (_) => throw const RoutingException('down');
    await tester.timedDrag(
      find.byIcon(Icons.drag_handle).first,
      const Offset(0, 90),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.textContaining('down'), findsOne);
    expect(stops(), [second, added, end]);

    answer = (stops) => [routeOver(stops)];
    await tester.tap(find.byTooltip('Remove').at(1));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.textContaining('down'), findsNothing);
    expect(stops(), [second, end]);
    expect(controller.route!.geometry, [start, second, end]);
    controller.stop();
  });

  testWidgets('leaves out a stop that the user reached meanwhile', (
    tester,
  ) async {
    setUpTrip();
    answer = (_) => const [];
    editor.add(added);
    await tester.pump(const Duration(seconds: 1));
    expect(editor.error, isNotNull);
    for (var lat = 47.8; lat < 47.812; lat += 0.001) {
      locations.add(
        DeviceLocation(
          position: GeoPoint(lat: lat, lon: 13),
          accuracy: 5,
          time: DateTime(2027).add(Duration(seconds: (lat * 1000).round())),
        ),
      );
    }
    expect(stops(), [added, second, end]);
    editor.discardFailed();
    expect(stops(), [second, end]);
    expect(editor.error, isNull);
    controller.stop();
  });

  testWidgets('fits on a phone in landscape after an error', (tester) async {
    setUpTrip();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 380,
            height: 180,
            child: RouteEditorCard(
              editor: editor,
              controller: controller,
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    answer = (_) => throw RoutingException('The server is down. ' * 10);
    editor.add(added);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Destination'),
      50,
      scrollable: find.byType(Scrollable).first,
    );
    controller.stop();
  });
}
