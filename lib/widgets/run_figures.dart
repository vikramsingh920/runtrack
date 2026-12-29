import 'package:material_ui/material_ui.dart';

import '../analysis/calories.dart';
import '../analysis/run_analysis.dart';
import '../tracking/tracking_services.dart';
import 'label_value_row.dart';
import 'weight_dialog.dart';

/// A run's calories and climb.
class RunFigures extends StatelessWidget {
  const RunFigures({super.key, required this.analysis, this.weightKg});

  final RunAnalysis analysis;

  /// The weight saved with the run. Without one, the current weight is used.
  final double? weightKg;

  @override
  Widget build(BuildContext context) {
    final settings = TrackingServices.of(context).settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final weight = weightKg ?? settings.weightKg;
        final calories = caloriesFor(analysis.splits, weight);
        final needsWeight = weight == null && analysis.splits.isNotEmpty;
        final climb = analysis.elevation?.climb;
        return Card(
          child: Column(
            children: [
              if (needsWeight)
                InkWell(
                  onTap: () => editWeight(context),
                  child: LabelValueRow(
                    'Calories',
                    'Add your weight',
                    valueStyle: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 16,
                    ),
                  ),
                )
              else
                LabelValueRow(
                  'Calories',
                  calories == null ? '--' : 'about $calories kcal',
                ),
              LabelValueRow(
                'Climb',
                climb == null ? '--' : 'about ${climb.round()} m',
              ),
            ],
          ),
        );
      },
    );
  }
}
