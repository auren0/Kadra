import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../controller/canvas_editor_controller.dart';
import '../models/canvas_document_models.dart';

/// Transform properties inspector: Position (X, Y), Dimensions (W, H), Rotation, Opacity & Blend Mode.
class TransformSection extends StatefulWidget {
  const TransformSection({
    super.key,
    required this.controller,
    required this.node,
  });

  final CanvasEditorController controller;
  final NodeSnapshot node;

  @override
  State<TransformSection> createState() => _TransformSectionState();
}

class _TransformSectionState extends State<TransformSection> {
  late TextEditingController _xCtrl;
  late TextEditingController _yCtrl;
  late TextEditingController _wCtrl;
  late TextEditingController _hCtrl;
  late TextEditingController _rotCtrl;
  final AppPopoverController _blendModePopoverController =
      AppPopoverController();

  CanvasEditorController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  @override
  void didUpdateWidget(TransformSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.node.id != widget.node.id ||
        oldWidget.node.transform != widget.node.transform) {
      _syncControllers();
    }
  }

  void _initControllers() {
    final TransformSnapshot t = widget.node.transform;
    _xCtrl = TextEditingController(text: t.posX.toStringAsFixed(1));
    _yCtrl = TextEditingController(text: t.posY.toStringAsFixed(1));
    _wCtrl = TextEditingController(text: t.width.toStringAsFixed(1));
    _hCtrl = TextEditingController(text: t.height.toStringAsFixed(1));
    _rotCtrl = TextEditingController(text: t.rotationDeg.toStringAsFixed(1));
  }

  void _syncControllers() {
    final TransformSnapshot t = widget.node.transform;
    _xCtrl.text = t.posX.toStringAsFixed(1);
    _yCtrl.text = t.posY.toStringAsFixed(1);
    _wCtrl.text = t.width.toStringAsFixed(1);
    _hCtrl.text = t.height.toStringAsFixed(1);
    _rotCtrl.text = t.rotationDeg.toStringAsFixed(1);
  }

  @override
  void dispose() {
    _blendModePopoverController.dispose();
    _xCtrl.dispose();
    _yCtrl.dispose();
    _wCtrl.dispose();
    _hCtrl.dispose();
    _rotCtrl.dispose();
    super.dispose();
  }

  void _applyTransform() {
    if (_controller.isNodeEffectivelyLocked(widget.node.id)) {
      _syncControllers();
      return;
    }
    final double? x = double.tryParse(_xCtrl.text);
    final double? y = double.tryParse(_yCtrl.text);
    final double? w = double.tryParse(_wCtrl.text);
    final double? h = double.tryParse(_hCtrl.text);
    final double? rot = double.tryParse(_rotCtrl.text);

    if (x == null ||
        !x.isFinite ||
        y == null ||
        !y.isFinite ||
        w == null ||
        !w.isFinite ||
        w <= 0 ||
        h == null ||
        !h.isFinite ||
        h <= 0 ||
        rot == null ||
        !rot.isFinite) {
      _syncControllers();
      return;
    }

    _controller.updateTransform(
      widget.node.id,
      posX: x,
      posY: y,
      width: w,
      height: h,
      rotationDeg: rot,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final NodeSnapshot node = widget.node;
    final bool isLocked = _controller.isNodeEffectivelyLocked(node.id);
    final bool isInheritedLock = _controller.isNodeLockedByAncestor(node.id);
    final int opacityPercent = (node.opacity * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Title
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Transform',
                style: theme.typography.bodyStrong,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            if (isLocked)
              Flexible(
                child: Container(
                  key: const ValueKey<String>('transform-locked-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceHover,
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    border: Border.all(color: colors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      AppIcon(
                        AppIcons.locked,
                        size: AppIconSize.sm,
                        color: colors.warning,
                      ),
                      const SizedBox(width: AppSpacing.xxs),
                      Flexible(
                        child: Text(
                          isInheritedLock ? 'Locked by Group' : 'Locked',
                          style: theme.typography.caption.copyWith(
                            color: colors.warning,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        // Position: X & Y
        Row(
          children: <Widget>[
            Expanded(
              child: _buildNumberField(
                theme: theme,
                label: 'X',
                controller: _xCtrl,
                enabled: !isLocked,
                onSubmitted: (_) => _applyTransform(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _buildNumberField(
                theme: theme,
                label: 'Y',
                controller: _yCtrl,
                enabled: !isLocked,
                onSubmitted: (_) => _applyTransform(),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),

        // Dimensions: W & H
        Row(
          children: <Widget>[
            Expanded(
              child: _buildNumberField(
                theme: theme,
                label: 'W',
                controller: _wCtrl,
                enabled: !isLocked,
                onSubmitted: (_) => _applyTransform(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _buildNumberField(
                theme: theme,
                label: 'H',
                controller: _hCtrl,
                enabled: !isLocked,
                onSubmitted: (_) => _applyTransform(),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),

        // Rotation
        Row(
          children: <Widget>[
            Expanded(
              child: _buildNumberField(
                theme: theme,
                label: 'Rotate °',
                controller: _rotCtrl,
                enabled: !isLocked,
                onSubmitted: (_) => _applyTransform(),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),

        // Opacity Slider
        Row(
          children: <Widget>[
            Text('Opacity', style: theme.typography.body),
            const Spacer(),
            Text(
              '$opacityPercent%',
              style: theme.typography.mono.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        AppSlider(
          key: const ValueKey<String>('transform-opacity-slider'),
          value: node.opacity,
          min: 0.0,
          max: 1.0,
          semanticLabel: 'Transform opacity',
          onChangeStart: (_) {
            _controller.beginOpacityGesture(
              'Adjust Opacity',
              owner: 'inspector:opacity',
            );
          },
          onChanged: (double val) {
            _controller.updateOpacityGesture(
              node.id,
              val,
              owner: 'inspector:opacity',
            );
          },
          onChangeEnd: (_) {
            _controller.commitGesture(owner: 'inspector:opacity');
          },
          onChangeCancel: () {
            _controller.cancelGesture(owner: 'inspector:opacity');
          },
        ),
        const SizedBox(height: AppSpacing.xs),

        // Blend Mode
        Row(
          children: <Widget>[
            Text('Blend Mode', style: theme.typography.body),
            const Spacer(),
            AppPopover(
              controller: _blendModePopoverController,
              child: AppPressable(
                onPressed: _blendModePopoverController.toggle,
                builder: (BuildContext context, Set<WidgetState> states) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceHover,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          node.blendMode.displayName,
                          style: theme.typography.caption.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        AppIcon(
                          AppIcons.chevronDown,
                          size: AppIconSize.sm,
                          color: colors.textSecondary,
                        ),
                      ],
                    ),
                  );
                },
              ),
              contentBuilder: (BuildContext context) => Container(
                width: 160,
                constraints: const BoxConstraints(maxHeight: 240),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: colors.border),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: colors.scrim.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
                  children: BlendModeEnum.values.map((BlendModeEnum m) {
                    final bool isCur = m == node.blendMode;
                    return AppPressable(
                      onPressed: () {
                        _controller.updateBlendMode(node.id, m);
                        _blendModePopoverController.close();
                      },
                      builder: (BuildContext context, Set<WidgetState> states) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.xs,
                          ),
                          color: isCur ? colors.surfaceHover : colors.surface,
                          child: Row(
                            children: <Widget>[
                              Text(
                                m.displayName,
                                style: theme.typography.body.copyWith(
                                  color: isCur
                                      ? colors.accent
                                      : colors.textPrimary,
                                ),
                              ),
                              const Spacer(),
                              if (isCur)
                                AppIcon(
                                  AppIcons.checkmark,
                                  size: AppIconSize.sm,
                                  color: colors.accent,
                                ),
                            ],
                          ),
                        );
                      },
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNumberField({
    required AppThemeData theme,
    required String label,
    required TextEditingController controller,
    required ValueChanged<String> onSubmitted,
    bool enabled = true,
  }) {
    final AppColors colors = theme.colors;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceHover,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: colors.border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: theme.typography.caption.copyWith(
              color: enabled ? colors.textSecondary : colors.textDisabled,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: AppTextField(
              controller: controller,
              enabled: enabled,
              readOnly: !enabled,
              onSubmitted: onSubmitted,
            ),
          ),
        ],
      ),
    );
  }
}
