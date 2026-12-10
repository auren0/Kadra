import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import '../tokens/design_tokens.dart';

enum AppSurfaceLevel { background, base, raised, sunken }

/// Themed container for panels, cards, popovers.
class AppSurface extends StatelessWidget {
  const AppSurface({
    super.key,
    required this.child,
    this.level = AppSurfaceLevel.base,
    this.padding = EdgeInsets.zero,
    this.radius = AppRadii.lg,
    this.bordered = true,
    this.elevation = 0,
  });

  final Widget child;
  final AppSurfaceLevel level;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool bordered;
  final int elevation;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors c = theme.colors;
    final Color color = switch (level) {
      AppSurfaceLevel.background => c.background,
      AppSurfaceLevel.base => c.surface,
      AppSurfaceLevel.raised => c.surfaceRaised,
      AppSurfaceLevel.sunken => c.surfaceSunken,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: bordered ? Border.all(color: c.border) : null,
        boxShadow: AppElevation.of(elevation, theme.brightness),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
