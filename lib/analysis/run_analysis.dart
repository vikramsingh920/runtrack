import '../history/saved_run.dart';
import 'elevation.dart';
import 'splits.dart';

/// What is worked out from a run's points, once per run.
class RunAnalysis {
  const RunAnalysis({this.splits = const [], this.elevation});

  factory RunAnalysis.of(RunPoints points, Duration elapsed) => RunAnalysis(
    splits: splitsFor(points, elapsed),
    elevation: Elevation.from(points),
  );

  final List<KmSplit> splits;
  final Elevation? elevation;
}
