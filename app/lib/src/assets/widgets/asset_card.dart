import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

/// Card widget presenting an imported media asset in the Asset Library.
class AssetCard extends StatefulWidget {
  const AssetCard({super.key, required this.asset, this.onDelete, this.onTap});

  final AssetRecord asset;
  final VoidCallback? onDelete;
  final VoidCallback? onTap;

  @override
  State<AssetCard> createState() => _AssetCardState();
}

class _AssetCardState extends State<AssetCard> {
  bool _isHovered = false;
  bool _isFocused = false;

  AppIconGlyph get _kindIcon => switch (widget.asset.kind) {
    AssetKind.image => AppIcons.image,
    AssetKind.video => AppIcons.videoClip,
    AssetKind.audio => AppIcons.music,
    AssetKind.svg => AppIcons.shapes,
    AssetKind.font => AppIcons.text,
    AssetKind.other => AppIcons.folder,
  };

  Color _kindAccentColor(AppColors colors) => switch (widget.asset.kind) {
    AssetKind.image => const Color(0xFF3B82F6), // Blue
    AssetKind.video => const Color(0xFFEF4444), // Red
    AssetKind.audio => const Color(0xFF10B981), // Emerald
    AssetKind.svg => const Color(0xFF8B5CF6), // Purple
    AssetKind.font => const Color(0xFFF59E0B), // Amber
    AssetKind.other => colors.textSecondary,
  };

  String _formatDate(int ms) {
    if (ms <= 0) return '';
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(ms);
    final Duration diff = DateTime.now().difference(date);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final Color kindColor = _kindAccentColor(colors);
    final bool isHighlighted = _isHovered || _isFocused;

    return FocusableActionDetector(
      onShowFocusHighlight: (bool focus) => setState(() => _isFocused = focus),
      onShowHoverHighlight: (bool hover) => setState(() => _isHovered = hover),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap?.call(),
        ),
      },
      child: Semantics(
        label:
            'Asset ${widget.asset.name}, ${widget.asset.kind.name}, ${widget.asset.formattedByteSize}',
        button: true,
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 200,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(
                color: isHighlighted ? colors.accent : colors.border,
                width: isHighlighted ? 1.5 : 1,
              ),
              boxShadow: isHighlighted
                  ? <BoxShadow>[
                      BoxShadow(
                        color: colors.accent.withValues(alpha: 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // Thumbnail / placeholder area
                Container(
                  height: 110,
                  decoration: BoxDecoration(
                    color: kindColor.withValues(alpha: 0.08),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(AppRadii.md),
                      topRight: Radius.circular(AppRadii.md),
                    ),
                  ),
                  child: Stack(
                    children: <Widget>[
                      Center(
                        child: AppIcon(_kindIcon, size: 36, color: kindColor),
                      ),
                      // Kind and extension pill
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceSunken.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                          ),
                          child: Text(
                            widget.asset.kind.name.toUpperCase(),
                            style: theme.typography.caption.copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: kindColor,
                            ),
                          ),
                        ),
                      ),
                      // Delete button (on hover or focus)
                      if (widget.onDelete != null)
                        Positioned(
                          top: 4,
                          right: 4,
                          child: AppPressable(
                            onPressed: widget.onDelete,
                            semanticLabel: 'Delete ${widget.asset.name}',
                            builder:
                                (
                                  BuildContext context,
                                  Set<WidgetState> states,
                                ) {
                                  final bool isHovered = states.contains(
                                    WidgetState.hovered,
                                  );
                                  return Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: isHovered
                                          ? colors.danger.withValues(alpha: 0.9)
                                          : colors.surfaceSunken.withValues(
                                              alpha: 0.85,
                                            ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: AppIcon(
                                        AppIcons.close,
                                        size: AppIconSize.sm,
                                        color: isHovered
                                            ? colors.textOnAccent
                                            : colors.textSecondary,
                                      ),
                                    ),
                                  );
                                },
                          ),
                        ),
                    ],
                  ),
                ),

                // Details area
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        widget.asset.name,
                        style: theme.typography.bodyStrong.copyWith(
                          fontSize: 13,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Text(
                            widget.asset.formattedByteSize,
                            style: theme.typography.caption.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          Text(
                            _formatDate(widget.asset.createdAtMs),
                            style: theme.typography.caption.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
