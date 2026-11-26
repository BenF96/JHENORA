import 'package:flutter/material.dart';

/// "White Paper UI" color tokens, taken from the Java app's `res/values/colors.xml`.
abstract final class AppColors {
  static const brandDeep = Color(0xFF00237A);
  static const brandMid = Color(0xFF0047C2);
  static const brandBright = Color(0xFF1E88FF);
  static const brandGlow = Color(0xFF4FC3F7);

  static const primary = Color(0xFF0057D9);
  static const primaryDark = Color(0xFF0040B0);
  static const primaryLight = Color(0xFFE3EDFF);
  static const background = Color(0xFFF3F6FC);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceVariant = Color(0xFFEFF3FA);
  static const textPrimary = Color(0xFF0F1B33);
  static const textSecondary = Color(0xFF64748B);
  static const textHint = Color(0xFF94A3B8);
  static const success = Color(0xFF16A34A);
  static const successLight = Color(0xFFDCFCE7);
  static const warning = Color(0xFFF59E0B);
  static const warningLight = Color(0xFFFEF3C7);
  static const danger = Color(0xFFDC2626);
  static const dangerLight = Color(0xFFFEE2E2);
  static const divider = Color(0xFFE1E8F5);
  static const stroke = Color(0xFFCBD5E1);

  static const roleAdmin = Color(0xFF7C3AED);
  static const roleAdminLight = Color(0xFFEDE9FE);
  static const roleFaculty = Color(0xFF0057D9);
  static const roleStudent = Color(0xFF16A34A);
  static const roleOrganization = Color(0xFFF59E0B);

  static const chartLabel = Color(0xFF64748B);
  static const chartValue = Color(0xFF1E293B);
  static const chartBaseline = Color(0xFFE2E8F0);

  /// Calendar agenda pastel cards, cycled per item.
  static const calendarPastels = [
    Color(0xFFE3DDF7),
    Color(0xFFD9EAF9),
    Color(0xFFDCEBDD),
    Color(0xFFF6DCD5),
    Color(0xFFF7EDD3),
    Color(0xFFE5E4E8),
  ];
  static const calendarOnPastel = Color(0xFF22252B);
  static const calendarOnPastelVariant = Color(0xFF5B5E66);
  static const calendarBadge = Color(0xFFF0553B);

  /// Brand gradient used on hero headers, event date tiles and the Live Display header.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandDeep, brandMid, brandBright],
  );
}

/// Spacing and shape tokens.
abstract final class AppDimens {
  static const cornerSm = 8.0;
  static const cornerMd = 12.0;
  static const cornerLg = 18.0;
  static const cornerXl = 24.0;

  /// Content is capped at this width on wide windows (Windows desktop) so lines stay readable.
  static const maxContentWidth = 760.0;

  /// Window width from which the bottom navigation bar becomes a side rail.
  static const railBreakpoint = 900.0;
}

/// Soft card shadow used across the app.
const List<BoxShadow> kSoftShadow = [
  BoxShadow(color: Color(0x140F1B33), blurRadius: 18, offset: Offset(0, 6)),
];

/// Builds the app's Material 3 theme from the White Paper tokens.
ThemeData buildAppTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.primary,
    onPrimary: Colors.white,
    primaryContainer: Color(0xFFDCE8FF),
    onPrimaryContainer: Color(0xFF001A52),
    secondary: Color(0xFF475569),
    onSecondary: Colors.white,
    secondaryContainer: Color(0xFFE2E8F0),
    onSecondaryContainer: Color(0xFF1E293B),
    tertiary: Color(0xFFB45309),
    onTertiary: Colors.white,
    tertiaryContainer: Color(0xFFFEF3C7),
    onTertiaryContainer: Color(0xFF78350F),
    error: AppColors.danger,
    onError: Colors.white,
    errorContainer: AppColors.dangerLight,
    onErrorContainer: Color(0xFF7F1D1D),
    surface: AppColors.surface,
    onSurface: AppColors.textPrimary,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Color(0xFFF3F6FC),
    surfaceContainer: Color(0xFFEBF0F9),
    surfaceContainerHigh: Color(0xFFE3EAF6),
    surfaceContainerHighest: Color(0xFFDAE3F2),
    onSurfaceVariant: AppColors.textSecondary,
    outline: Color(0xFFC5D0E3),
    outlineVariant: AppColors.divider,
    inverseSurface: AppColors.textPrimary,
    onInverseSurface: Color(0xFFF8F9FB),
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'GoogleSans');
  final radius = BorderRadius.circular(AppDimens.cornerMd);

  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'GoogleSans',
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.cornerLg)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.divider)),
      enabledBorder:
          OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.divider)),
      focusedBorder:
          OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.primary, width: 1.6)),
      hintStyle: const TextStyle(color: AppColors.textHint),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: 'GoogleSans', fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        side: const BorderSide(color: AppColors.stroke),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: 'GoogleSans', fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.cornerXl)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dividerTheme: const DividerThemeData(color: AppColors.divider, thickness: 1, space: 1),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}
