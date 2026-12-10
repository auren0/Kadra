import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import '../tokens/design_tokens.dart';

/// Resizable split view layout of the Kadra design system.
///
/// Divides a region into two panes separated by an interactive, draggable divider.
/// Supports both horizontal and vertical axes, keyboard adjustment (arrows),
/// minimum size constraints, and adaptive resizing without layout overflow.
class AppSplitView extends StatefulWidget {
  const AppSplitView({
    super.key,
    required this.leading,
    required this.trailing,
    this.axis = Axis.horizontal,
    this.fraction = 0.5,
    this.onFractionChanged,
    this.minLeadingSize = 100.0,
    this.minTrailingSize = 100.0,
    this.dividerThickness = 8.0,
    this.focusNode,
  });

  /// The first or upper/left pane.
  final Widget leading;

  /// The second or lower/right pane.
  final Widget trailing;

  /// Layout axis (horizontal divides columns, vertical divides rows).
  final Axis axis;

  /// Relative split fraction for the leading pane (between 0.0 and 1.0).
  final double fraction;

  /// Callback when the fraction is changed via drag or keyboard.
  final ValueChanged<double>? onFractionChanged;

  /// Minimum extent in logical pixels for the leading pane.
  final double minLeadingSize;

  /// Minimum extent in logical pixels for the trailing pane.
  final double minTrailingSize;

  /// Interactive thickness of the separator divider.
  final double dividerThickness;

  /// Focus node for divider keyboard interaction.
  final FocusNode? focusNode;

  @override
  State<AppSplitView> createState() => _AppSplitViewState();
}

class _AppSplitViewState extends State<AppSplitView> {
  FocusNode? _internalFocusNode;
  late double _internalFraction;
  bool _isHovered = false;
  bool _isFocused = false;
  bool _isDragging = false;

  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _internalFraction = widget.fraction;
    _effectiveFocusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(AppSplitView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fraction != oldWidget.fraction) {
      _internalFraction = widget.fraction;
    }
    if (widget.focusNode != oldWidget.focusNode) {
      oldWidget.focusNode?.removeListener(_handleFocusChange);
      _internalFocusNode?.removeListener(_handleFocusChange);
      if (oldWidget.focusNode == null) {
        _internalFocusNode?.dispose();
        _internalFocusNode = null;
      }
      _effectiveFocusNode.addListener(_handleFocusChange);
    }
  }

  @override
  void dispose() {
    _effectiveFocusNode.removeListener(_handleFocusChange);
    _internalFocusNode?.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (_isFocused != _effectiveFocusNode.hasFocus) {
      setState(() => _isFocused = _effectiveFocusNode.hasFocus);
    }
  }

  void _updateFraction(double newFraction, double totalExtent) {
    if (totalExtent <= 0) return;

    final double minFraction = (widget.minLeadingSize / totalExtent).clamp(
      0.0,
      1.0,
    );
    final double maxFraction =
        ((totalExtent - widget.minTrailingSize) / totalExtent).clamp(0.0, 1.0);

    final double clamped;
    if (minFraction > maxFraction) {
      clamped = 0.5;
    } else {
      clamped = newFraction.clamp(minFraction, maxFraction);
    }

    if (clamped != _internalFraction) {
      setState(() => _internalFraction = clamped);
      widget.onFractionChanged?.call(clamped);
    }
  }

  void _step(double delta, double totalExtent) {
    _updateFraction(_internalFraction + delta, totalExtent);
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final bool isHorizontal = widget.axis == Axis.horizontal;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double maxExtent = isHorizontal
            ? constraints.maxWidth
            : constraints.maxHeight;

        final double totalUsableExtent = (maxExtent - widget.dividerThickness)
            .clamp(0.0, double.infinity);

        // Clamp fraction to bounds
        final double minFraction = totalUsableExtent > 0
            ? (widget.minLeadingSize / totalUsableExtent).clamp(0.0, 1.0)
            : 0.0;
        final double maxFraction = totalUsableExtent > 0
            ? ((totalUsableExtent - widget.minTrailingSize) / totalUsableExtent)
                  .clamp(0.0, 1.0)
            : 1.0;

        final double effectiveFraction;
        if (minFraction > maxFraction) {
          effectiveFraction = 0.5;
        } else {
          effectiveFraction = _internalFraction.clamp(minFraction, maxFraction);
        }

        final double leadingSize = totalUsableExtent * effectiveFraction;
        final double trailingSize = (totalUsableExtent - leadingSize).clamp(
          0.0,
          double.infinity,
        );

        final Widget dividerWidget = FocusableActionDetector(
          focusNode: _effectiveFocusNode,
          mouseCursor: isHorizontal
              ? SystemMouseCursors.resizeColumn
              : SystemMouseCursors.resizeRow,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.arrowLeft): _SplitStepIntent(
              -0.02,
            ),
            SingleActivator(LogicalKeyboardKey.arrowRight): _SplitStepIntent(
              0.02,
            ),
            SingleActivator(LogicalKeyboardKey.arrowUp): _SplitStepIntent(
              -0.02,
            ),
            SingleActivator(LogicalKeyboardKey.arrowDown): _SplitStepIntent(
              0.02,
            ),
          },
          actions: <Type, Action<Intent>>{
            _SplitStepIntent: CallbackAction<_SplitStepIntent>(
              onInvoke: (_SplitStepIntent intent) {
                _step(intent.delta, totalUsableExtent);
                return null;
              },
            ),
          },
          child: MouseRegion(
            onEnter: (_) => setState(() => _isHovered = true),
            onExit: (_) => setState(() => _isHovered = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: isHorizontal
                  ? (_) => setState(() => _isDragging = true)
                  : null,
              onHorizontalDragUpdate: isHorizontal
                  ? (DragUpdateDetails details) {
                      if (totalUsableExtent > 0) {
                        final double delta =
                            details.primaryDelta! / totalUsableExtent;
                        _updateFraction(
                          _internalFraction + delta,
                          totalUsableExtent,
                        );
                      }
                    }
                  : null,
              onHorizontalDragEnd: isHorizontal
                  ? (_) => setState(() => _isDragging = false)
                  : null,
              onVerticalDragStart: !isHorizontal
                  ? (_) => setState(() => _isDragging = true)
                  : null,
              onVerticalDragUpdate: !isHorizontal
                  ? (DragUpdateDetails details) {
                      if (totalUsableExtent > 0) {
                        final double delta =
                            details.primaryDelta! / totalUsableExtent;
                        _updateFraction(
                          _internalFraction + delta,
                          totalUsableExtent,
                        );
                      }
                    }
                  : null,
              onVerticalDragEnd: !isHorizontal
                  ? (_) => setState(() => _isDragging = false)
                  : null,
              child: SizedBox(
                width: isHorizontal ? widget.dividerThickness : null,
                height: !isHorizontal ? widget.dividerThickness : null,
                child: Center(
                  child: Container(
                    width: isHorizontal ? 2.0 : 28.0,
                    height: isHorizontal ? 28.0 : 2.0,
                    decoration: BoxDecoration(
                      color: (_isDragging || _isHovered)
                          ? colors.accent
                          : _isFocused
                          ? colors.focusRing
                          : colors.borderStrong,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      boxShadow: _isFocused
                          ? <BoxShadow>[
                              BoxShadow(
                                color: colors.focusRing.withValues(alpha: 0.4),
                                spreadRadius: 2.0,
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        if (isHorizontal) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: leadingSize,
                child: ClipRect(child: widget.leading),
              ),
              dividerWidget,
              SizedBox(
                width: trailingSize,
                child: ClipRect(child: widget.trailing),
              ),
            ],
          );
        } else {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: leadingSize,
                child: ClipRect(child: widget.leading),
              ),
              dividerWidget,
              SizedBox(
                height: trailingSize,
                child: ClipRect(child: widget.trailing),
              ),
            ],
          );
        }
      },
    );
  }
}

class _SplitStepIntent extends Intent {
  const _SplitStepIntent(this.delta);
  final double delta;
}
