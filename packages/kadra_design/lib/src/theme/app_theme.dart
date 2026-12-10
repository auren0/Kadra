import 'package:flutter/widgets.dart';

import '../icons/app_icon.dart';
import '../tokens/app_colors.dart';
import '../tokens/design_tokens.dart';
import '../typography/app_typography.dart';
import '../typography/font_registry.dart';

/// User preference for the colour scheme.
enum AppThemeMode { system, light, dark }

/// Complete visual configuration of the app chrome.
@immutable
final class AppThemeData {
  const AppThemeData({
    required this.brightness,
    required this.colors,
    required this.typography,
    this.density = AppDensity.comfortable,
  });

  factory AppThemeData.light({
    FontRegistry? fonts,
    AppDensity density = AppDensity.comfortable,
  }) => AppThemeData._build(Brightness.light, AppColors.light, fonts, density);

  factory AppThemeData.dark({
    FontRegistry? fonts,
    AppDensity density = AppDensity.comfortable,
  }) => AppThemeData._build(Brightness.dark, AppColors.dark, fonts, density);

  factory AppThemeData.forBrightness(
    Brightness brightness, {
    FontRegistry? fonts,
    AppDensity density = AppDensity.comfortable,
  }) => brightness == Brightness.dark
      ? AppThemeData.dark(fonts: fonts, density: density)
      : AppThemeData.light(fonts: fonts, density: density);

  factory AppThemeData._build(
    Brightness brightness,
    AppColors colors,
    FontRegistry? fonts,
    AppDensity density,
  ) {
    return AppThemeData(
      brightness: brightness,
      colors: colors,
      density: density,
      typography: AppTypography.build(
        fonts: fonts ?? FontRegistry.defaults(),
        primary: colors.textPrimary,
        secondary: colors.textSecondary,
      ),
    );
  }

  final Brightness brightness;
  final AppColors colors;
  final AppTypography typography;
  final AppDensity density;

  AppThemeData copyWith({
    Brightness? brightness,
    AppColors? colors,
    AppTypography? typography,
    AppDensity? density,
  }) => AppThemeData(
    brightness: brightness ?? this.brightness,
    colors: colors ?? this.colors,
    typography: typography ?? this.typography,
    density: density ?? this.density,
  );

  static AppThemeData lerp(AppThemeData a, AppThemeData b, double t) =>
      AppThemeData(
        brightness: t < 0.5 ? a.brightness : b.brightness,
        colors: AppColors.lerp(a.colors, b.colors, t),
        typography: AppTypography.lerp(a.typography, b.typography, t),
        density: t < 0.5 ? a.density : b.density,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppThemeData &&
          other.brightness == brightness &&
          other.colors == colors &&
          other.typography == typography &&
          other.density == density;

  @override
  int get hashCode => Object.hash(brightness, colors, typography, density);
}

/// Provides [AppThemeData] to the subtree. Prefer [AppThemeScope], which also
/// sets the default text style and icon theme.
class AppTheme extends InheritedWidget {
  const AppTheme({super.key, required this.data, required super.child});

  final AppThemeData data;

  static AppThemeData of(BuildContext context) {
    final AppThemeData? data = maybeOf(context);
    assert(data != null, 'No AppTheme found. Wrap the app in AppThemeScope.');
    return data!;
  }

  static AppThemeData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppTheme>()?.data;

  @override
  bool updateShouldNotify(AppTheme oldWidget) => data != oldWidget.data;
}

/// Installs the theme plus matching [DefaultTextStyle] and [IconTheme].
class AppThemeScope extends StatelessWidget {
  const AppThemeScope({super.key, required this.data, required this.child});

  final AppThemeData data;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppTheme(
      data: data,
      child: DefaultTextStyle(
        style: data.typography.body,
        child: IconTheme(
          data: IconThemeData(
            color: data.colors.textPrimary,
            size: AppIconSize.md,
          ),
          child: child,
        ),
      ),
    );
  }
}
