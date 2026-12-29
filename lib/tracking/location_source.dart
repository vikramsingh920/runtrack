import 'package:geolocator/geolocator.dart';

import 'track_point.dart';

enum LocationStatus { ready, serviceOff, denied, deniedForever, approximate }

/// Where GPS points come from. Tests use a fake one.
abstract class LocationSource {
  /// Checks that precise location can be used. With [askPermission], shows
  /// Android's permission dialog if needed.
  Future<LocationStatus> prepare({required bool askPermission});

  Stream<TrackPoint> positions();

  /// Opens the settings page where [problem] can be fixed.
  Future<void> openSettings(LocationStatus problem);
}

class GpsLocationSource implements LocationSource {
  const GpsLocationSource();

  @override
  Future<LocationStatus> prepare({required bool askPermission}) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationStatus.serviceOff;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && askPermission) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      return LocationStatus.deniedForever;
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return LocationStatus.denied;
    }
    if (await Geolocator.getLocationAccuracy() ==
        LocationAccuracyStatus.reduced) {
      return LocationStatus.approximate;
    }
    return LocationStatus.ready;
  }

  @override
  Stream<TrackPoint> positions() {
    return Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.best,
        intervalDuration: const Duration(seconds: 1),
        maxUpdateAge: Duration.zero, // no old, cached positions
      ),
    ).map(
      (p) => TrackPoint(
        latitude: p.latitude,
        longitude: p.longitude,
        time: p.timestamp,
        accuracy: p.accuracy,
        altitude: p.altitude,
        // Zero for both means the phone did not measure it. A very uncertain
        // speed is not used either.
        speed: (p.speed == 0 && p.speedAccuracy == 0) || p.speedAccuracy > 2
            ? null
            : p.speed,
      ),
    );
  }

  @override
  Future<void> openSettings(LocationStatus problem) async {
    if (problem == LocationStatus.serviceOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }
}
