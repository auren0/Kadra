import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../../commands/app_commands.dart';
import '../../commands/shortcut_registry.dart';
import '../models/shortcut_binding.dart';

/// Modal dialog for capturing a new keyboard shortcut combination.
class ShortcutCaptureDialog extends StatefulWidget {
  const ShortcutCaptureDialog({
    super.key,
    required this.command,
    required this.registry,
    required this.onSave,
  });

  final AppCommand command;
  final AppShortcutRegistry registry;
  final ValueChanged<ShortcutBinding> onSave;

  @override
  State<ShortcutCaptureDialog> createState() => ShortcutCaptureDialogState();
}

class ShortcutCaptureDialogState extends State<ShortcutCaptureDialog> {
  final FocusNode _focusNode = FocusNode();
  ShortcutBinding? _capturedBinding;
  ShortcutConflict? _conflict;
  String? _errorMessage;

  ShortcutBinding? get capturedBinding => _capturedBinding;

  @override
  void initState() {
    super.initState();
    // Pre-populate with current primary binding
    final List<ShortcutBinding> current = widget.registry.getBindingsFor(
      widget.command.id,
    );
    if (current.isNotEmpty) {
      _capturedBinding = current.first;
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  /// Programmatic hook for unit and widget testing.
  void simulateCapture(ShortcutBinding binding) {
    setState(() {
      _capturedBinding = binding;
      _validateBinding(binding);
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final LogicalKeyboardKey key = event.logicalKey;

    // Ignore pure modifier presses as trigger keys
    if (key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight ||
        key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight ||
        key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight ||
        key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight) {
      return KeyEventResult.handled;
    }

    // Escape cancels the dialog if no modifiers held
    final bool hasModifiers =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed;

    if (key == LogicalKeyboardKey.escape && !hasModifiers) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }

    final ShortcutBinding candidate = ShortcutBinding(
      keyId: key.keyId,
      keyLabel: key.keyLabel.isNotEmpty
          ? key.keyLabel
          : (key.debugName ?? 'Key'),
      control: HardwareKeyboard.instance.isControlPressed,
      meta: HardwareKeyboard.instance.isMetaPressed,
      shift: HardwareKeyboard.instance.isShiftPressed,
      alt: HardwareKeyboard.instance.isAltPressed,
    );

    setState(() {
      _capturedBinding = candidate;
      _validateBinding(candidate);
    });

    return KeyEventResult.handled;
  }

  void _validateBinding(ShortcutBinding candidate) {
    _conflict = widget.registry.checkConflict(
      forCommandId: widget.command.id,
      candidate: candidate,
    );

    if (candidate.isDangerousWithoutModifier) {
      _errorMessage = 'Combination must include at least one modifier (Ctrl, ⌘, Alt) or be a function key (F1-F12).';
    } else {
      _errorMessage = null;
    }
  }

  bool get _canSave =>
      _capturedBinding != null && _conflict == null && _errorMessage == null;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final TargetPlatform platform = widget.registry.platform;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: AppDialog(
        titleText: 'Change Shortcut',
        maxWidth: 480,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Press the desired key combination for "${widget.command.label}".',
              style: theme.typography.body.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Captured Combination Box
            Container(
              height: 72,
              decoration: BoxDecoration(
                color: colors.surfaceSunken,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(
                  color: _conflict != null || _errorMessage != null
                      ? colors.danger
                      : colors.accent,
                  width: 2,
                ),
              ),
              alignment: Alignment.center,
              child: _capturedBinding != null
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceRaised,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: colors.borderStrong),
                      ),
                      child: Text(
                        _capturedBinding!.format(platform),
                        style: theme.typography.heading.copyWith(
                          color: colors.textPrimary,
                          letterSpacing: 1.5,
                        ),
                      ),
                    )
                  : Text(
                      'Press keys on keyboard…',
                      style: theme.typography.body.copyWith(
                        color: colors.textSecondary,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
            ),

            if (_conflict != null) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  AppIcon(
                    AppIcons.warning,
                    size: AppIconSize.sm,
                    color: colors.danger,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      _conflict!.formatMessage(platform),
                      style: theme.typography.caption.copyWith(
                        color: colors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            if (_errorMessage != null) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  AppIcon(
                    AppIcons.error,
                    size: AppIconSize.sm,
                    color: colors.danger,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: theme.typography.caption.copyWith(
                        color: colors.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: AppSpacing.md),
            Text(
              'Press Escape to cancel without saving.',
              style: theme.typography.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.secondary,
            onPressed: () => Navigator.of(context).pop(),
          ),
          AppButton(
            label: 'Save Shortcut',
            variant: AppButtonVariant.primary,
            onPressed: _canSave
                ? () {
                    widget.onSave(_capturedBinding!);
                    Navigator.of(context).pop();
                  }
                : null,
          ),
        ],
      ),
    );
  }
}
