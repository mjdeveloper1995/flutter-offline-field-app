import 'package:geolocator/geolocator.dart';

abstract class LocationService {
  /// "lat,lng" with 5 decimals, or null if location isn't available.
  Future<String?> current();
}

class DeviceLocationService implements LocationService {
  @override
  Future<String?> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      // GPS works offline: no network needed for a fix.
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      return '${pos.latitude.toStringAsFixed(5)},${pos.longitude.toStringAsFixed(5)}';
    } on Exception {
      return null;
    }
  }
}

/// Fixed spot in Ahmedabad, for demo mode and tests.
class DemoLocationService implements LocationService {
  @override
  Future<String?> current() async => '23.02579,72.58727';
}
