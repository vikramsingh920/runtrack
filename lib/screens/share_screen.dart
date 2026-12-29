import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../history/saved_run.dart';
import '../share/share_card.dart';
import '../tracking/tracking_services.dart';

/// Shows a run's picture before it is shared.
class ShareScreen extends StatefulWidget {
  const ShareScreen(this.run, this.points, {super.key});

  final SavedRun run;
  final RunPoints points;

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  late final Future<Uint8List> _card = drawShareCard(widget.run, widget.points);

  Future<void> _share(Uint8List png) async {
    final sharer = TrackingServices.of(context).sharer;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await sharer.share(png);
    } catch (error) {
      debugPrint('Could not share: $error');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open the share menu.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Share')),
      body: SafeArea(
        child: FutureBuilder(
          future: _card,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('Could not make the picture.'));
            }
            final png = snapshot.data;
            if (png == null) {
              return const Center(child: Text('Making the picture…'));
            }
            return Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Image.memory(
                      png,
                      semanticLabel: 'Picture of your route and its numbers',
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: FilledButton.icon(
                    onPressed: () => _share(png),
                    icon: const Icon(Icons.share),
                    label: const Text('Share'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
