import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

/// Map pictures from OpenStreetMap's free servers. Their rules require the app
/// to identify itself, keep what it downloads and show their name.
class OsmTiles extends StatefulWidget {
  const OsmTiles({super.key});

  /// Kept small, because a phone may be nearly full.
  static const cacheBytes = 30 * 1000 * 1000;

  @override
  State<OsmTiles> createState() => _OsmTilesState();
}

class _OsmTilesState extends State<OsmTiles> {
  // Made once. The TileLayer closes it when the map goes away.
  final _provider = NetworkTileProvider(
    cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
      maxCacheSize: OsmTiles.cacheBytes,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.runtrack.runtrack',
      maxNativeZoom: 19,
      tileProvider: _provider,
      // Try again later for pictures that failed, such as with no signal.
      evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
    );
  }
}
