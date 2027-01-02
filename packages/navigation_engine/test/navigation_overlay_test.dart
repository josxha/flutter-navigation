import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';

import 'routes.dart';

void main() {
  for (final size in const [Size(360, 640), Size(640, 360), Size(1100, 500)]) {
    testWidgets('shows the trip on a screen of $size', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final locations = StreamController<DeviceLocation>();
      final controller = NavigationController(onSpokenInstruction: (_) {});
      addTearDown(() {
        controller.dispose();
        unawaited(locations.close());
      });
      final following = <bool>[];
      final zooms = <double>[];
      await tester.pumpWidget(
        Directionality(
          textDirection: .ltr,
          child: MediaQuery.fromView(
            view: tester.view,
            child: NavigationOverlay(
              controller: controller,
              onFollowingChanged: following.add,
              onZoom: zooms.add,
              onEnd: controller.stop,
            ),
          ),
        ),
      );
      expect(find.text('Waiting for your location'), findsOne);

      controller.start(NavigationSession(northAndEast), locations.stream);
      locations.add(location(at(0, 0), speed: 10));
      await tester.pump();
      await tester.pump();
      expect(find.text('East Road'), findsOne);
      expect(find.text('North Road'), findsOne);

      // The panels are in the area that the overlay says it covers.
      final free = NavigationOverlay.coveredBy(
        size,
      ).deflateRect(Offset.zero & size);
      expect(
        tester.getRect(find.byType(TripProgressBar)).overlaps(free),
        isFalse,
      );

      expect(find.bySemanticsLabel('Speed limit 50 km/h'), findsOne);
      expect(find.bySemanticsLabel('Your speed 36 km/h'), findsOne);
      await tester.tap(find.bySemanticsLabel('Zoom in'));
      await tester.tap(find.bySemanticsLabel('Zoom out'));
      expect(zooms, [1, -1]);

      await tester.tap(find.text('East Road'));
      await tester.pump();
      expect(find.text('Arrive'), findsOne);
      await tester.tap(find.text('East Road'));
      await tester.pump();
      expect(find.text('Arrive'), findsNothing);

      await tester.tap(find.bySemanticsLabel('Mute the voice'));
      await tester.pump();
      expect(controller.isMuted, isTrue);
      expect(find.bySemanticsLabel('Unmute the voice'), findsOne);
      await tester.tap(find.bySemanticsLabel('Show the whole route'));
      expect(following, [false]);
      await tester.tap(find.bySemanticsLabel('End navigation'));
      expect(controller.route, isNull);
    });
  }

  for (final direction in TextDirection.values) {
    for (final size in const [
      Size(360, 640),
      Size(375, 667),
      Size(540, 360),
      Size(640, 360),
      Size(800, 360),
      Size(1100, 500),
    ]) {
      testWidgets('fits on $size with large text, $direction', (tester) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final controller = NavigationController(onSpokenInstruction: (_) {})
          ..start(
            NavigationSession(northAndEast)..update(location(at(0, 0))),
            const Stream.empty(),
          );
        await tester.pumpWidget(
          Directionality(
            textDirection: direction,
            child: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const .linear(2),
              ),
              child: NavigationOverlay(
                controller: controller,
                onFollowingChanged: (_) {},
                onZoom: (_) {},
                onEnd: () {},
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final covered = NavigationOverlay.coveredBy(size);
        if (covered.left > 0) {
          expect(
            tester.getRect(find.byType(InstructionBanner)).right,
            lessThanOrEqualTo(covered.left),
          );
        }
        controller.dispose();
      });
    }
  }

  for (final size in const [Size(360, 640), Size(1100, 500)]) {
    testWidgets('hides each part on $size', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = NavigationController(onSpokenInstruction: (_) {})
        ..start(
          NavigationSession(northAndEast),
          Stream.value(location(at(0, 0), speed: 10)),
        );
      addTearDown(controller.dispose);
      await tester.pump();
      Future<void> pump(Set<NavigationPart> hidden) => tester.pumpWidget(
        Directionality(
          textDirection: .ltr,
          child: MediaQuery.fromView(
            view: tester.view,
            child: NavigationOverlay(
              controller: controller,
              onFollowingChanged: (_) {},
              onZoom: (_) {},
              onEnd: () {},
              hidden: hidden,
            ),
          ),
        ),
      );
      final finders = {
        NavigationPart.instructions: find.byType(InstructionBanner),
        NavigationPart.tripProgress: find.byType(TripProgressBar),
        NavigationPart.speedLimit: find.byType(SpeedLimitSign),
        NavigationPart.speed: find.byType(Speedometer),
        NavigationPart.roadName: find.text('North Road'),
        NavigationPart.muteButton: find.bySemanticsLabel('Mute the voice'),
        NavigationPart.cameraButton: find.bySemanticsLabel(
          'Show the whole route',
        ),
        NavigationPart.zoomButtons: find.bySemanticsLabel('Zoom in'),
      };
      for (final MapEntry(key: part, value: finder) in finders.entries) {
        await pump(const {});
        expect(finder, findsOne, reason: part.name);
        await pump({part});
        expect(finder, findsNothing, reason: part.name);
      }
      final banner = find.byType(InstructionBanner);
      await pump(const {.steps});
      expect(
        tester.widget<InstructionBanner>(banner).onExpandedChanged,
        isNull,
      );
      await pump(const {.lanes});
      expect(tester.widget<InstructionBanner>(banner).showsLanes, isFalse);
      await pump(NavigationPart.values.toSet());
      expect(tester.takeException(), isNull);
      expect(
        NavigationOverlay.coveredBy(
          size,
          hidden: NavigationPart.values.toSet(),
        ),
        EdgeInsets.zero,
      );
    });
  }

  for (final size in const [Size(360, 640), Size(1100, 500)]) {
    testWidgets('shows a drive without a route on $size', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final locations = StreamController<DeviceLocation>(sync: true);
      final controller = NavigationController(onSpokenInstruction: (_) {})
        ..startFreeDrive(locations.stream);
      addTearDown(() {
        controller.dispose();
        unawaited(locations.close());
      });
      Future<void> show({
        bool isFollowing = true,
        Set<NavigationPart> hidden = const {},
        NavigationDesign design = const NavigationDesign(),
      }) => tester.pumpWidget(
        Directionality(
          textDirection: .ltr,
          child: MediaQuery.fromView(
            view: tester.view,
            child: NavigationOverlay(
              controller: controller,
              isFollowing: isFollowing,
              onFollowingChanged: (_) {},
              onEnd: controller.stop,
              hidden: hidden,
              design: design,
            ),
          ),
        ),
      );
      await show();
      expect(
        find.text(const NavigationLabels().waitingForLocation),
        findsOne,
      );
      expect(
        NavigationOverlay.coveredBy(size, isFreeDrive: true),
        EdgeInsets.zero,
      );
      locations.add(location(at(0, 0), speed: 10));
      await tester.pump();
      expect(find.byType(InstructionBanner), findsNothing);
      expect(find.byType(TripProgressBar), findsNothing);
      expect(find.byType(NavigationButton), findsOne);
      expect(find.bySemanticsLabel('Your speed 36 km/h'), findsOne);
      await show(isFollowing: false);
      expect(find.byType(NavigationButton), findsExactly(2));

      locations.add(location(at(0, 0), accuracy: 90));
      await tester.pump();
      expect(find.text('Weak GPS signal'), findsOne);
      await show(hidden: const {.gpsSignal});
      expect(find.text('Weak GPS signal'), findsNothing);

      // The user can end the drive without the other buttons.
      const others = {NavigationPart.cameraButton, NavigationPart.zoomButtons};
      final design = NavigationDesign(
        buttons: .custom(builder: (_, _) => const Text('buttons')),
      );
      await show(hidden: others, design: design);
      expect(find.text('buttons'), findsOne);
      await show(hidden: {...others, .tripProgress}, design: design);
      expect(find.text('buttons'), findsNothing);
      await show(hidden: others);
      await tester.tap(find.bySemanticsLabel(const NavigationLabels().end));
      await tester.pump();
      expect(controller.isFreeDrive, isFalse);
      expect(find.byType(InstructionBanner), findsOne);
    });
  }

  testWidgets('shows widgets of the app in its places', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final locations = StreamController<DeviceLocation>();
    final controller = NavigationController()
      ..start(NavigationSession(northAndEast), locations.stream);
    addTearDown(() {
      controller.dispose();
      unawaited(locations.close());
    });
    var ends = 0;
    PartDesign<NavigationData> custom(String name) => .custom(
      height: 50,
      builder: (context, data) => GestureDetector(
        onTap: data.onEnd,
        child: SizedBox(
          height: 50,
          child: Text('$name ${data.state?.distanceRemaining.round()}'),
        ),
      ),
    );
    Future<void> show({
      required NavigationDesign design,
      Set<NavigationPart> hidden = const {},
    }) => tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: MediaQuery.fromView(
          view: tester.view,
          child: NavigationOverlay(
            controller: controller,
            onEnd: () => ends++,
            design: design,
            hidden: hidden,
          ),
        ),
      ),
    );
    final design = NavigationDesign(
      instructions: custom('a'),
      tripProgress: custom('b'),
      speeds: custom('c'),
      buttons: custom('d'),
      roadName: custom('e'),
    );
    await show(design: design);
    locations.add(location(at(0, 0), speed: 10));
    await tester.pump();
    await tester.pump();
    for (final name in ['a', 'b', 'c', 'd', 'e']) {
      expect(find.text('$name 2000'), findsOne);
    }
    expect(find.byType(InstructionBanner), findsNothing);
    expect(find.byType(TripProgressBar), findsNothing);
    await tester.tap(find.text('b 2000'));
    expect(ends, 1);
    expect(
      NavigationOverlay.coveredBy(const Size(360, 640), design: design),
      const EdgeInsets.only(top: 62, bottom: 62),
    );

    await show(design: design, hidden: const {.speed, .muteButton});
    expect(find.text('c 2000'), findsOne);
    expect(find.text('d 2000'), findsOne);
    await show(
      design: design,
      hidden: const {
        .speed,
        .speedLimit,
        .muteButton,
        .cameraButton,
        .zoomButtons,
      },
    );
    expect(find.text('c 2000'), findsNothing);
    expect(find.text('d 2000'), findsNothing);

    await show(
      design: NavigationDesign(tripProgress: custom('b')),
      hidden: const {.tripProgress},
    );
    expect(find.text('b 2000'), findsNothing);
    expect(find.byType(InstructionBanner), findsOne);
    controller.stop();
  });

  testWidgets('has the layout of coveredBy next to a notch', (tester) async {
    const size = Size(592, 360);
    const notch = EdgeInsets.only(top: 24, right: 48);
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = NavigationController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: size, padding: notch),
          child: NavigationOverlay(controller: controller),
        ),
      ),
    );
    expect(
      tester.getRect(find.byType(InstructionBanner)).right,
      lessThan(NavigationOverlay.coveredBy(size, safeArea: notch).left),
    );
  });

  testWidgets('fits on a small screen with many steps', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 500)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final locations = StreamController<DeviceLocation>();
    final controller = NavigationController(onSpokenInstruction: (_) {});
    addTearDown(locations.close);
    final first = northAndEast.steps.first;
    final geometry = [for (var i = 0; i < 53; i++) at(0, i * 1000)];
    controller.start(
      NavigationSession(
        NavigationRoute(
          geometry: geometry,
          steps: [
            first,
            for (var i = 1; i < 52; i++)
              RouteStep(
                startIndex: i,
                endIndex: i + 1,
                duration: 100,
                instruction: 'Turn right',
              ),
            const RouteStep(
              startIndex: 52,
              endIndex: 52,
              duration: 0,
              instruction: 'Arrive',
            ),
          ],
        ),
      ),
      locations.stream,
    );
    locations.add(location(at(0, 0)));
    await tester.pump();
    await tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: MediaQuery.fromView(
          view: tester.view,
          child: NavigationOverlay(
            controller: controller,
            onFollowingChanged: (_) {},
            onZoom: (_) {},
            onEnd: () {},
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Zoom in'), findsNothing);

    await tester.tap(find.text('East Road'));
    await tester.pump();
    expect(find.text('Turn right'), findsWidgets);
    expect(find.text('Arrive'), findsNothing);
    await tester.drag(find.byType(StepList), const Offset(0, -5000));
    await tester.pump();
    expect(find.text('Arrive'), findsOne);
    controller.stop();
  });

  testWidgets('shows what is ahead in place of the road', (tester) async {
    final locations = StreamController<DeviceLocation>(sync: true);
    final controller = NavigationController(
      findAlerts: (_) => const [
        CustomAlert(distance: 600, endDistance: 800, text: 'Ferry'),
      ],
    )..start(NavigationSession(northAndEast), locations.stream);
    addTearDown(() {
      controller.dispose();
      unawaited(locations.close());
    });
    Future<void> show({Set<NavigationPart> hidden = const {}}) =>
        tester.pumpWidget(
          Directionality(
            textDirection: .ltr,
            child: MediaQuery.fromView(
              view: tester.view,
              child: NavigationOverlay(controller: controller, hidden: hidden),
            ),
          ),
        );
    locations.add(location(at(0, 100), speed: 10));
    await show();
    expect(find.text('Ferry'), findsOne);
    expect(find.text(' · 500 m'), findsOne);
    expect(find.bySemanticsLabel('Ferry'), findsOne);
    expect(find.text('North Road'), findsNothing);
    await show(hidden: const {.alerts});
    expect(find.text('North Road'), findsOne);
    await show();
    locations.add(location(at(0, 700), speed: 10));
    await tester.pump();
    expect(find.text('Ferry'), findsOne);
    expect(find.textContaining(RegExp('^ · ')), findsNothing);
    locations.add(location(at(0, 700), accuracy: 80));
    await tester.pump();
    expect(find.text('Weak GPS signal'), findsOne);
    controller.stop();
  });

  testWidgets('shows the distance next to a long alert', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final locations = StreamController<DeviceLocation>(sync: true);
    final text = 'Maintenance work on the sidewalk ' * 4;
    final controller = NavigationController(
      findAlerts: (_) => [CustomAlert(distance: 600, text: text)],
    )..start(NavigationSession(northAndEast), locations.stream);
    addTearDown(() {
      controller.dispose();
      unawaited(locations.close());
    });
    locations.add(location(at(0, 100), speed: 10));
    await tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: MediaQuery.fromView(
          view: tester.view,
          child: NavigationOverlay(controller: controller),
        ),
      ),
    );
    final distance = tester.getRect(find.text(' · 500 m'));
    expect(distance.left, tester.getRect(find.text(text)).right);
    expect(distance.right, lessThan(360));
    controller.stop();
  });
}
