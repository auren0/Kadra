import 'package:meta/meta.dart';

/// Metadata for a font face loaded in the rendering session.
@immutable
final class EngineLoadedFont {
  const EngineLoadedFont({
    required this.id,
    required this.family,
    required this.weight,
    required this.style,
    required this.sha256Hash,
    required this.byteSize,
    required this.isFallback,
  });

  /// Unique font identifier (asset ID, SHA-256 hash, or builtin name).
  final String id;

  /// Primary font family name (e.g. "Noto Sans", "Roboto", "Inter").
  final String family;

  /// Numeric font weight (400 = regular, 700 = bold).
  final int weight;

  /// Font style description ("normal", "italic", "oblique").
  final String style;

  /// Cryptographic SHA-256 hash of the raw font file.
  final String sha256Hash;

  /// Byte size of the font file.
  final int byteSize;

  /// True if this font was loaded as a default fallback.
  final bool isFallback;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EngineLoadedFont &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          family == other.family &&
          weight == other.weight &&
          style == other.style &&
          sha256Hash == other.sha256Hash &&
          byteSize == other.byteSize &&
          isFallback == other.isFallback;

  @override
  int get hashCode =>
      Object.hash(id, family, weight, style, sha256Hash, byteSize, isFallback);

  @override
  String toString() =>
      'EngineLoadedFont(id: $id, family: $family, weight: $weight, style: $style, isFallback: $isFallback)';
}
