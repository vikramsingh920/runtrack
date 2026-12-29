/// "0:00", "12:05" or "1:02:03".
String formatDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final minutes = d.inMinutes.remainder(60);
  final seconds = two(d.inSeconds.remainder(60));
  return d.inHours > 0
      ? '${d.inHours}:${two(minutes)}:$seconds'
      : '$minutes:$seconds';
}

/// Kilometres with two decimals, never rounded up.
String formatKm(double meters) =>
    ((meters / 10).floor() / 100).toStringAsFixed(2);

/// Minutes and seconds per kilometre, or "--:--" when unknown or very slow.
String formatPace(double? secondsPerKm) {
  if (secondsPerKm == null || secondsPerKm >= 30 * 60) return '--:--';
  return formatDuration(Duration(seconds: secondsPerKm.round()));
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "Mon 28 Dec 2026".
String formatDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]} ${d.year}';

/// "Dec 2026".
String formatMonth(DateTime d) => '${_months[d.month - 1]} ${d.year}';

/// "07:05".
String formatTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:'
    '${d.minute.toString().padLeft(2, '0')}';

/// A time to the nearest second.
int wholeSeconds(Duration time) => (time.inMilliseconds / 1000).round();

String formatRaceTime(Duration time) =>
    formatDuration(Duration(seconds: wholeSeconds(time)));

/// "70" or "70.5".
String formatWeight(double kg) =>
    kg.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');

/// "1 run" or "6 runs".
String formatRuns(int runs) => '$runs ${runs == 1 ? 'run' : 'runs'}';

/// "1 day" or "6 days".
String formatDays(int days) => '$days ${days == 1 ? 'day' : 'days'}';
