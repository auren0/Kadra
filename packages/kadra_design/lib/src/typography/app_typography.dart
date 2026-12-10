import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'font_registry.dart';

/// Type scale of the app chrome. Obtain via `AppTheme.of(context).typography`.
///
/// Never construct ad-hoc `TextStyle`s with font sizes in feature code;
/// derive from these roles with `copyWith(color: ...)` if needed.
@immutable
final class AppTypography {
  const AppTypography({
    required this.display,
    required this.title,
    required this.heading,
    required this.body,
    required this.bodyStrong,
    required this.label,
    required this.caption,
    required this.mono,
  });

  /// Builds the scale from a [FontRegistry] and text colours.
  factory AppTypography.build({
    required FontRegistry fonts,
    required Color primary,
    required Color secondary,
  }) {
    TextStyle style(
      FontRole role, {
      required double size,
      required double lineHeight,
      required FontWeight weight,
      Color? color,
      List<FontFeature>? features,
      double letterSpacing = 0,
    }) {
      return TextStyle(
        inherit: false,
        fontFamily: fonts.familyFor(role),
        package: fonts.packageFor(role),
        fontFamilyFallback: fonts.fallbackFor(role),
        fontSize: size,
        height: lineHeight / size,
        leadingDistribution: TextLeadingDistribution.even,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        color: color ?? primary,
        fontFeatures: features,
        textBaseline: TextBaseline.alphabetic,
        decoration: TextDecoration.none,
      );
    }

    return AppTypography(
      display: style(
        FontRole.display,
        size: 32,
        lineHeight: 40,
        weight: FontWeight.w600,
        letterSpacing: -0.4,
      ),
      title: style(
        FontRole.ui,
        size: 22,
        lineHeight: 28,
        weight: FontWeight.w600,
      ),
      heading: style(
        FontRole.ui,
        size: 17,
        lineHeight: 24,
        weight: FontWeight.w600,
      ),
      body: style(
        FontRole.ui,
        size: 14,
        lineHeight: 20,
        weight: FontWeight.w400,
      ),
      bodyStrong: style(
        FontRole.ui,
        size: 14,
        lineHeight: 20,
        weight: FontWeight.w600,
      ),
      label: style(
        FontRole.ui,
        size: 13,
        lineHeight: 16,
        weight: FontWeight.w500,
      ),
      caption: style(
        FontRole.ui,
        size: 12,
        lineHeight: 16,
        weight: FontWeight.w400,
        color: secondary,
      ),
      mono: style(
        FontRole.mono,
        size: 13,
        lineHeight: 18,
        weight: FontWeight.w400,
        features: const <FontFeature>[FontFeature.tabularFigures()],
      ),
    );
  }

  final TextStyle display;
  final TextStyle title;
  final TextStyle heading;
  final TextStyle body;
  final TextStyle bodyStrong;
  final TextStyle label;
  final TextStyle caption;

  /// Timecodes and numeric inputs (tabular figures).
  final TextStyle mono;

  List<TextStyle> get _values => <TextStyle>[
    display,
    title,
    heading,
    body,
    bodyStrong,
    label,
    caption,
    mono,
  ];

  static AppTypography lerp(AppTypography a, AppTypography b, double t) {
    TextStyle l(TextStyle x, TextStyle y) => TextStyle.lerp(x, y, t)!;
    return AppTypography(
      display: l(a.display, b.display),
      title: l(a.title, b.title),
      heading: l(a.heading, b.heading),
      body: l(a.body, b.body),
      bodyStrong: l(a.bodyStrong, b.bodyStrong),
      label: l(a.label, b.label),
      caption: l(a.caption, b.caption),
      mono: l(a.mono, b.mono),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppTypography && listEquals(other._values, _values);

  @override
  int get hashCode => Object.hashAll(_values);
}
