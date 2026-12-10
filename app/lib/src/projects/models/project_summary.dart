import 'package:flutter/foundation.dart';

/// Lightweight summary metadata of a Kadra project for display in Project Hub.
@immutable
final class ProjectSummary {
  const ProjectSummary({
    required this.id,
    required this.title,
    required this.width,
    required this.height,
    required this.mode,
    required this.updatedAt,
    required this.createdAt,
    this.hasCrashRecovery = false,
  });

  /// Unique project identifier.
  final String id;

  /// User-defined project title.
  final String title;

  /// Canvas width in pixels.
  final int width;

  /// Canvas height in pixels.
  final int height;

  /// Project mode: 'design', 'video', or 'hybrid'.
  final String mode;

  /// Timestamp of the most recent modification.
  final DateTime updatedAt;

  /// Timestamp of project creation.
  final DateTime createdAt;

  /// Whether an uncommitted crash recovery snapshot exists for this project.
  final bool hasCrashRecovery;

  /// Aspect ratio calculation: width / height.
  double get aspectRatio => (width > 0 && height > 0) ? width / height : 1.0;

  /// Human-readable dimension string (e.g. "1080 × 1080").
  String get dimensionLabel => '$width × $height';

  /// Human-readable project type.
  String get modeLabel => switch (mode) {
    'video' => 'Video',
    'design' => 'Design',
    _ => 'Hybrid',
  };

  ProjectSummary copyWith({
    String? id,
    String? title,
    int? width,
    int? height,
    String? mode,
    DateTime? updatedAt,
    DateTime? createdAt,
    bool? hasCrashRecovery,
  }) => ProjectSummary(
    id: id ?? this.id,
    title: title ?? this.title,
    width: width ?? this.width,
    height: height ?? this.height,
    mode: mode ?? this.mode,
    updatedAt: updatedAt ?? this.updatedAt,
    createdAt: createdAt ?? this.createdAt,
    hasCrashRecovery: hasCrashRecovery ?? this.hasCrashRecovery,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectSummary &&
          other.id == id &&
          other.title == title &&
          other.width == width &&
          other.height == height &&
          other.mode == mode &&
          other.updatedAt == updatedAt &&
          other.hasCrashRecovery == hasCrashRecovery;

  @override
  int get hashCode =>
      Object.hash(id, title, width, height, mode, updatedAt, hasCrashRecovery);
}
