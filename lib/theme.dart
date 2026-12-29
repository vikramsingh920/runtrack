import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Every colour in the app. Change them here.
abstract final class AppColors {
  /// Dark brown. Also set in android/app/src/main/res/values/colors.xml.
  static const background = Color(0xFF1E140F);

  /// A slightly lighter brown for cards and the bottom bar.
  static const surface = Color(0xFF322219);

  /// Light brown for buttons and highlights.
  static const accent = Color(0xFFD2A679);

  /// The route on the light map: a darker brown, so that it stands out.
  static const route = Color(0xFF8B4513);

  /// The route by pace, from much slower to much faster than average. Blue
  /// to orange, which also works for most colour-blind people.
  static const pace = [
    Color(0xFF3B82D6),
    Color(0xFF7FB2E8),
    Color(0xFF9C8B7D),
    Color(0xFFF5A94D),
    Color(0xFFE8630A),
  ];

  static const text = Color(0xFFF5EBE0);
  static const mutedText = Color(0xFFBFA999);
}

/// Light icons on the phone's own bars. Without this, Android may put a pale
/// strip behind the gesture bar.
final systemBars = SystemUiOverlayStyle.light.copyWith(
  systemNavigationBarColor: AppColors.surface,
  systemNavigationBarIconBrightness: Brightness.light,
  systemNavigationBarContrastEnforced: false,
);

ThemeData buildAppTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.accent,
        brightness: Brightness.dark,
      ).copyWith(
        primary: AppColors.accent,
        onPrimary: AppColors.background,
        secondaryContainer: AppColors.accent,
        onSecondaryContainer: AppColors.background,
        surface: AppColors.background,
        onSurface: AppColors.text,
        onSurfaceVariant: AppColors.mutedText,
        surfaceContainer: AppColors.surface,
        surfaceContainerHighest: AppColors.surface,
      );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarThemeData(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: const CardThemeData(
      color: AppColors.surface,
      margin: EdgeInsets.zero,
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: AppColors.surface,
    ),
    // Otherwise the empty part looks as full as the rest.
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      linearTrackColor: AppColors.surface,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(64),
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );
}
