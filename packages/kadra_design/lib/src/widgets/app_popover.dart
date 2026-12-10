import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/design_tokens.dart';
import 'app_surface.dart';

/// Controller for an [AppPopover].
class AppPopoverController extends ChangeNotifier {
  bool _isOpen = false;

  /// Whether the popover is currently open.
  bool get isOpen => _isOpen;

  /// Opens the popover.
  void open() {
    if (!_isOpen) {
      _isOpen = true;
      notifyListeners();
    }
  }

  /// Closes the popover.
  void close() {
    if (_isOpen) {
      _isOpen = false;
      notifyListeners();
    }
  }

  /// Toggles the popover open state.
  void toggle() {
    _isOpen = !_isOpen;
    notifyListeners();
  }
}

/// Anchored flyout container of the Kadra design system.
///
/// Anchors to [child], dynamically positioning above or below based on viewport boundaries.
/// Includes modal barrier dismissal, Escape dismissal, focus trapping, and leak-free lifecycle.
class AppPopover extends StatefulWidget {
  const AppPopover({
    super.key,
    required this.child,
    required this.contentBuilder,
    this.controller,
    this.barrierDismissible = true,
    this.width = 280.0,
    this.maxHeight = 360.0,
    this.padding,
  });

  /// Anchor widget that triggers or anchors the popover.
  final Widget child;

  /// Builder for the content displayed inside the popover surface.
  final WidgetBuilder contentBuilder;

  /// Optional external controller. If null, an internal controller is managed.
  final AppPopoverController? controller;

  /// Whether clicking outside the popover dismisses it.
  final bool barrierDismissible;

  /// Fixed width of the popover flyout.
  final double width;

  /// Maximum vertical height of the popover flyout.
  final double maxHeight;

  /// Inner padding of the popover surface.
  final EdgeInsetsGeometry? padding;

  @override
  State<AppPopover> createState() => _AppPopoverState();
}

class _AppPopoverState extends State<AppPopover> {
  final OverlayPortalController _overlayPortalController =
      OverlayPortalController();
  final LayerLink _layerLink = LayerLink();

  AppPopoverController? _internalController;
  FocusNode? _priorFocus;

  AppPopoverController get _effectiveController =>
      widget.controller ?? (_internalController ??= AppPopoverController());

  @override
  void initState() {
    super.initState();
    _effectiveController.addListener(_handleControllerChange);
    if (_effectiveController.isOpen) {
      _overlayPortalController.show();
    }
  }

  @override
  void didUpdateWidget(AppPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller?.removeListener(_handleControllerChange);
      if (oldWidget.controller == null) {
        _internalController?.dispose();
        _internalController = null;
      }
      _effectiveController.addListener(_handleControllerChange);
    }
  }

  @override
  void dispose() {
    _effectiveController.removeListener(_handleControllerChange);
    _internalController?.dispose();
    if (_overlayPortalController.isShowing) {
      _overlayPortalController.hide();
    }
    super.dispose();
  }

  void _handleControllerChange() {
    if (_effectiveController.isOpen) {
      if (!_overlayPortalController.isShowing) {
        _priorFocus = FocusManager.instance.primaryFocus;
        _overlayPortalController.show();
      }
    } else {
      if (_overlayPortalController.isShowing) {
        _overlayPortalController.hide();
        if (_priorFocus != null && _priorFocus!.canRequestFocus) {
          _priorFocus!.requestFocus();
        }
      }
    }
  }

  void _closePopover() {
    _effectiveController.close();
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);

    return CompositedTransformTarget(
      link: _layerLink,
      child: OverlayPortal(
        controller: _overlayPortalController,
        overlayChildBuilder: (BuildContext overlayContext) {
          return AppThemeScope(
            data: theme,
            child: _PopoverOverlayHost(
              layerLink: _layerLink,
              barrierDismissible: widget.barrierDismissible,
              width: widget.width,
              maxHeight: widget.maxHeight,
              padding: widget.padding,
              anchorContext: context,
              onClose: _closePopover,
              contentBuilder: widget.contentBuilder,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _PopoverOverlayHost extends StatelessWidget {
  const _PopoverOverlayHost({
    required this.layerLink,
    required this.barrierDismissible,
    required this.width,
    required this.maxHeight,
    required this.padding,
    required this.anchorContext,
    required this.onClose,
    required this.contentBuilder,
  });

  final LayerLink layerLink;
  final bool barrierDismissible;
  final double width;
  final double maxHeight;
  final EdgeInsetsGeometry? padding;
  final BuildContext anchorContext;
  final VoidCallback onClose;
  final WidgetBuilder contentBuilder;

  @override
  Widget build(BuildContext context) {
    final Size screenSize = MediaQuery.sizeOf(context);
    final RenderBox? targetBox = anchorContext.findRenderObject() as RenderBox?;
    if (targetBox == null || !targetBox.hasSize) {
      return const SizedBox.shrink();
    }

    final Offset targetGlobal = targetBox.localToGlobal(Offset.zero);
    final Rect targetRect = targetGlobal & targetBox.size;

    return FocusScope(
      autofocus: true,
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.escape): _PopoverEscapeIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            _PopoverEscapeIntent: CallbackAction<_PopoverEscapeIntent>(
              onInvoke: (_) {
                if (barrierDismissible) {
                  onClose();
                }
                return null;
              },
            ),
          },
          child: Stack(
            children: <Widget>[
              // Barrier
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: barrierDismissible ? onClose : null,
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
              // Positioned Popover Surface
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _PopoverLayoutDelegate(
                    targetRect: targetRect,
                    screenSize: screenSize,
                    requestedWidth: width,
                    requestedMaxHeight: maxHeight,
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {}, // Prevent taps inside popover from closing barrier
                    child: AppSurface(
                      level: AppSurfaceLevel.raised,
                      elevation: 3,
                      radius: AppRadii.lg,
                      padding: padding ?? const EdgeInsets.all(AppSpacing.md),
                      child: SingleChildScrollView(
                        child: contentBuilder(context),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PopoverEscapeIntent extends Intent {
  const _PopoverEscapeIntent();
}

class _PopoverLayoutDelegate extends SingleChildLayoutDelegate {
  _PopoverLayoutDelegate({
    required this.targetRect,
    required this.screenSize,
    required this.requestedWidth,
    required this.requestedMaxHeight,
  });

  final Rect targetRect;
  final Size screenSize;
  final double requestedWidth;
  final double requestedMaxHeight;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final double maxWidth = (screenSize.width - 16.0).clamp(
      120.0,
      requestedWidth,
    );
    final double maxHeight = (screenSize.height - 32.0).clamp(
      100.0,
      requestedMaxHeight,
    );
    return BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // Horizontally: align left with anchor, clamped within screen padding
    double left = targetRect.left;
    if (left + childSize.width > screenSize.width - 8.0) {
      left = screenSize.width - childSize.width - 8.0;
    }
    if (left < 8.0) left = 8.0;

    // Vertically: prefer below. If not enough space below, flip above.
    final double spaceBelow = screenSize.height - targetRect.bottom;
    final double spaceAbove = targetRect.top;

    double top;
    if (spaceBelow >= childSize.height + 8.0 || spaceBelow >= spaceAbove) {
      top = targetRect.bottom + 4.0;
    } else {
      top = targetRect.top - childSize.height - 4.0;
    }

    top = top.clamp(8.0, screenSize.height - childSize.height - 8.0);
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_PopoverLayoutDelegate oldDelegate) {
    return targetRect != oldDelegate.targetRect ||
        screenSize != oldDelegate.screenSize ||
        requestedWidth != oldDelegate.requestedWidth ||
        requestedMaxHeight != oldDelegate.requestedMaxHeight;
  }
}
