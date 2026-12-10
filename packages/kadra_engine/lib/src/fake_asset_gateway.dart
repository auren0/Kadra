import 'dart:async';

import 'asset_gateway.dart';
import 'asset_record.dart';

/// In-memory stand-in for [AssetGateway] used in widget and unit tests.
final class FakeAssetGateway implements AssetGateway {
  FakeAssetGateway();

  final Map<String, AssetRecord> _assets = <String, AssetRecord>{};
  int _counter = 0;
  bool _disposed = false;

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('FakeAssetGateway is disposed');
    }
  }

  @override
  Future<AssetImportResult> importAsset({
    required String filePath,
    String? preferredName,
  }) async {
    _checkNotDisposed();

    final String lowerPath = filePath.toLowerCase();

    // 1. Missing file check
    if (lowerPath.contains('missing') ||
        lowerPath.contains('not_found') ||
        lowerPath.contains('ghost')) {
      throw ArgumentError('File not found at path: $filePath');
    }

    // 2. Unsupported format check
    final String ext = lowerPath.contains('.') ? lowerPath.split('.').last : '';
    final bool isKnownExt =
        ext == 'png' ||
        ext == 'jpg' ||
        ext == 'jpeg' ||
        ext == 'gif' ||
        ext == 'webp' ||
        ext == 'mp4' ||
        ext == 'mov' ||
        ext == 'mkv' ||
        ext == 'webm' ||
        ext == 'mp3' ||
        ext == 'wav' ||
        ext == 'flac' ||
        ext == 'ogg' ||
        ext == 'svg';

    if (!isKnownExt ||
        lowerPath.contains('fake') ||
        lowerPath.contains('empty') ||
        lowerPath.contains('unsupported') ||
        lowerPath.contains('invalid') ||
        lowerPath.endsWith('.txt')) {
      throw ArgumentError(
        'Unsupported media format or invalid signature: $filePath',
      );
    }

    // 3. Classify kind
    AssetKind kind = AssetKind.other;
    if (ext == 'png' ||
        ext == 'jpg' ||
        ext == 'jpeg' ||
        ext == 'gif' ||
        ext == 'webp') {
      kind = AssetKind.image;
    } else if (ext == 'mp4' || ext == 'mov' || ext == 'mkv' || ext == 'webm') {
      kind = AssetKind.video;
    } else if (ext == 'mp3' || ext == 'wav' || ext == 'flac' || ext == 'ogg') {
      kind = AssetKind.audio;
    } else if (ext == 'svg') {
      kind = AssetKind.svg;
    }

    // 4. Derive file name
    final String fileName =
        preferredName ??
        (filePath.contains('/') ? filePath.split('/').last : filePath);

    // 5. Simulated SHA-256 hash
    final String hash = 'sha256_${fileName.replaceAll(' ', '_')}_${kind.name}';

    // 6. Deduplication check
    for (final AssetRecord existing in _assets.values) {
      if (existing.hash == hash) {
        return AssetImportResult(record: existing, isDeduplicated: true);
      }
    }

    // 7. Register new asset
    _counter++;
    final String id = 'asset-$_counter';
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int byteSize = (fileName.length * 1024) + 2048;

    final AssetRecord record = AssetRecord(
      id: id,
      hash: hash,
      name: fileName,
      kind: kind,
      fileExtension: ext,
      byteSize: byteSize,
      relativePath: '00/$hash.$ext',
      createdAtMs: now,
    );

    _assets[id] = record;
    return AssetImportResult(record: record, isDeduplicated: false);
  }

  @override
  Future<List<AssetRecord>> listAssets() async {
    _checkNotDisposed();
    final List<AssetRecord> list = _assets.values.toList();
    list.sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return list;
  }

  @override
  Future<AssetRecord?> getAsset(String assetId) async {
    _checkNotDisposed();
    return _assets[assetId];
  }

  @override
  Future<AssetIntegrityStatus> verifyAssetIntegrity(String assetId) async {
    _checkNotDisposed();
    final AssetRecord? asset = _assets[assetId];
    if (asset == null || asset.id.contains('missing')) {
      return AssetIntegrityStatus.missing;
    }
    if (asset.id.contains('corrupt') || asset.name.contains('corrupt')) {
      return AssetIntegrityStatus.corrupted;
    }
    return AssetIntegrityStatus.valid;
  }

  @override
  Future<void> removeAsset(String assetId) async {
    _checkNotDisposed();
    _assets.remove(assetId);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _assets.clear();
  }
}
