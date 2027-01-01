import 'package:geolocator/geolocator.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';

/// Asks for the permission and returns the locations of the device, or null
/// if the user declined.
Future<Stream<DeviceLocation>?> requestDeviceLocations() async {
  var permission = await Geolocator.checkPermission();
  if (permission == .denied) permission = await Geolocator.requestPermission();
  if (permission != .always && permission != .whileInUse) return null;
  return Geolocator.getPositionStream(
    locationSettings: const LocationSettings(accuracy: .bestForNavigation),
  ).map((position) => position.toDeviceLocation());
}

/// The location of the device, or null if the user declined.
Future<GeoPoint?> requestDeviceLocation() async {
  final locations = await requestDeviceLocations();
  return locations == null
      ? null
      : (await Geolocator.getCurrentPosition()).toDeviceLocation().position;
}

extension on Position {
  DeviceLocation toDeviceLocation() => DeviceLocation(
    position: GeoPoint(lat: latitude, lon: longitude),
    accuracy: accuracy,
    time: timestamp,
    // Platforms report 0 or -1 if they don't know the course.
    course: speed > 0 && heading >= 0 ? heading : null,
    speed: speed >= 0 ? speed : null,
  );
}
