import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models/app_settings.dart';

/// MY TRACK brand palette constants (dark baseline & shared brand accents).
abstract final class AppColors {
  static const lime = Color(0xFFB7FF00);
  static const brandDark = Color(0xFF121212);
  static const background = Color(0xFF1C1C1E);
  static const surface = Color(0xFF2A2A2D);
  static const surfaceHigh = Color(0xFF34343A);
  static const text = Color(0xFFF5F5F5);
  static const muted = Color(0xFFA0A0A8);
  static const error = Color(0xFFFF637D);
  static const gps = Color(0xFF60A5FA);
  static const warning = Color(0xFFFFC857);
  static const limeTint = Color(0x26B7FF00);
  static const errorTint = Color(0x33FF637D);
}

/// Theme-aware colour tokens for MY TRACK (WCAG AA verified in both modes).
///
/// Electric Lime (`#B7FF00`) remains the filled CTA & route signature paired
/// with Deep Charcoal (`#121212`) text, while [accent] and [chartAccent] step
/// down to deep olive-green on light surfaces so text, icons, and bars remain
/// readable in daylight.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.brandLime,
    required this.onBrandLime,
    required this.accent,
    required this.chartAccent,
    required this.limeTint,
    required this.navBar,
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.border,
    required this.inputBorder,
    required this.text,
    required this.muted,
    required this.error,
    required this.errorTint,
    required this.gps,
    required this.warning,
    required this.mapBackdrop,
    required this.mapGrid,
    required this.mapGuide,
    required this.mapEndMarker,
    required this.mapEndMarkerInner,
    required this.overlayBackdrop,
    required this.checkerLight,
    required this.checkerDark,
  });

  final Brightness brightness;
  final Color brandLime;
  final Color onBrandLime;
  final Color accent;
  final Color chartAccent;
  final Color limeTint;
  final Color navBar;
  final Color background;
  final Color surface;
  final Color surfaceHigh;
  final Color border;
  final Color inputBorder;
  final Color text;
  final Color muted;
  final Color error;
  final Color errorTint;
  final Color gps;
  final Color warning;
  final Color mapBackdrop;
  final Color mapGrid;
  final Color mapGuide;
  final Color mapEndMarker;
  final Color mapEndMarkerInner;
  final Color overlayBackdrop;
  final Color checkerLight;
  final Color checkerDark;

  bool get isDark => brightness == Brightness.dark;

  static const dark = AppPalette(
    brightness: Brightness.dark,
    brandLime: AppColors.lime,
    onBrandLime: AppColors.brandDark,
    accent: AppColors.lime,
    chartAccent: AppColors.lime,
    limeTint: AppColors.limeTint,
    navBar: AppColors.brandDark,
    background: AppColors.background,
    surface: AppColors.surface,
    surfaceHigh: AppColors.surfaceHigh,
    border: AppColors.surfaceHigh,
    inputBorder: AppColors.surfaceHigh,
    text: AppColors.text,
    muted: AppColors.muted,
    error: AppColors.error,
    errorTint: AppColors.errorTint,
    gps: AppColors.gps,
    warning: AppColors.warning,
    mapBackdrop: AppColors.brandDark,
    mapGrid: AppColors.surface,
    mapGuide: Color(0x8CF5F5F5),
    mapEndMarker: AppColors.text,
    mapEndMarkerInner: AppColors.brandDark,
    overlayBackdrop: Color(0xF0121212),
    checkerLight: Color(0xFF2B2D30),
    checkerDark: Color(0xFF1F2124),
  );

  static const light = AppPalette(
    brightness: Brightness.light,
    brandLime: AppColors.lime,
    onBrandLime: AppColors.brandDark,
    accent: Color(0xFF385E00),
    chartAccent: Color(0xFF558200),
    limeTint: Color(0xFFE9F7C4),
    navBar: Color(0xFFFFFFFF),
    background: Color(0xFFF4F5F2),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFE4E8E0),
    border: Color(0xFFD4D9CE),
    inputBorder: Color(0xFF767D71),
    text: AppColors.brandDark,
    muted: Color(0xFF4E5258),
    error: Color(0xFFB81834),
    errorTint: Color(0xFFFCE7EB),
    gps: Color(0xFF1754C2),
    warning: Color(0xFF8A4F00),
    mapBackdrop: Color(0xFFEAECE7),
    mapGrid: Color(0xFFD7DBD2),
    mapGuide: Color(0xA6121212),
    mapEndMarker: AppColors.brandDark,
    mapEndMarkerInner: Color(0xFFFFFFFF),
    overlayBackdrop: Color(0xF2F4F5F2),
    checkerLight: Color(0xFFE8EBE4),
    checkerDark: Color(0xFFD6DBD0),
  );

  static AppPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppPalette>() ?? (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? brandLime,
    Color? onBrandLime,
    Color? accent,
    Color? chartAccent,
    Color? limeTint,
    Color? navBar,
    Color? background,
    Color? surface,
    Color? surfaceHigh,
    Color? border,
    Color? inputBorder,
    Color? text,
    Color? muted,
    Color? error,
    Color? errorTint,
    Color? gps,
    Color? warning,
    Color? mapBackdrop,
    Color? mapGrid,
    Color? mapGuide,
    Color? mapEndMarker,
    Color? mapEndMarkerInner,
    Color? overlayBackdrop,
    Color? checkerLight,
    Color? checkerDark,
  }) => AppPalette(
    brightness: brightness ?? this.brightness,
    brandLime: brandLime ?? this.brandLime,
    onBrandLime: onBrandLime ?? this.onBrandLime,
    accent: accent ?? this.accent,
    chartAccent: chartAccent ?? this.chartAccent,
    limeTint: limeTint ?? this.limeTint,
    navBar: navBar ?? this.navBar,
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceHigh: surfaceHigh ?? this.surfaceHigh,
    border: border ?? this.border,
    inputBorder: inputBorder ?? this.inputBorder,
    text: text ?? this.text,
    muted: muted ?? this.muted,
    error: error ?? this.error,
    errorTint: errorTint ?? this.errorTint,
    gps: gps ?? this.gps,
    warning: warning ?? this.warning,
    mapBackdrop: mapBackdrop ?? this.mapBackdrop,
    mapGrid: mapGrid ?? this.mapGrid,
    mapGuide: mapGuide ?? this.mapGuide,
    mapEndMarker: mapEndMarker ?? this.mapEndMarker,
    mapEndMarkerInner: mapEndMarkerInner ?? this.mapEndMarkerInner,
    overlayBackdrop: overlayBackdrop ?? this.overlayBackdrop,
    checkerLight: checkerLight ?? this.checkerLight,
    checkerDark: checkerDark ?? this.checkerDark,
  );

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    if (t <= 0) return this;
    if (t >= 1) return other;
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      brandLime: Color.lerp(brandLime, other.brandLime, t)!,
      onBrandLime: Color.lerp(onBrandLime, other.onBrandLime, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      chartAccent: Color.lerp(chartAccent, other.chartAccent, t)!,
      limeTint: Color.lerp(limeTint, other.limeTint, t)!,
      navBar: Color.lerp(navBar, other.navBar, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      border: Color.lerp(border, other.border, t)!,
      inputBorder: Color.lerp(inputBorder, other.inputBorder, t)!,
      text: Color.lerp(text, other.text, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorTint: Color.lerp(errorTint, other.errorTint, t)!,
      gps: Color.lerp(gps, other.gps, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      mapBackdrop: Color.lerp(mapBackdrop, other.mapBackdrop, t)!,
      mapGrid: Color.lerp(mapGrid, other.mapGrid, t)!,
      mapGuide: Color.lerp(mapGuide, other.mapGuide, t)!,
      mapEndMarker: Color.lerp(mapEndMarker, other.mapEndMarker, t)!,
      mapEndMarkerInner: Color.lerp(mapEndMarkerInner, other.mapEndMarkerInner, t)!,
      overlayBackdrop: Color.lerp(overlayBackdrop, other.overlayBackdrop, t)!,
      checkerLight: Color.lerp(checkerLight, other.checkerLight, t)!,
      checkerDark: Color.lerp(checkerDark, other.checkerDark, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette => AppPalette.of(this);
}

extension AppThemeModeFlutter on AppThemeMode {
  ThemeMode get flutterMode => switch (this) {
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.system => ThemeMode.system,
  };
}

/// Maps a normalised speed ratio in `[0.0, 1.0]` (`0` = slowest, `1` = fastest)
/// to a readable heat gradient (coral red -> amber -> Electric Lime).
Color paceColorForRatio(double ratio) {
  final t = ratio.clamp(0.0, 1.0);
  if (t <= 0.5) return Color.lerp(const Color(0xFFFF5C6C), AppColors.warning, t * 2)!;
  return Color.lerp(AppColors.warning, AppColors.lime, (t - 0.5) * 2)!;
}

abstract final class AppRadius {
  static const card = 16.0;
  static const button = 24.0;
}

abstract final class AppTheme {
  static const fontFamily = 'Inter';

  static SystemUiOverlayStyle systemOverlayStyle(Brightness brightness) => brightness == Brightness.dark
      ? const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: AppColors.brandDark,
          systemNavigationBarIconBrightness: Brightness.light,
        )
      : const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: Color(0xFFFFFFFF),
          systemNavigationBarIconBrightness: Brightness.dark,
          systemNavigationBarDividerColor: Color(0xFFD4D9CE),
        );

  static ThemeData dark() => _build(AppPalette.dark);

  static ThemeData light() => _build(AppPalette.light);

  static ThemeData _build(AppPalette p) {
    final isDark = p.isDark;
    final scheme = isDark
        ? ColorScheme.dark(
            primary: p.brandLime,
            onPrimary: p.onBrandLime,
            secondary: p.brandLime,
            onSecondary: p.onBrandLime,
            surface: p.background,
            onSurface: p.text,
            surfaceContainerHighest: p.surface,
            error: p.error,
            onError: Colors.black,
            outline: p.border,
          )
        : ColorScheme.light(
            primary: p.accent,
            onPrimary: Colors.white,
            secondary: p.accent,
            onSecondary: Colors.white,
            surface: p.background,
            onSurface: p.text,
            surfaceContainerHighest: p.surface,
            error: p.error,
            onError: Colors.white,
            outline: p.inputBorder,
          );

    final base = ThemeData(
      brightness: p.brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: p.background,
      useMaterial3: true,
      extensions: [p],
    );

    final text = base.textTheme.apply(bodyColor: p.text, displayColor: p.text);
    final overlay = systemOverlayStyle(p.brightness);

    return base.copyWith(
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: overlay,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: p.text,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: p.text),
      ),
      tabBarTheme: TabBarThemeData(
        indicatorColor: p.accent,
        labelColor: p.text,
        unselectedLabelColor: p.muted,
        dividerColor: p.border,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.navBar,
        indicatorColor: isDark ? Colors.transparent : p.limeTint,
        surfaceTintColor: Colors.transparent,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: fontFamily,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? p.accent : p.muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(color: states.contains(WidgetState.selected) ? p.accent : p.muted, size: 24),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.brandLime,
        foregroundColor: p.onBrandLime,
        elevation: isDark ? 2 : 1,
        focusElevation: 2,
        hoverElevation: 3,
        highlightElevation: 3,
        shape: isDark
            ? null
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: p.chartAccent),
              ),
        extendedTextStyle: const TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w700),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.brandLime,
          foregroundColor: p.onBrandLime,
          disabledBackgroundColor: isDark ? p.brandLime.withValues(alpha: 0.35) : p.surfaceHigh,
          disabledForegroundColor: isDark ? Colors.black54 : p.muted,
          minimumSize: const Size.fromHeight(54),
          side: isDark ? null : BorderSide(color: p.chartAccent),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button + 4)),
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          minimumSize: const Size.fromHeight(50),
          side: BorderSide(color: p.inputBorder),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button + 4)),
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accent,
          textStyle: const TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        hintStyle: TextStyle(color: p.muted),
        labelStyle: TextStyle(color: p.muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.accent, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.error, width: 1.8),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: p.surface,
        selectedColor: p.limeTint,
        checkmarkColor: p.accent,
        side: BorderSide(color: isDark ? p.border : p.inputBorder),
        labelStyle: TextStyle(fontFamily: fontFamily, color: p.text, fontSize: 13, fontWeight: FontWeight.w500),
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: p.chartAccent,
        inactiveTrackColor: p.surfaceHigh,
        thumbColor: p.accent,
        overlayColor: p.accent.withValues(alpha: 0.16),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? p.surfaceHigh : p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: isDark ? 4 : 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: isDark ? BorderSide.none : BorderSide(color: p.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: p.muted.withValues(alpha: 0.45),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? p.surfaceHigh : AppColors.background,
        contentTextStyle: const TextStyle(fontFamily: fontFamily, color: AppColors.text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onBrandLime : p.muted),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.brandLime : p.surfaceHigh,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => isDark ? Colors.transparent : (s.contains(WidgetState.selected) ? p.chartAccent : p.inputBorder),
        ),
        trackOutlineWidth: WidgetStatePropertyAll(isDark ? 0 : 1.2),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.chartAccent, linearTrackColor: p.surfaceHigh),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(iconColor: p.accent),
    );
  }
}
