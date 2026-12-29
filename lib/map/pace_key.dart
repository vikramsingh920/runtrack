import 'package:material_ui/material_ui.dart';

import '../analysis/pace_bands.dart';
import '../theme.dart';

/// What the route's colours mean.
class PaceKey extends StatelessWidget {
  const PaceKey({super.key});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return MergeSemantics(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text('Slower', style: style),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final band in PaceBand.values)
                Container(
                  width: 24,
                  height: 8,
                  color: AppColors.pace[band.index],
                ),
            ],
          ),
          Text('Faster than your average', style: style),
        ],
      ),
    );
  }
}
