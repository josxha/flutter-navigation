import 'package:maplibre/maplibre.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// Converts a point of the navigation for the map.
///
/// {@category Conversions}
extension GeoPointToGeographic on GeoPoint {
  /// The same point for the map.
  Geographic toGeographic() => Geographic(lon: lon, lat: lat);
}

/// Converts a point of the map for the navigation.
///
/// {@category Conversions}
extension GeographicToGeoPoint on Geographic {
  /// The same point for the navigation.
  GeoPoint toGeoPoint() => GeoPoint(lat: lat, lon: lon);
}
