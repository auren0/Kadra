import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import '../tokens/design_tokens.dart';

/// Range slider of the Kadra design system.
///
/// Supports smooth pointer dragging, keyboard focus navigation (arrows, PageUp/Down, Home/End),
/// discrete divisions snapping, and accessible semantics.
class AppSlider extends StatefulWidget {
  const AppSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.formatValue,
    this.showValue = false,
    this.leading,
    this.trailing,
  });

  /// Current slider value.
  final double value;

  /// Callback when the value changes. If null, slider is disabled.
  final ValueChanged<double>? onChanged;

  /// Minimum value of the range.
  final double min;

  /// Maximum value of the range.
  final double max;

  /// Optional discrete division count.
  final int? divisions;

  /// Focus node for keyboard interactions.
  final FocusNode? focusNode;

  /// Whether to autofocus when the widget mounts.
  final bool autofocus;

  /// Label for accessibility screen readers.
  final String? semanticLabel;

  /// Optional value formatter for the displayed value.
  final String Function(double)? formatValue;

  /// Whether to render a numeric label next to the slider.
  final bool showValue;

  /// Optional leading widget (e.g. icon).
  final Widget? leading;

  /// Optional trailing widget.
  final Widget? trailing;

  @override
  State<AppSlider> createState() => _AppSliderState();
}

class _AppSliderState extends State<AppSlider> {
  FocusNode? _internalFocusNode;
  bool _isHovered = false;
  bool _isFocused = false;
  bool _isDragging = false;

  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  bool get _enabled => widget.onChanged != null && widget.min < widget.max;

  @override
  void initState() {
    super.initState();
    _effectiveFocusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(AppSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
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

  double get _clampedValue {
    if (widget.min >= widget.max) return widget.min;
    return widget.value.clamp(widget.min, widget.max);
  }

  double get _fraction {
    if (widget.min >= widget.max) return 0.0;
    return ((_clampedValue - widget.min) / (widget.max - widget.min)).clamp(
      0.0,
      1.0,
    );
  }

  void _updateFromFraction(double fraction) {
    if (!_enabled) return;
    double newValue;
    if (widget.divisions != null && widget.divisions! > 0) {
      final int step = (fraction * widget.divisions!).round();
      final double snapped = step / widget.divisions!;
      newValue = widget.min + snapped * (widget.max - widget.min);
    } else {
      newValue = widget.min + fraction * (widget.max - widget.min);
    }
    newValue = newValue.clamp(widget.min, widget.max);
    if (newValue != widget.value) {
      widget.onChanged?.call(newValue);
    }
  }

  void _updateFromPointer(Offset localPosition, double width) {
    if (width <= 0) return;
    final double fraction = (localPosition.dx / width).clamp(0.0, 1.0);
    _updateFromFraction(fraction);
  }

  void _step(double deltaFraction) {
    if (!_enabled) return;
    final double stepSize = widget.divisions != null && widget.divisions! > 0
        ? 1.0 / widget.divisions!
        : 0.02;
    final double newFraction = (_fraction + deltaFraction * stepSize).clamp(
      0.0,
      1.0,
    );
    _updateFromFraction(newFraction);
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final String formattedValue =
        widget.formatValue?.call(_clampedValue) ??
        _clampedValue.toStringAsFixed(widget.divisions != null ? 0 : 2);

    return Semantics(
      slider: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      value: formattedValue,
      increasedValue: 'increase',
      decreasedValue: 'decrease',
      onIncrease: _enabled ? () => _step(1.0) : null,
      onDecrease: _enabled ? () => _step(-1.0) : null,
      child: FocusableActionDetector(
        enabled: _enabled,
        focusNode: _effectiveFocusNode,
        autofocus: widget.autofocus,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (bool focused) =>
            setState(() => _isFocused = focused),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.arrowLeft): _SliderStepIntent(
            -1.0,
          ),
          SingleActivator(LogicalKeyboardKey.arrowDown): _SliderStepIntent(
            -1.0,
          ),
          SingleActivator(LogicalKeyboardKey.arrowRight): _SliderStepIntent(
            1.0,
          ),
          SingleActivator(LogicalKeyboardKey.arrowUp): _SliderStepIntent(1.0),
          SingleActivator(LogicalKeyboardKey.pageDown): _SliderStepIntent(-5.0),
          SingleActivator(LogicalKeyboardKey.pageUp): _SliderStepIntent(5.0),
          SingleActivator(LogicalKeyboardKey.home): _SliderJumpIntent(0.0),
          SingleActivator(LogicalKeyboardKey.end): _SliderJumpIntent(1.0),
        },
        actions: <Type, Action<Intent>>{
          _SliderStepIntent: CallbackAction<_SliderStepIntent>(
            onInvoke: (_SliderStepIntent intent) {
              _step(intent.step);
              return null;
            },
          ),
          _SliderJumpIntent: CallbackAction<_SliderJumpIntent>(
            onInvoke: (_SliderJumpIntent intent) {
              _updateFromFraction(intent.fraction);
              return null;
            },
          ),
        },
        child: MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: Container(
            constraints: BoxConstraints(minHeight: theme.density.controlHeight),
            child: Row(
              children: <Widget>[
                if (widget.leading != null) ...<Widget>[
                  widget.leading!,
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: LayoutBuilder(
                    builder:
                        (BuildContext context, BoxConstraints constraints) {
                          final double width = constraints.maxWidth;
                          const double thumbRadius = 8.0;
                          const double thumbDiameter = thumbRadius * 2;
                          final double usableWidth = (width - thumbDiameter)
                              .clamp(0.0, double.infinity);
                          final double thumbLeft = _fraction * usableWidth;

                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragStart: (DragStartDetails details) {
                              if (!_enabled) return;
                              _effectiveFocusNode.requestFocus();
                              setState(() => _isDragging = true);
                              _updateFromPointer(
                                details.localPosition -
                                    const Offset(thumbRadius, 0),
                                usableWidth,
                              );
                            },
                            onHorizontalDragUpdate:
                                (DragUpdateDetails details) {
                                  if (!_enabled) return;
                                  _updateFromPointer(
                                    details.localPosition -
                                        const Offset(thumbRadius, 0),
                                    usableWidth,
                                  );
                                },
                            onHorizontalDragEnd: (_) {
                              if (mounted) setState(() => _isDragging = false);
                            },
                            onTapDown: (TapDownDetails details) {
                              if (!_enabled) return;
                              _effectiveFocusNode.requestFocus();
                              _updateFromPointer(
                                details.localPosition -
                                    const Offset(thumbRadius, 0),
                                usableWidth,
                              );
                            },
                            child: SizedBox(
                              height: theme.density.controlHeight,
                              child: Stack(
                                alignment: Alignment.centerLeft,
                                children: <Widget>[
                                  // Track Background
                                  Positioned(
                                    left: thumbRadius,
                                    right: thumbRadius,
                                    child: Container(
                                      height: 4.0,
                                      decoration: BoxDecoration(
                                        color: colors.surfaceSunken,
                                        borderRadius: BorderRadius.circular(
                                          2.0,
                                        ),
                                        border: Border.all(
                                          color: colors.border,
                                          width: 0.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Active Track
                                  Positioned(
                                    left: thumbRadius,
                                    width: thumbLeft.clamp(0.0, usableWidth),
                                    child: Container(
                                      height: 4.0,
                                      decoration: BoxDecoration(
                                        color: _enabled
                                            ? colors.accent
                                            : colors.textDisabled,
                                        borderRadius: BorderRadius.circular(
                                          2.0,
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Thumb
                                  Positioned(
                                    left: thumbLeft,
                                    child: AnimatedContainer(
                                      duration: AppMotion.resolve(
                                        context,
                                        AppMotion.fast,
                                      ),
                                      width: thumbDiameter,
                                      height: thumbDiameter,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _enabled
                                            ? (_isDragging
                                                  ? colors.accentPressed
                                                  : _isHovered
                                                  ? colors.accentHover
                                                  : colors.accent)
                                            : colors.textDisabled,
                                        border: Border.all(
                                          color: colors.surface,
                                          width: 2.0,
                                        ),
                                        boxShadow: <BoxShadow>[
                                          ...AppElevation.of(
                                            1,
                                            theme.brightness,
                                          ),
                                          if (_isFocused && _enabled)
                                            BoxShadow(
                                              color: colors.focusRing
                                                  .withValues(alpha: 0.45),
                                              spreadRadius: 3.0,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                  ),
                ),
                if (widget.showValue) ...<Widget>[
                  const SizedBox(width: AppSpacing.md),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 44.0),
                    child: Text(
                      formattedValue,
                      textAlign: TextAlign.end,
                      style: theme.typography.mono.copyWith(
                        color: _enabled
                            ? colors.textSecondary
                            : colors.textDisabled,
                      ),
                    ),
                  ),
                ],
                if (widget.trailing != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  widget.trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SliderStepIntent extends Intent {
  const _SliderStepIntent(this.step);
  final double step;
}

class _SliderJumpIntent extends Intent {
  const _SliderJumpIntent(this.fraction);
  final double fraction;
}
