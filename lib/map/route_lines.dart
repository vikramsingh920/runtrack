import 'package:latlong2/latlong.dart';

import '../tracking/run_tracker.dart';
import '../tracking/track_point.dart';

LatLng toLatLng(TrackPoint point) => LatLng(point.latitude, point.longitude);

/// One line for each unbroken stretch, so that a map never draws across a
/// pause or a GPS jump.
List<List<LatLng>> routeLines(List<CountedPoint> points) {
  final lines = <List<LatLng>>[];
  int? segment;
  for (final counted in points) {
    if (counted.segment != segment) {
      segment = counted.segment;
      lines.add([]);
    }
    lines.last.add(toLatLng(counted.point));
  }
  return lines;
}
