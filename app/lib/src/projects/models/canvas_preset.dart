import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

/// Predefined standard canvas aspect ratios and dimensions.
enum CanvasPresetId { instagramPost, storyReel, youtube, presentation, custom }

/// Description of a canvas dimension preset.
@immutable
final class CanvasPreset {
  const CanvasPreset({
    required this.id,
    required this.name,
    required this.description,
    required this.width,
    required this.height,
    required this.icon,
    this.isCustom = false,
  });

  final CanvasPresetId id;
  final String name;
  final String description;
  final int width;
  final int height;
  final AppIconGlyph icon;
  final bool isCustom;

  /// Aspect ratio string (e.g. "1:1", "9:16", "16:9").
  String get aspectRatioLabel {
    if (isCustom) return 'Custom';
    if (width == height) return '1:1';
    if (width == 1080 && height == 1920) return '9:16';
    if (width == 1920 && height == 1080) return '16:9';
    return '$width × $height';
  }

  /// Formatted dimension string (e.g. "1080 × 1080 px").
  String get dimensionLabel => '$width × $height px';

  /// Standard presets available in Kadra.
  static const List<CanvasPreset> all = <CanvasPreset>[
    CanvasPreset(
      id: CanvasPresetId.instagramPost,
      name: 'Instagram Post',
      description: 'Square design or video post (1080 × 1080)',
      width: 1080,
      height: 1080,
      icon: AppIcons.design,
    ),
    CanvasPreset(
      id: CanvasPresetId.storyReel,
      name: 'Story / Reel',
      description: 'Vertical short video or story (1080 × 1920)',
      width: 1080,
      height: 1920,
      icon: AppIcons.videoClip,
    ),
    CanvasPreset(
      id: CanvasPresetId.youtube,
      name: 'YouTube',
      description: 'Full HD widescreen video (1920 × 1080)',
      width: 1920,
      height: 1080,
      icon: AppIcons.videoClip,
    ),
    CanvasPreset(
      id: CanvasPresetId.presentation,
      name: 'Presentation 16:9',
      description: 'Slide deck or horizontal artboard (1920 × 1080)',
      width: 1920,
      height: 1080,
      icon: AppIcons.design,
    ),
    CanvasPreset(
      id: CanvasPresetId.custom,
      name: 'Custom',
      description: 'User-specified width and height',
      width: 1200,
      height: 800,
      icon: AppIcons.settings,
      isCustom: true,
    ),
  ];
}
