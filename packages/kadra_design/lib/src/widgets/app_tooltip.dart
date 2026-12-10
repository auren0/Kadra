import 'dart:async';

import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import '../tokens/design_tokens.dart';
import '../typography/app_typography.dart';

/// Lightweight, accessible tooltip overlay of the Kadra design system.
///
/// Automatically presents on pointer hover and keyboard focus.
/// Positions relative to the anchor widget and clamps to screen bounds to avoid overflows.
/// Backed by [OverlayPortal] to ensure leak-free lifecycle management.
class AppTooltip extends StatefulWidget {
  const AppTooltip({
    super.key,
    required this.message,
    required this.child,
    this.waitDuration = const Duration(milliseconds: 300),
    this.preferBelow = false,
  });

  /// The tooltip message displayed inside the bubble.
  final String message;

  /// The target widget wrapped by the tooltip.
  final Widget child;

  /// Duration to wait before displaying the tooltip on pointer hover.
  final Duration waitDuration;

  /// Whether to prefer positioning below the target.
  final bool preferBelow;

  @override
  State<AppTooltip> createState() => _AppTooltipState();
}

class _AppTooltipState extends State<AppTooltip> {
  final OverlayPortalController _portalController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();

  Timer? _showTimer;
  bool _isHovered = false;
  bool _isFocused = false;

  @override
  void dispose() {
    _showTimer?.cancel();
    if (_portalController.isShowing) {
      _portalController.hide();
    }
    super.dispose();
  }

  void _scheduleShow() {
    _showTimer?.cancel();
    _showTimer = Timer(widget.waitDuration, () {
      if (mounted &&
          (_isHovered || _isFocused) &&
          !_portalController.isShowing) {
        _portalController.show();
      }
    });
  }

  void _hideImmediately() {
    _showTimer?.cancel();
    if (_portalController.isShowing) {
      _portalController.hide();
    }
  }

  void _handleHover(bool hovered) {
    _isHovered = hovered;
    if (hovered) {
      _scheduleShow();
    } else if (!_isFocused) {
      _hideImmediately();
    }
  }

  void _handleFocus(bool focused) {
    _isFocused = focused;
    if (focused) {
      if (!_portalController.isShowing) {
        _portalController.show();
      }
    } else if (!_isHovered) {
      _hideImmediately();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return Semantics(
      tooltip: widget.message,
      child: FocusableActionDetector(
        onShowFocusHighlight: _handleFocus,
        child: MouseRegion(
          onEnter: (_) => _handleHover(true),
          onExit: (_) => _handleHover(false),
          child: CompositedTransformTarget(
            link: _layerLink,
            child: OverlayPortal(
              controller: _portalController,
              overlayChildBuilder: (BuildContext overlayContext) {
                return _TooltipOverlay(
                  layerLink: _layerLink,
                  message: widget.message,
                  preferBelow: widget.preferBelow,
                  colors: colors,
                  typography: theme.typography,
                  brightness: theme.brightness,
                  anchorContext: context,
                );
              },
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _TooltipOverlay extends StatelessWidget {
  const _TooltipOverlay({
    required this.layerLink,
    required this.message,
    required this.preferBelow,
    required this.colors,
    required this.typography,
    required this.brightness,
    required this.anchorContext,
  });

  final LayerLink layerLink;
  final String message;
  final bool preferBelow;
  final AppColors colors;
  final AppTypography typography;
  final Brightness brightness;
  final BuildContext anchorContext;

  @override
  Widget build(BuildContext context) {
    final Size screenSize = MediaQuery.sizeOf(context);
    final RenderBox? targetBox = anchorContext.findRenderObject() as RenderBox?;
    if (targetBox == null || !targetBox.hasSize) {
      return const SizedBox.shrink();
    }

    final Offset targetGlobal = targetBox.localToGlobal(Offset.zero);
    final Rect targetRect = targetGlobal & targetBox.size;

    // Determine vertical position:
    // If not preferBelow, try above if there is at least 36px space from screen top.
    final bool showBelow = preferBelow
        ? (targetRect.bottom + 44 <= screenSize.height || targetRect.top < 44)
        : (targetRect.top < 36);

    final double verticalOffset = showBelow ? (targetRect.height + 6.0) : -6.0;

    return Positioned.fill(
      child: IgnorePointer(
        child: CustomSingleChildLayout(
          delegate: _TooltipLayoutDelegate(
            targetRect: targetRect,
            screenSize: screenSize,
            verticalOffset: verticalOffset,
            showBelow: showBelow,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: colors.border),
              boxShadow: AppElevation.of(2, brightness),
            ),
            child: Text(
              message,
              style: typography.caption.copyWith(color: colors.textPrimary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

class _TooltipLayoutDelegate extends SingleChildLayoutDelegate {
  _TooltipLayoutDelegate({
    required this.targetRect,
    required this.screenSize,
    required this.verticalOffset,
    required this.showBelow,
  });

  final Rect targetRect;
  final Size screenSize;
  final double verticalOffset;
  final bool showBelow;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return constraints.loosen().copyWith(
      maxWidth: (screenSize.width - 24.0).clamp(60.0, 320.0),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // Center horizontally over anchor, clamp within screen
    double left = targetRect.center.dx - (childSize.width / 2.0);
    left = left.clamp(8.0, screenSize.width - childSize.width - 8.0);

    // Vertical placement
    double top;
    if (showBelow) {
      top = targetRect.bottom + 6.0;
    } else {
      top = targetRect.top - childSize.height - 6.0;
    }
    top = top.clamp(8.0, screenSize.height - childSize.height - 8.0);

    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_TooltipLayoutDelegate oldDelegate) {
    return targetRect != oldDelegate.targetRect ||
        screenSize != oldDelegate.screenSize ||
        verticalOffset != oldDelegate.verticalOffset ||
        showBelow != oldDelegate.showBelow;
  }
}
