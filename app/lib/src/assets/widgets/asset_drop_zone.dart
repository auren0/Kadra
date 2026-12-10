import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:super_drag_and_drop/super_drag_and_drop.dart';

/// Interactive drag-and-drop ingestion container for media assets.
///
/// Features:
/// - Visual highlight and border accent when files are dragged over.
/// - Multi-file extraction from platform drag session.
/// - Deduplication of simultaneous drop events.
/// - Programmatic test hooks (`simulateDrop`, `simulateHover`).
class AssetDropZone extends StatefulWidget {
  const AssetDropZone({
    super.key,
    required this.child,
    required this.onFilesDropped,
    this.enabled = true,
  });

  final Widget child;
  final ValueChanged<List<String>> onFilesDropped;
  final bool enabled;

  @override
  State<AssetDropZone> createState() => AssetDropZoneState();
}

class AssetDropZoneState extends State<AssetDropZone> {
  bool _isHovering = false;
  int _lastDropTimestamp = 0;

  bool get isHovering => _isHovering;

  /// Programmatic hook for unit and widget testing.
  void simulateHover(bool hovering) {
    if (_isHovering != hovering) {
      setState(() => _isHovering = hovering);
    }
  }

  /// Programmatic drop hook for unit and widget testing.
  void simulateDrop(List<String> filePaths) {
    if (filePaths.isNotEmpty) {
      widget.onFilesDropped(filePaths);
    }
  }

  Future<void> _handlePerformDrop(PerformDropEvent event) async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    // Suppress duplicate drop events within 200ms
    if (now - _lastDropTimestamp < 200) {
      return;
    }
    _lastDropTimestamp = now;

    setState(() => _isHovering = false);

    final List<String> paths = <String>[];
    for (final DropItem item in event.session.items) {
      final dynamic reader = item.dataReader;
      if (reader != null && item.canProvide(Formats.fileUri)) {
        final Completer<void> completer = Completer<void>();
        reader.getValue(
          Formats.fileUri,
          (Uri? uri) {
            if (uri != null) {
              final String path = uri.toFilePath();
              if (path.isNotEmpty) {
                paths.add(path);
              }
            }
            if (!completer.isCompleted) {
              completer.complete();
            }
          },
          onError: (_) {
            if (!completer.isCompleted) {
              completer.complete();
            }
          },
        );
        await completer.future;
      }
    }

    if (paths.isNotEmpty) {
      widget.onFilesDropped(paths);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    Widget content = widget.child;

    if (_isHovering) {
      content = Stack(
        children: <Widget>[
          content,
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  color: colors.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  border: Border.all(color: colors.accent, width: 2),
                ),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                      vertical: AppSpacing.md,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceRaised,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        AppIcon(
                          AppIcons.import,
                          size: AppIconSize.md,
                          color: colors.accent,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          'Drop media files to import',
                          style: theme.typography.bodyStrong.copyWith(
                            color: colors.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (!widget.enabled) {
      return content;
    }

    return DropRegion(
      formats: Formats.standardFormats,
      hitTestBehavior: HitTestBehavior.opaque,
      onDropOver: (DropOverEvent event) {
        return DropOperation.copy;
      },
      onDropEnter: (DropEvent event) {
        setState(() => _isHovering = true);
      },
      onDropLeave: (DropEvent event) {
        setState(() => _isHovering = false);
      },
      onPerformDrop: _handlePerformDrop,
      child: content,
    );
  }
}
