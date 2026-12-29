import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../analysis/pace_bands.dart';
import '../map/pace_key.dart';
import '../map/route_map.dart';

/// A route filling the screen, to zoom and move around.
class FullMapScreen extends StatefulWidget {
  const FullMapScreen(this.lines, {super.key, this.pace = const []});

  final List<List<LatLng>> lines;
  final List<PaceStretch> pace;

  static void open(
    BuildContext context,
    List<List<LatLng>> lines, {
    List<PaceStretch> pace = const [],
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => FullMapScreen(lines, pace: pace)),
    );
  }

  @override
  State<FullMapScreen> createState() => _FullMapScreenState();
}

class _FullMapScreenState extends State<FullMapScreen> {
  bool _colours = true;

  @override
  Widget build(BuildContext context) {
    final shown = _colours && widget.pace.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Route'),
        actions: [
          if (widget.pace.isNotEmpty)
            IconButton(
              tooltip: shown ? 'Hide pace colours' : 'Show pace colours',
              icon: Icon(shown ? Icons.palette : Icons.palette_outlined),
              onPressed: () => setState(() => _colours = !_colours),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RouteMap(
                lines: widget.lines,
                pace: shown ? widget.pace : const [],
              ),
            ),
            if (shown)
              const Padding(padding: EdgeInsets.all(8), child: PaceKey()),
          ],
        ),
      ),
    );
  }
}
