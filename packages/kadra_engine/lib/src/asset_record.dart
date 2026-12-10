import 'package:meta/meta.dart';

/// Asset media kind classified by Kadra.
enum AssetKind { image, video, audio, svg, font, other }

/// Verification status of an on-disk asset.
enum AssetIntegrityStatus { valid, missing, corrupted }

/// Metadata record for an imported media asset in Kadra storage.
@immutable
final class AssetRecord {
  const AssetRecord({
    required this.id,
    required this.hash,
    required this.name,
    required this.kind,
    required this.fileExtension,
    required this.byteSize,
    required this.relativePath,
    required this.createdAtMs,
  });

  /// Unique stable identifier (e.g. `asset-a1b2c3d4e5f6...`).
  final String id;

  /// Cryptographic SHA-256 hash.
  final String hash;

  /// Display or original file name.
  final String name;

  /// Verified media kind.
  final AssetKind kind;

  /// File extension (e.g. `png`, `mp4`, `mp3`).
  final String fileExtension;

  /// Size in bytes.
  final int byteSize;

  /// Relative path within asset storage (e.g. `a1/a1b2...png`).
  final String relativePath;

  /// Timestamp in milliseconds since Unix epoch.
  final int createdAtMs;

  /// Human-readable formatted file size (e.g. `1.2 MB`, `450 KB`).
  String get formattedByteSize {
    if (byteSize < 1024) {
      return '$byteSize B';
    } else if (byteSize < 1024 * 1024) {
      final double kb = byteSize / 1024;
      return '${kb.toStringAsFixed(1)} KB';
    } else if (byteSize < 1024 * 1024 * 1024) {
      final double mb = byteSize / (1024 * 1024);
      return '${mb.toStringAsFixed(1)} MB';
    } else {
      final double gb = byteSize / (1024 * 1024 * 1024);
      return '${gb.toStringAsFixed(2)} GB';
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AssetRecord &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          hash == other.hash &&
          name == other.name &&
          kind == other.kind &&
          fileExtension == other.fileExtension &&
          byteSize == other.byteSize &&
          relativePath == other.relativePath &&
          createdAtMs == other.createdAtMs;

  @override
  int get hashCode => Object.hash(
    id,
    hash,
    name,
    kind,
    fileExtension,
    byteSize,
    relativePath,
    createdAtMs,
  );

  @override
  String toString() =>
      'AssetRecord(id: $id, name: $name, kind: $kind, size: $formattedByteSize)';
}

/// Result returned after importing an asset into the store.
@immutable
final class AssetImportResult {
  const AssetImportResult({required this.record, required this.isDeduplicated});

  /// The registered asset record.
  final AssetRecord record;

  /// True if an identical file already existed and was deduplicated without copying.
  final bool isDeduplicated;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AssetImportResult &&
          runtimeType == other.runtimeType &&
          record == other.record &&
          isDeduplicated == other.isDeduplicated;

  @override
  int get hashCode => Object.hash(record, isDeduplicated);

  @override
  String toString() =>
      'AssetImportResult(record: $record, deduplicated: $isDeduplicated)';
}
