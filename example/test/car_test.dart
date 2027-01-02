import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/drive/car.dart';

void main() {
  const start = GeoPoint(lat: 47.8, lon: 13);

  void drive(Car car, CarControls controls, int seconds) {
    for (var i = 0; i < seconds * 50; i++) {
      car.drive(controls, 0.02);
    }
  }

  test('drives in the direction of its front', () {
    final car = Car(position: start, heading: 90);
    drive(car, CarControls()..isGasPressed = true, 5);
    final location = car.locate(DateTime(2027));
    expect(location.course, 90);
    expect(location.speed, inInclusiveRange(10, 25));
    expect(start.courseTo(car.position), closeTo(90, 1));
    expect(start.distanceTo(car.position), inInclusiveRange(25, 60));
  });

  test('comes back after a full circle', () {
    final car = Car(position: start, heading: 0)..speed = 3;
    final controls = CarControls()..steering = 1;
    var turned = 0.0;
    while (turned < 360) {
      final heading = car.heading;
      car
        ..speed = 3
        ..drive(controls, 0.02);
      turned += (car.heading - heading) % 360;
    }
    expect(start.distanceTo(car.position), lessThan(0.5));
  });

  test('brakes, and then drives backwards', () {
    final car = Car(position: start, heading: 0)..speed = 9;
    final controls = CarControls()..isBrakePressed = true;
    drive(car, controls, 1);
    expect(car.speed, closeTo(0, 0.1));
    expect(car.locate(DateTime(2027)).course, isNull);
    drive(car, controls, 3);
    final location = car.locate(DateTime(2027));
    expect(car.speed, lessThan(-1));
    expect(location.speed, greaterThan(1));
    expect(location.course, 180);
    drive(car, CarControls(), 10);
    expect(car.speed, 0);
  });
}
