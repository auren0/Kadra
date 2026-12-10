import 'package:flutter/widgets.dart';

/// Spacing scale (4 px grid). Use these instead of magic numbers.
abstract final class AppSpacing {
  static const double none = 0;
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

/// Corner radii.
abstract final class AppRadii {
  static const double none = 0;
  static const double sm = 4;
  static const double md = 8;
  static const double lg = 12;
  static const double xl = 16;
  static const double pill = 999;
}

/// Motion durations. Respect `MediaQuery.disableAnimationsOf(context)`:
/// use [AppMotion.resolve] instead of the raw constants in widgets.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 100);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 320);

  static const Curve standard = Curves.easeInOutCubic;
  static const Curve emphasized = Curves.easeOutCubic;

  /// Returns [Duration.zero] when the platform asks to reduce motion.
  static Duration resolve(BuildContext context, Duration duration) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false
      ? Duration.zero
      : duration;
}

/// Interaction density. Chosen from the primary input modality:
/// touch → [comfortable], mouse/trackpad → [compact].
enum AppDensity {
  /// Pointer-first (desktop). Minimum hit target 32 logical px.
  compact(minHitTarget: 32, controlHeight: 32),

  /// Touch-first (phones, tablets). Minimum hit target 44 logical px
  /// (Apple HIG minimum; Android recommends 48 — revisit with usability tests).
  comfortable(minHitTarget: 44, controlHeight: 44);

  const AppDensity({required this.minHitTarget, required this.controlHeight});

  final double minHitTarget;
  final double controlHeight;
}

/// Elevation shadows per level (0 = flat).
abstract final class AppElevation {
  static List<BoxShadow> of(int level, Brightness brightness) {
    if (level <= 0) return const <BoxShadow>[];
    final bool dark = brightness == Brightness.dark;
    final double blur = 4.0 * level;
    final double dy = 1.0 * level;
    return <BoxShadow>[
      BoxShadow(
        color: dark ? const Color(0x66000000) : const Color(0x1F000000),
        blurRadius: blur,
        offset: Offset(0, dy),
      ),
    ];
  }
}
