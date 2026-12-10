import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../icons/app_icon.dart';
import '../icons/app_icons.dart';
import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import '../tokens/design_tokens.dart';

/// Text input field of the Kadra design system.
///
/// Built exclusively on [EditableText] and core Flutter primitives (no Material).
/// Supports controlled and uncontrolled modes, placeholder, validation errors,
/// prefix/suffix slots, keyboard navigation, and accessibility semantics.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.placeholder,
    this.label,
    this.errorText,
    this.enabled = true,
    this.autofocus = false,
    this.readOnly = false,
    this.obscureText = false,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.prefix,
    this.suffix,
    this.padding,
  }) : assert(
         controller == null || initialValue == null,
         'Cannot provide both a controller and an initialValue',
       );

  /// Controlled text editing controller. If null, an internal controller is managed.
  final TextEditingController? controller;

  /// Initial text value for uncontrolled usage.
  final String? initialValue;

  /// Focus node for keyboard interactions.
  final FocusNode? focusNode;

  /// Placeholder text shown when the input is empty.
  final String? placeholder;

  /// Optional label rendered above the input field.
  final String? label;

  /// Validation error message rendered below the input field in danger color.
  final String? errorText;

  /// Whether the input is interactive.
  final bool enabled;

  /// Whether the input should auto-focus on appearance.
  final bool autofocus;

  /// Whether the text is read-only.
  final bool readOnly;

  /// Whether the input obscures text (e.g. for passwords/keys).
  final bool obscureText;

  /// Maximum line count (defaults to 1 for single-line inputs).
  final int? maxLines;

  /// Minimum line count.
  final int? minLines;

  /// Input keyboard type.
  final TextInputType? keyboardType;

  /// Action key on virtual keyboard.
  final TextInputAction? textInputAction;

  /// Callback when text changes.
  final ValueChanged<String>? onChanged;

  /// Callback when text is submitted (e.g. Enter on single line).
  final ValueChanged<String>? onSubmitted;

  /// Callback when editing is complete.
  final VoidCallback? onEditingComplete;

  /// Optional widget displayed before the text (e.g. an icon).
  final Widget? prefix;

  /// Optional widget displayed after the text (e.g. a clear button).
  final Widget? suffix;

  /// Custom inner padding.
  final EdgeInsetsGeometry? padding;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  TextEditingController? _internalController;
  FocusNode? _internalFocusNode;
  bool _isHovered = false;
  bool _isFocused = false;

  TextEditingController get _effectiveController =>
      widget.controller ??
      (_internalController ??= TextEditingController(
        text: widget.initialValue ?? '',
      ));

  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = TextEditingController(
        text: widget.initialValue ?? '',
      );
    }
    _effectiveFocusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(AppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      if (oldWidget.controller == null) {
        _internalController?.dispose();
        _internalController = null;
      }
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
    _internalController?.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (_isFocused != _effectiveFocusNode.hasFocus) {
      setState(() {
        _isFocused = _effectiveFocusNode.hasFocus;
      });
    }
  }

  void _requestFieldFocus() {
    if (widget.enabled && !_effectiveFocusNode.hasFocus) {
      _effectiveFocusNode.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final bool hasError = widget.errorText != null;

    final Color borderColor;
    if (hasError) {
      borderColor = colors.danger;
    } else if (_isFocused) {
      borderColor = colors.accent;
    } else if (_isHovered && widget.enabled) {
      borderColor = colors.borderStrong;
    } else {
      borderColor = colors.border;
    }

    final Color backgroundColor = widget.enabled
        ? colors.surfaceSunken
        : colors.surfaceSunken;

    final List<BoxShadow>? shadows;
    if (_isFocused && widget.enabled) {
      shadows = <BoxShadow>[
        BoxShadow(
          color: (hasError ? colors.danger : colors.focusRing).withValues(
            alpha: 0.35,
          ),
          spreadRadius: 2,
        ),
      ];
    } else {
      shadows = null;
    }

    final TextStyle textStyle = theme.typography.body.copyWith(
      color: widget.enabled ? colors.textPrimary : colors.textDisabled,
    );

    final TextStyle placeholderStyle = theme.typography.body.copyWith(
      color: colors.textSecondary,
    );

    final double minHeight = widget.maxLines == 1
        ? theme.density.controlHeight
        : theme.density.controlHeight * 1.5;

    final EdgeInsetsGeometry effectivePadding =
        widget.padding ??
        EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: widget.maxLines == 1 ? AppSpacing.xs : AppSpacing.sm,
        );

    return Semantics(
      textField: true,
      enabled: widget.enabled,
      label: widget.label,
      hint: widget.placeholder,
      value: _effectiveController.text,
      readOnly: widget.readOnly,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (widget.label != null) ...<Widget>[
            Text(
              widget.label!,
              style: theme.typography.label.copyWith(
                color: widget.enabled
                    ? colors.textPrimary
                    : colors.textDisabled,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          MouseRegion(
            onEnter: (_) => setState(() => _isHovered = true),
            onExit: (_) => setState(() => _isHovered = false),
            cursor: widget.enabled
                ? SystemMouseCursors.text
                : SystemMouseCursors.basic,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _requestFieldFocus,
              child: AnimatedContainer(
                duration: AppMotion.resolve(context, AppMotion.fast),
                curve: AppMotion.standard,
                constraints: BoxConstraints(minHeight: minHeight),
                padding: effectivePadding,
                decoration: BoxDecoration(
                  color: backgroundColor,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: borderColor),
                  boxShadow: shadows,
                ),
                child: Row(
                  crossAxisAlignment: widget.maxLines == 1
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: <Widget>[
                    if (widget.prefix != null) ...<Widget>[
                      widget.prefix!,
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: <Widget>[
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _effectiveController,
                            builder:
                                (
                                  BuildContext context,
                                  TextEditingValue value,
                                  _,
                                ) {
                                  if (value.text.isEmpty &&
                                      widget.placeholder != null) {
                                    return Text(
                                      widget.placeholder!,
                                      style: placeholderStyle,
                                      maxLines: widget.maxLines,
                                      overflow: TextOverflow.ellipsis,
                                    );
                                  }
                                  return const SizedBox.shrink();
                                },
                          ),
                          EditableText(
                            controller: _effectiveController,
                            focusNode: _effectiveFocusNode,
                            autofocus: widget.autofocus,
                            readOnly: widget.readOnly || !widget.enabled,
                            obscureText: widget.obscureText,
                            maxLines: widget.maxLines,
                            minLines: widget.minLines,
                            keyboardType: widget.keyboardType,
                            textInputAction: widget.textInputAction,
                            onChanged: widget.onChanged,
                            onSubmitted: widget.onSubmitted,
                            onEditingComplete: widget.onEditingComplete,
                            style: textStyle,
                            cursorColor: colors.accent,
                            backgroundCursorColor: colors.surfaceSunken,
                            selectionColor: colors.selection.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.suffix != null) ...<Widget>[
                      const SizedBox(width: AppSpacing.sm),
                      widget.suffix!,
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (hasError) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AppIcon(
                  AppIcons.error,
                  size: AppIconSize.sm,
                  color: colors.danger,
                ),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    widget.errorText!,
                    style: theme.typography.caption.copyWith(
                      color: colors.danger,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
