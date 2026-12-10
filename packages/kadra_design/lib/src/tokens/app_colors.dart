import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Primitive colour palette.
///
/// Feature code must NOT use these values directly — always go through the
/// semantic [AppColors] obtained from `AppTheme.of(context).colors`.
abstract final class AppPalette {
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);

  static const Color neutral50 = Color(0xFFF7F7F8);
  static const Color neutral100 = Color(0xFFEDEEF0);
  static const Color neutral200 = Color(0xFFDCDEE2);
  static const Color neutral300 = Color(0xFFC2C6CC);
  static const Color neutral400 = Color(0xFF9AA0A8);
  static const Color neutral500 = Color(0xFF6E7580);
  static const Color neutral600 = Color(0xFF515862);
  static const Color neutral700 = Color(0xFF3A4048);
  static const Color neutral800 = Color(0xFF262A30);
  static const Color neutral850 = Color(0xFF1E2126);
  static const Color neutral900 = Color(0xFF16181C);
  static const Color neutral950 = Color(0xFF0E0F12);

  static const Color accent300 = Color(0xFFB4A3FF);
  static const Color accent400 = Color(0xFF9580FF);
  static const Color accent500 = Color(0xFF7A5CFA);
  static const Color accent600 = Color(0xFF6544E0);
  static const Color accent700 = Color(0xFF5034B8);

  static const Color success500 = Color(0xFF2FA36B);
  static const Color warning500 = Color(0xFFE0A100);
  static const Color danger400 = Color(0xFFF2777A);
  static const Color danger500 = Color(0xFFE5484D);
  static const Color danger600 = Color(0xFFC93A3F);
}

/// Semantic colour roles. The only colour API that widgets should use.
@immutable
final class AppColors {
  const AppColors({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceSunken,
    required this.surfaceHover,
    required this.surfacePressed,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textDisabled,
    required this.textOnAccent,
    required this.accent,
    required this.accentHover,
    required this.accentPressed,
    required this.focusRing,
    required this.selection,
    required this.canvasBackdrop,
    required this.success,
    required this.warning,
    required this.danger,
    required this.dangerHover,
    required this.scrim,
  });

  /// App window background.
  final Color background;

  /// Panels, sidebars, cards.
  final Color surface;

  /// Popovers, menus, dialogs.
  final Color surfaceRaised;

  /// Inputs, wells, timeline track background.
  final Color surfaceSunken;
  final Color surfaceHover;
  final Color surfacePressed;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textDisabled;
  final Color textOnAccent;
  final Color accent;
  final Color accentHover;
  final Color accentPressed;

  /// Keyboard focus indicator. Must stay clearly visible in both themes.
  final Color focusRing;

  /// Selection outline / handles on the editor canvas.
  final Color selection;

  /// Area around the artboard / video frame in the editor.
  final Color canvasBackdrop;
  final Color success;
  final Color warning;
  final Color danger;
  final Color dangerHover;

  /// Modal barrier colour.
  final Color scrim;

  static const AppColors light = AppColors(
    background: AppPalette.neutral50,
    surface: AppPalette.white,
    surfaceRaised: AppPalette.white,
    surfaceSunken: AppPalette.neutral100,
    surfaceHover: AppPalette.neutral100,
    surfacePressed: AppPalette.neutral200,
    border: AppPalette.neutral200,
    borderStrong: AppPalette.neutral300,
    textPrimary: AppPalette.neutral900,
    textSecondary: AppPalette.neutral600,
    textDisabled: AppPalette.neutral400,
    textOnAccent: AppPalette.white,
    accent: AppPalette.accent600,
    accentHover: AppPalette.accent500,
    accentPressed: AppPalette.accent700,
    focusRing: AppPalette.accent500,
    selection: AppPalette.accent500,
    canvasBackdrop: AppPalette.neutral200,
    success: AppPalette.success500,
    warning: AppPalette.warning500,
    danger: AppPalette.danger500,
    dangerHover: AppPalette.danger600,
    scrim: Color(0x66000000),
  );

  static const AppColors dark = AppColors(
    background: AppPalette.neutral950,
    surface: AppPalette.neutral900,
    surfaceRaised: AppPalette.neutral850,
    surfaceSunken: AppPalette.black,
    surfaceHover: AppPalette.neutral800,
    surfacePressed: AppPalette.neutral700,
    border: AppPalette.neutral800,
    borderStrong: AppPalette.neutral700,
    textPrimary: AppPalette.neutral50,
    textSecondary: AppPalette.neutral400,
    textDisabled: AppPalette.neutral600,
    textOnAccent: AppPalette.white,
    accent: AppPalette.accent500,
    accentHover: AppPalette.accent400,
    accentPressed: AppPalette.accent600,
    focusRing: AppPalette.accent300,
    selection: AppPalette.accent400,
    canvasBackdrop: AppPalette.neutral950,
    success: AppPalette.success500,
    warning: AppPalette.warning500,
    danger: AppPalette.danger400,
    dangerHover: AppPalette.danger500,
    scrim: Color(0x99000000),
  );

  List<Color> get _values => <Color>[
    background,
    surface,
    surfaceRaised,
    surfaceSunken,
    surfaceHover,
    surfacePressed,
    border,
    borderStrong,
    textPrimary,
    textSecondary,
    textDisabled,
    textOnAccent,
    accent,
    accentHover,
    accentPressed,
    focusRing,
    selection,
    canvasBackdrop,
    success,
    warning,
    danger,
    dangerHover,
    scrim,
  ];

  /// Linear interpolation, used for animated theme switches.
  static AppColors lerp(AppColors a, AppColors b, double t) {
    Color l(Color x, Color y) => Color.lerp(x, y, t)!;
    return AppColors(
      background: l(a.background, b.background),
      surface: l(a.surface, b.surface),
      surfaceRaised: l(a.surfaceRaised, b.surfaceRaised),
      surfaceSunken: l(a.surfaceSunken, b.surfaceSunken),
      surfaceHover: l(a.surfaceHover, b.surfaceHover),
      surfacePressed: l(a.surfacePressed, b.surfacePressed),
      border: l(a.border, b.border),
      borderStrong: l(a.borderStrong, b.borderStrong),
      textPrimary: l(a.textPrimary, b.textPrimary),
      textSecondary: l(a.textSecondary, b.textSecondary),
      textDisabled: l(a.textDisabled, b.textDisabled),
      textOnAccent: l(a.textOnAccent, b.textOnAccent),
      accent: l(a.accent, b.accent),
      accentHover: l(a.accentHover, b.accentHover),
      accentPressed: l(a.accentPressed, b.accentPressed),
      focusRing: l(a.focusRing, b.focusRing),
      selection: l(a.selection, b.selection),
      canvasBackdrop: l(a.canvasBackdrop, b.canvasBackdrop),
      success: l(a.success, b.success),
      warning: l(a.warning, b.warning),
      danger: l(a.danger, b.danger),
      dangerHover: l(a.dangerHover, b.dangerHover),
      scrim: l(a.scrim, b.scrim),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppColors && listEquals(other._values, _values);

  @override
  int get hashCode => Object.hashAll(_values);
}
