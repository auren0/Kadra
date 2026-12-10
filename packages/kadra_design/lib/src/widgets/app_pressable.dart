import 'package:flutter/widgets.dart';

/// Builds a control from its current interaction states.
typedef AppPressableBuilder = Widget Function(
  BuildContext context,
  Set<WidgetState> states,
);

/// Base primitive for every clickable control of the design system.
///
/// Handles mouse hover + cursor, keyboard focus, Enter/Space activation
/// (via [ActivateIntent] from the app-level shortcuts), touch press state
/// and semantics — so concrete widgets only decide how states look.
class AppPressable extends StatefulWidget {
  const AppPressable({
    super.key,
    required this.onPressed,
    required this.builder,
    this.selected = false,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.tooltip,
  });

  /// `null` disables the control.
  final VoidCallback? onPressed;
  final AppPressableBuilder builder;
  final bool selected;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;

  /// Exposed to assistive technologies; visual tooltips come later (ROADMAP).
  final String? tooltip;

  @override
  State<AppPressable> createState() => _AppPressableState();
}

class _AppPressableState extends State<AppPressable> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null;

  Set<WidgetState> get _states => <WidgetState>{
    if (!_enabled) WidgetState.disabled,
    if (_hovered && _enabled) WidgetState.hovered,
    if (_focused && _enabled) WidgetState.focused,
    if (_pressed && _enabled) WidgetState.pressed,
    if (widget.selected) WidgetState.selected,
  };

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  void _activate() => widget.onPressed?.call();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: _enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      tooltip: widget.tooltip,
      child: FocusableActionDetector(
        enabled: _enabled,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: (bool v) => setState(() => _hovered = v),
        onShowFocusHighlight: (bool v) => setState(() => _focused = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (ActivateIntent _) {
              _activate();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _enabled ? (_) => _setPressed(true) : null,
          onTapUp: _enabled ? (_) => _setPressed(false) : null,
          onTapCancel: _enabled ? () => _setPressed(false) : null,
          onTap: _enabled ? _activate : null,
          child: widget.builder(context, _states),
        ),
      ),
    );
  }
}
