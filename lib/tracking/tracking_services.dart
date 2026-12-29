import 'package:material_ui/material_ui.dart';

import '../backup/backup_controller.dart';
import '../best/best_times.dart';
import '../history/run_history.dart';
import '../map/osm_tiles.dart';
import '../settings/app_settings.dart';
import '../share/sharer.dart';
import 'location_source.dart';
import 'run_service.dart';

/// The phone features and saved runs the app uses. Tests replace them with
/// fakes.
class TrackingServices extends InheritedWidget {
  const TrackingServices({
    super.key,
    required this.history,
    required this.settings,
    required this.bestTimes,
    required this.backup,
    this.source = const GpsLocationSource(),
    this.service = const AndroidRunService(),
    this.sharer = const AndroidSharer(),
    this.clock,
    this.mapTiles = _osmTiles,
    required super.child,
  });

  final RunHistory history;
  final AppSettings settings;
  final BestTimes bestTimes;
  final BackupController backup;
  final LocationSource source;
  final RunService service;
  final Sharer sharer;
  final DateTime Function()? clock;

  /// The background layer of every map.
  final WidgetBuilder mapTiles;

  static Widget _osmTiles(BuildContext context) => const OsmTiles();

  static TrackingServices of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TrackingServices>()!;

  @override
  bool updateShouldNotify(TrackingServices oldWidget) => false;
}
