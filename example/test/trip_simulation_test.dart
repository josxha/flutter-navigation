import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/trip_simulation.dart';

void main() {
  // 2 km to the north with a new road name after 1 km, and then to the east.
  const corner = GeoPoint(lat: 47.818, lon: 13);
  final route = NavigationRoute(
    geometry: const [
      GeoPoint(lat: 47.80, lon: 13),
      GeoPoint(lat: 47.809, lon: 13),
      corner,
      GeoPoint(lat: 47.818, lon: 13.03),
    ],
    steps: const [
      RouteStep(startIndex: 0, endIndex: 1, duration: 50),
      RouteStep(
        startIndex: 1,
        endIndex: 2,
        duration: 50,
        maneuverType: .newName,
        maneuverModifier: .straight,
      ),
      RouteStep(
        startIndex: 2,
        endIndex: 3,
        duration: 100,
        maneuverType: .turn,
        maneuverModifier: .right,
      ),
      RouteStep(
        startIndex: 3,
        endIndex: 3,
        duration: 0,
        maneuverType: .arrive,
        maneuverModifier: .right,
      ),
    ],
  );

  late NavigationController controller;
  late TripSimulation simulation;
  late List<DeviceLocation> requests;
  late Future<List<NavigationRoute>> Function(DeviceLocation from) answer;

  void setUpTrip() {
    requests = [];
    answer = (_) async => throw const RoutingException('down');
    controller = NavigationController(
      requestRoute: (from, _) {
        requests.add(from);
        return answer(from);
      },
      onError: (_, _) {},
    );
    simulation = TripSimulation(
      controller,
      followsRoute: true,
      speedFactor: 10,
    );
    controller.start(NavigationSession(route), simulation.locations);
    addTearDown(() {
      controller.dispose();
      simulation.dispose();
    });
  }

  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('misses the next turn, not a new road name', (tester) async {
    setUpTrip();
    await wait(tester, 2);
    expect(simulation.canMissTurn, isTrue);
    simulation.missTurn();
    expect(simulation.canLeaveRoute, isFalse);
    await wait(tester, 15);
    expect(controller.state!.status, TripStatus.offRoute);
    final DeviceLocation(:position) = controller.location!;
    expect(position.lon, closeTo(13, 0.0001));
    expect(position.lat, closeTo(corner.lat + 0.0027, 0.0001));
    controller.stop();
  });

  testWidgets('waits for a new route beside the old one', (tester) async {
    setUpTrip();
    await wait(tester, 2);
    simulation.leaveRoute();
    await wait(tester, 45);
    expect(requests.length, greaterThan(1));
    expect(controller.state!.status, TripStatus.offRoute);

    // New traffic doesn't put the driver back on the route.
    controller.updateRoute(
      route.copyWith(
        steps: [for (final step in route.steps) step.copyWith(duration: 200)],
      ),
    );
    await wait(tester, 3);
    expect(controller.state!.status, TripStatus.offRoute);

    answer = (from) async => [
      NavigationRoute(
        geometry: [from.position, corner],
        steps: const [RouteStep(startIndex: 0, endIndex: 1, duration: 100)],
      ),
    ];
    controller.retryReroute();
    await wait(tester, 12);
    expect(controller.state!.status, TripStatus.arrived);
    controller.stop();
  });

  testWidgets('sends nothing while the GPS is off', (tester) async {
    setUpTrip();
    await wait(tester, 2);
    simulation.isGpsOff = true;
    final before = controller.location;
    await wait(tester, 2);
    expect(controller.location, before);
    simulation.isGpsOff = false;
    await wait(tester, 2);
    expect(controller.location, isNot(before));

    // The driver arrives without the GPS.
    simulation.isGpsOff = true;
    await wait(tester, 60);
    expect(controller.state!.status, TripStatus.onRoute);
    simulation.isGpsOff = false;
    await wait(tester, 2);
    expect(controller.state!.status, TripStatus.arrived);
    controller.stop();
  });
}
