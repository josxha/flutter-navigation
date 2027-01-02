import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';
import 'package:navigation_engine/src/widgets/maneuver_icon.dart';

import 'routes.dart';

void main() {
  final session = NavigationSession(northAndEast)..update(location(at(0, 0)));
  final state = session.update(location(at(0, 500)));

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    Directionality(
      textDirection: .ltr,
      child: MediaQuery(
        data: const MediaQueryData(alwaysUse24HourFormat: true),
        child: Align(child: child),
      ),
    ),
  );

  testWidgets('InstructionBanner shows the next maneuver', (tester) async {
    await pump(tester, InstructionBanner(state: state));
    expect(find.text('500 m'), findsOne);
    expect(find.text('East Road'), findsOne);
    final icon = tester.widget<ManeuverIcon>(find.byType(ManeuverIcon));
    expect(icon.modifier, ManeuverModifier.right);
    expect(find.byType(LaneGuidance), findsOne);

    await pump(tester, InstructionBanner(state: state, isRerouting: true));
    expect(find.text('Finding a new route'), findsOne);
    await pump(tester, const InstructionBanner(state: null));
    expect(find.text('Waiting for your location'), findsOne);
  });

  testWidgets('InstructionBanner sends the user back to the route', (
    tester,
  ) async {
    final session = NavigationSession(northAndEast);
    await pump(
      tester,
      InstructionBanner(state: session.update(location(at(500, 0)))),
    );
    expect(find.text('Return to the route'), findsOne);
  });

  testWidgets('InstructionBanner shows maneuvers without texts', (
    tester,
  ) async {
    NavigationRoute route(RouteStep next) => NavigationRoute(
      geometry: [at(0, 0), at(0, 500), at(500, 500)],
      steps: [const RouteStep(startIndex: 0, endIndex: 1, duration: 9), next],
    );
    Future<void> show(RouteStep next) => pump(
      tester,
      InstructionBanner(
        state: NavigationSession(route(next)).update(location(at(0, 0))),
      ),
    );
    await show(
      const RouteStep(
        startIndex: 1,
        endIndex: 2,
        duration: 9,
        maneuverType: .roundabout,
        roundaboutExit: 2,
        roadName: 'B 1',
      ),
    );
    expect(find.text('B 1'), findsOne);
    expect(find.text('Exit 2'), findsOne);
    expect(find.byType(ManeuverIcon), findsOne);
    await show(
      const RouteStep(
        startIndex: 1,
        endIndex: 2,
        duration: 9,
        maneuverType: .arrive,
      ),
    );
    expect(find.text('Your destination'), findsOne);
  });

  testWidgets('InstructionBanner shows the same text only once', (
    tester,
  ) async {
    const content = InstructionContent(text: 'Bay Street');
    final route = NavigationRoute(
      geometry: [at(0, 0), at(0, 500), at(500, 500)],
      steps: const [
        RouteStep(
          startIndex: 0,
          endIndex: 1,
          duration: 9,
          visualInstructions: [
            VisualInstruction(
              distanceBeforeManeuver: 500,
              primary: content,
              secondary: content,
            ),
          ],
        ),
        RouteStep(startIndex: 1, endIndex: 2, duration: 9),
      ],
    );
    await pump(
      tester,
      InstructionBanner(
        state: NavigationSession(route).update(location(at(0, 0))),
      ),
    );
    expect(find.text('Bay Street'), findsOne);
  });

  testWidgets('InstructionBanner announces the maneuver without the distance', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, InstructionBanner(state: state));
    expect(
      tester.getSemantics(
        find.bySemanticsLabel('Turn right, East Road, Lane 2 of 2'),
      ),
      isSemantics(isLiveRegion: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('500 m')),
      isSemantics(isLiveRegion: false),
    );
    semantics.dispose();
  });

  testWidgets('LaneGuidance shows the lanes from left to right', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: .rtl,
        child: LaneGuidance(
          lanes: [
            Lane(isActive: false, directions: ['left']),
            Lane(isActive: true, directions: ['right']),
          ],
        ),
      ),
    );
    final lanes = find.descendant(
      of: find.byType(LaneGuidance),
      matching: find.byType(CustomPaint),
    );
    expect(
      tester.getTopLeft(lanes.first).dx,
      lessThan(tester.getTopLeft(lanes.last).dx),
    );
  });

  test('roundaboutDegrees goes around for a U-turn', () {
    double degrees(double? exit, [ManeuverModifier? modifier]) =>
        roundaboutDegrees(exit, modifier, leftHand: false);
    expect(degrees(90), 90);
    expect([0.0, 1.0, 359.0].map(degrees), everyElement(340));
    expect(degrees(null, .uTurn), 340);
    expect(roundaboutDegrees(null, .uTurn, leftHand: true), 340);
    expect(degrees(null, .right), 90);
  });

  testWidgets('SpeedLimitSign shows the speed in the units of the labels', (
    tester,
  ) async {
    const limit = MaximumSpeed(50, .kilometersPerHour);
    await pump(tester, const SpeedLimitSign(speedLimit: limit));
    expect(find.text('50'), findsOne);
    await pump(
      tester,
      const SpeedLimitSign(
        speedLimit: limit,
        style: NavigationStyle(speedLimitDesign: .unitedStates),
        labels: NavigationLabels(units: .imperial),
      ),
    );
    expect(find.text('31'), findsOne);
    expect(find.text('SPEED\nLIMIT'), findsOne);
  });

  testWidgets('Speedometer changes its color above the speed limit', (
    tester,
  ) async {
    Future<Color?> colorAt(double kilometersPerHour) async {
      await pump(
        tester,
        Speedometer(
          speed: kilometersPerHour / 3.6,
          speedLimit: const MaximumSpeed(50, .kilometersPerHour),
        ),
      );
      return tester.widget<Text>(find.text('km/h')).style?.color;
    }

    const style = NavigationStyle();
    expect(await colorAt(50.4), style.onSurfaceColor);
    expect(find.bySemanticsLabel('Your speed 50 km/h'), findsOne);
    expect(await colorAt(51), style.speedingColor);
  });

  testWidgets('ElevationChart shows what is left to climb', (tester) async {
    final profile = ElevationProfile(
      distance: 300,
      elevations: const [500, 600, 550, 800],
    );
    await pump(tester, ElevationChart(profile: profile));
    expect(find.text('↑ 350 m   ↓ 50 m'), findsOne);
    expect(find.text('500 m – 800 m'), findsOne);
    expect(find.bySemanticsLabel('350 m uphill, 50 m downhill'), findsOne);
    await pump(
      tester,
      ElevationChart(
        profile: profile,
        distanceOnRoute: 200,
        labels: const NavigationLabels(units: .imperial),
      ),
    );
    expect(find.text('↑ 820 ft   ↓ 0 ft'), findsOne);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TripProgressBar shows what is left', (tester) async {
    var ended = 0;
    await pump(tester, TripProgressBar(state: state, onEnd: () => ended++));
    expect(find.text('3 min · 1.5 km'), findsOne);
    await tester.tap(find.bySemanticsLabel('End navigation'));
    expect(ended, 1);
  });

  testWidgets('ManeuverIcon paints every maneuver', (tester) async {
    await pump(
      tester,
      Wrap(
        children: [
          for (final type in [null, ...ManeuverType.values])
            for (final modifier in [null, ...ManeuverModifier.values])
              for (final side in DrivingSide.values)
                ManeuverIcon(type: type, modifier: modifier, drivingSide: side),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
  });

  test('NavigationLabels names alerts', () {
    String nameOf(Incident incident) => const NavigationLabels().alert(
      IncidentAlert(distance: 0, endDistance: 0, incident: incident),
    );
    expect(
      nameOf(const Incident(id: '', type: .accident, startIndex: 0)),
      'Accident',
    );
    expect(
      nameOf(
        const Incident(
          id: '',
          type: .construction,
          startIndex: 0,
          isClosed: true,
        ),
      ),
      'Road closed',
    );
    expect(
      nameOf(
        const Incident(id: '', type: null, startIndex: 0, description: 'Cows'),
      ),
      'Cows',
    );
  });

  test('NavigationLabels translates every text', () {
    List<String> textsOf(NavigationLabels labels) => [
      labels.arrived,
      labels.destination,
      labels.roundaboutExit(2),
      for (final type in const <ManeuverType>[.fork, .roundabout, .turn])
        for (final modifier in ManeuverModifier.values)
          labels.maneuver(type, modifier),
      for (final count in [1, 2])
        labels.lanes([
          for (var i = 0; i < 3; i++)
            Lane(isActive: i < count, directions: const []),
        ]),
      labels.rerouting,
      labels.offRoute,
      labels.waitingForLocation,
      labels.end,
      labels.mute,
      labels.unmute,
      labels.overview,
      labels.recenter,
      labels.zoomIn,
      labels.zoomOut,
      labels.showSteps,
      labels.hideSteps,
      labels.speedLimit,
      labels.yourSpeed,
      labels.sameTime,
      labels.anotherRoute,
      labels.longer('1 min'),
      labels.shorter('1 min'),
      labels.elevationSummary(ascent: '1 m', descent: '2 m'),
      labels.trafficJam,
      labels.tollBooth,
      labels.border('CH'),
      // A tunnel and a ferry have the same name in some languages.
      RouteSectionType.values.map(labels.section).join(', '),
      // An accident has the same name in French.
      IncidentType.values.map(labels.incident).join(', '),
    ];
    final english = textsOf(const NavigationLabels());
    for (final code in NavigationLabels.languageCodes) {
      final labels = NavigationLabels.forLocale(Locale(code));
      if (code == 'en') {
        expect(textsOf(labels), english);
        continue;
      }
      for (final (i, text) in textsOf(labels).indexed) {
        expect(text, isNot(english[i]), reason: code);
      }
      expect(labels.distance(1234), '1,2 km', reason: code);
    }
  });

  test('NavigationLabels uses the formats of the country', () {
    String distance(String language, [String? country]) =>
        NavigationLabels.forLocale(Locale(language, country)).distance(2000);
    expect(distance('en', 'US'), '1.2 mi');
    expect(distance('en', 'GB'), '1.2 mi');
    expect(distance('es', 'US'), '1.2 mi');
    expect(distance('es', 'MX'), '2.0 km');
    expect(distance('de', 'AT'), '2,0 km');
    expect(distance('de', 'CH'), '2.0 km');
    expect(distance('sv', 'SE'), '2.0 km');
    expect(distance('es', '419'), '2.0 km');
    expect(distance('es', 'CO'), '2,0 km');
    expect(distance('es', ''), '2,0 km');
    expect(distance('en', 'ZA'), '2,0 km');
    expect(distance('en', 'IE'), '2.0 km');
    String roundabout([String? country]) =>
        NavigationLabels.forLocale(Locale('pt', country)).roundabout;
    expect([roundabout(), roundabout('BR')], ['Rotatória', 'Rotatória']);
    expect(roundabout('PT'), 'Rotunda');
    final labels = NavigationLabels.forLocale(
      const Locale('en', 'GB'),
      speedUnit: .kilometersPerHour,
    );
    expect(labels.distance(100), '110 yd');
    expect(labels.speedSymbol, 'km/h');
    expect(
      NavigationLabels.forLocale(
        const Locale('en', 'US'),
        units: .metric,
      ).distance(2000),
      '2.0 km',
    );
  });

  test('NavigationLabels formats distances, durations and times', () {
    const metric = NavigationLabels();
    expect(
      [
        4,
        47,
        120,
        960,
        990,
        1049,
        9940,
        12600,
      ].map((m) => metric.distance(m.toDouble())),
      ['0 m', '50 m', '120 m', '950 m', '1.0 km', '1.0 km', '9.9 km', '13 km'],
    );
    const imperial = NavigationLabels(units: .imperial);
    expect(<double>[30.48, 200, 1609.344].map(imperial.distance), [
      '100 ft',
      '650 ft',
      '1.0 mi',
    ]);
    expect(
      [20, 90, -130].map((s) => metric.timeDifference(Duration(seconds: s))),
      ['Same time', '+2 min', '−2 min'],
    );
    expect(
      [20, 90, -130].map((s) => metric.alternative(Duration(seconds: s))),
      [
        'Another route, Same time',
        'Another route, 2 min longer',
        'Another route, 2 min shorter',
      ],
    );
    const yards = NavigationLabels(units: .imperialYards);
    expect(<double>[91.44, 1609.344].map(yards.distance), ['100 yd', '1.0 mi']);
    const nautical = NavigationLabels(units: .nautical);
    expect(<double>[200, 3704].map(nautical.distance), ['200 m', '2.0 nmi']);
    expect((nautical.speed(10), nautical.speedSymbol), (19, 'kn'));
    const mixed = NavigationLabels(speedUnit: .metersPerSecond);
    expect((mixed.speed(10), mixed.speedSymbol), (10, 'm/s'));
    expect(metric.duration(const Duration(seconds: 61)), '2 min');
    expect(metric.duration(const Duration(minutes: 135)), '2 h 15 min');
    final time = DateTime(2027, 1, 1, 0, 5);
    expect(metric.time(time, use24HourFormat: true), '0:05');
    expect(metric.time(time, use24HourFormat: false), '12:05 AM');
    expect(
      [
        for (final locale in const [
          Locale('de'),
          Locale('en', 'US'),
          Locale('en', 'GB'),
          Locale('es', 'MX'),
          Locale('es', 'ES'),
          Locale('pt'),
          Locale('ja'),
        ])
          NavigationLabels.forLocale(locale).uses24HourFormat,
      ],
      [true, false, true, false, true, true, false],
    );
  });
}
