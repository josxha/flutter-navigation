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
  List<GeoPoint> stops() => [for (final stop in editor.stops) stop.position];

  void setUpTrip() {
    answer = (stops) => [routeOver(stops)];
    final locations = StreamController<DeviceLocation>(sync: true);
    controller =
        NavigationController(
          requestRoute: (_, waypoints) async =>
              answer([for (final stop in waypoints) stop.position]),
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
    unawaited(editor.add(added));
    // They are visible before the route is there.
    expect(stops(), [added, first, second, end]);
    expect(editor.isLoading, isTrue);
    // The next change is on top of it.
    await editor.move(0, 3);
    expect(editor.isLoading, isFalse);
    expect(stops(), [first, second, end, added]);
    await editor.removeAt(3);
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
    await tester.pumpAndSettle();
    expect(stops(), [second, end]);

    answer = (_) => const [];
    await tester.tap(find.byTooltip('Remove').first);
    await tester.pumpAndSettle();
    expect(find.text('There is no route between these points.'), findsOne);
    expect(stops(), [second, end]);

    answer = (_) => throw const RoutingException('down');
    await editor.add(first);
    await tester.pumpAndSettle();
    expect(find.textContaining('down'), findsOne);
    await tester.timedDrag(
      find.byIcon(Icons.drag_handle).first,
      const Offset(0, 90),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(stops(), [second, end]);

    answer = (stops) => [routeOver(stops)];
    await tester.timedDrag(
      find.byIcon(Icons.drag_handle).first,
      const Offset(0, 90),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(stops(), [end, second]);
    expect(find.textContaining('down'), findsNothing);
    controller.stop();
  });
}
