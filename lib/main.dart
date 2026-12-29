import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_shell.dart';
import 'backup/backup_controller.dart';
import 'best/best_times.dart';
import 'history/run_history.dart';
import 'history/run_store.dart';
import 'home_widget/home_widget.dart';
import 'settings/app_settings.dart';
import 'theme.dart';
import 'tracking/tracking_services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = SqfliteRunStore();
  final history = RunHistory(store)..load();
  HomeWidget(history); // kept alive by listening to the history
  final settings = AppSettings(store)..load();
  runApp(
    TrackingServices(
      history: history,
      bestTimes: BestTimes(history),
      backup: BackupController(history, settings)..load(),
      settings: settings,
      child: const RunTrackApp(),
    ),
  );
}

class RunTrackApp extends StatelessWidget {
  const RunTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RunTrack',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBars,
        child: child!,
      ),
      home: const AppShell(),
    );
  }
}
