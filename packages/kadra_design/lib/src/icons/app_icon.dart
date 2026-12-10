import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_icons.dart';

/// Standard icon sizes.
abstract final class AppIconSize {
  static const double sm = 16;
  static const double md = 20;
  static const double lg = 24;
  static const double xl = 32;
}

/// The single widget used to display interface icons.
///
/// ```dart
/// const AppIcon(AppIcons.play)                 // regular, inherited size
/// const AppIcon(AppIcons.play, filled: true)   // filled variant (selected / active)
/// ```
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.glyph, {
    super.key,
    this.filled = false,
    this.size,
    this.color,
    this.semanticLabel,
  });

  final AppIconGlyph glyph;

  /// Filled variant: use for selected/active state, Regular otherwise.
  final bool filled;

  /// Defaults to the ambient [IconTheme] size, then [AppIconSize.md].
  final double? size;

  /// Defaults to the ambient [IconTheme] colour, then `colors.textPrimary`.
  final Color? color;

  /// Required for icon-only controls that have no visible text label.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final IconThemeData iconTheme = IconTheme.of(context);
    final double resolvedSize = size ?? iconTheme.size ?? AppIconSize.md;
    final Color resolvedColor =
        color ??
        iconTheme.color ??
        AppTheme.maybeOf(context)?.colors.textPrimary ??
        const Color(0xFF000000);
    return Icon(
      glyph.resolve(size: resolvedSize, filled: filled),
      size: resolvedSize,
      color: resolvedColor,
      semanticLabel: semanticLabel,
    );
  }
}
