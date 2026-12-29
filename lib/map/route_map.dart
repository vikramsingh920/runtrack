import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../analysis/pace_bands.dart';
import '../theme.dart';
import '../tracking/tracking_services.dart';
import 'route_lines.dart';

/// A route on a map.
///
/// With [follow], the map stays on [position] until the user drags it away.
/// Without it, the whole route is fitted and its start and end are marked.
class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    required this.lines,
    this.pace = const [],
    this.position,
    this.follow = false,
    this.onTap,
  });

  final List<List<LatLng>> lines;

  /// The same route in pace colours, drawn over [lines]. Empty for plain.
  final List<PaceStretch> pace;
  final LatLng? position;
  final bool follow;

  /// Makes the map a still preview that does this when tapped.
  final VoidCallback? onTap;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  static const _zoom = 17.0;

  final _controller = MapController();
  bool _following = true;
  bool _ready = false;

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    if (widget.follow && _following && widget.position != old.position) {
      _centre();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _centre() {
    final position = widget.position;
    if (_ready && position != null) {
      _controller.move(position, _controller.camera.zoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    final points = [for (final line in widget.lines) ...line];
    final centre = widget.follow
        ? widget.position
        : (points.isEmpty ? null : points.first);
    // Nothing to show yet, and no reason to download a map of the world.
    if (centre == null) {
      return _Placeholder(
        widget.follow ? 'Waiting for GPS…' : 'No route to show',
      );
    }

    // Fitting needs two different places.
    final fit = !widget.follow && points.toSet().length > 1;
    final preview = widget.onTap != null;

    final map = FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: centre,
        initialZoom: _zoom,
        initialCameraFit: fit
            ? CameraFit.coordinates(
                coordinates: points,
                padding: const EdgeInsets.all(32),
                maxZoom: _zoom,
              )
            : null,
        backgroundColor: const Color(0xFFE8E4DE),
        interactionOptions: InteractionOptions(
          flags: preview
              ? InteractiveFlag.none
              : InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onTap: preview ? (_, _) => widget.onTap!() : null,
        onMapReady: () => _ready = true,
        onPositionChanged: (camera, hasGesture) {
          if (hasGesture && widget.follow && _following) {
            setState(() => _following = false);
          }
        },
      ),
      children: [
        TrackingServices.of(context).mapTiles(context),
        PolylineLayer(
          // The usual 0.3 makes curves look jagged.
          simplificationTolerance: 0.05,
          polylines: [
            for (final line in widget.lines)
              if (line.length > 1)
                Polyline(
                  points: line,
                  strokeWidth: 5,
                  color: AppColors.route,
                  borderStrokeWidth: 2,
                  borderColor: Colors.white,
                ),
            for (final stretch in widget.pace)
              Polyline(
                points: [for (final p in stretch.points) toLatLng(p)],
                strokeWidth: 5,
                color: AppColors.pace[stretch.band.index],
              ),
          ],
        ),
        CircleLayer(
          circles: [
            if (!widget.follow && points.isNotEmpty) ...[
              _dot(points.first, Colors.green.shade700),
              _dot(points.last, Colors.red.shade700),
            ],
            if (widget.follow && widget.position != null)
              _dot(widget.position!, Colors.blue.shade700),
          ],
        ),
        const _Attribution(),
      ],
    );

    return Stack(
      children: [
        Positioned.fill(child: map),
        if (widget.follow && !_following)
          Positioned(
            top: 8,
            right: 8,
            child: IconButton.filled(
              tooltip: 'Re-centre',
              icon: const Icon(Icons.my_location),
              onPressed: () {
                setState(() => _following = true);
                _centre();
              },
            ),
          ),
      ],
    );
  }

  CircleMarker _dot(LatLng point, Color color) => CircleMarker(
    point: point,
    radius: 7,
    color: color,
    borderStrokeWidth: 3,
    borderColor: Colors.white,
  );
}

class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.bottomRight,
      child: ColoredBox(
        color: Color(0xCCFFFFFF),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Text(
            '© OpenStreetMap contributors',
            textScaler: TextScaler.noScaling,
            style: TextStyle(fontSize: 10, color: Colors.black87),
          ),
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.surface,
      child: Center(child: Text(message, textAlign: TextAlign.center)),
    );
  }
}
