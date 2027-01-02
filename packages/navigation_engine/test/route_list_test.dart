import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';

import 'routes.dart';

void main() {
  // 1 km, and two ways around with 2 and 3 km more at 10 m/s.
  final fast = routeOf([
    [at(0, 0), at(0, 1000)],
  ]);
  NavigationRoute around(double east) => routeOf([
    [at(0, 0), at(east, 0), at(east, 1000), at(0, 1000)],
  ]);
  final slow = around(1000);
  final slower = around(1500);

  Widget list(
    NavigationRoute selected, {
    ValueChanged<NavigationRoute>? onSelected,
    VoidCallback? onStart,
    TextScaler textScaler = .noScaling,
  }) => Directionality(
    textDirection: .ltr,
    child: MediaQuery(
      data: MediaQueryData(textScaler: textScaler),
      child: Center(
        child: RouteList(
          routes: [fast, slow, slower],
          selected: selected,
          onSelected: onSelected ?? (_) {},
          onStart: onStart,
        ),
      ),
    ),
  );

  testWidgets('compares the routes with the selected one', (tester) async {
    NavigationRoute? tapped;
    var starts = 0;
    await tester.pumpWidget(list(fast, onSelected: (route) => tapped = route));
    expect(find.text('+3 min'), findsOne);
    expect(find.text('+5 min'), findsOne);
    expect(find.text('Start navigation'), findsNothing);
    await tester.tap(find.text('+3 min'));
    expect(tapped, slow);

    await tester.pumpWidget(list(slow, onStart: () => starts++));
    expect(find.text('−3 min'), findsOne);
    expect(find.text('+2 min'), findsOne);
    await tester.tap(find.text('Start navigation'));
    expect(starts, 1);
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp(r'^5 min, .*km$'))),
      isSemantics(isButton: true, isSelected: true, hasSelectedState: true),
    );
  });

  testWidgets('fits on a small screen with large text', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      list(fast, onStart: () {}, textScaler: const .linear(2)),
    );
    expect(tester.takeException(), isNull);
  });
}
