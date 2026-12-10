import 'asset_record.dart';

/// Contract for managing Kadra media asset ingestion, storage, and integrity.
abstract interface class AssetGateway {
  /// Imports a local media file into content-addressed storage.
  ///
  /// - Inspects preliminary extension and verifies content magic bytes.
  /// - Computes SHA-256 hash.
  /// - Performs deduplication if identical content exists.
  /// - Returns [AssetImportResult] containing the registered [AssetRecord].
  Future<AssetImportResult> importAsset({
    required String filePath,
    String? preferredName,
  });

  /// Lists all imported assets ordered by creation time descending.
  Future<List<AssetRecord>> listAssets();

  /// Retrieves an asset record by its unique identifier, or null if not found.
  Future<AssetRecord?> getAsset(String assetId);

  /// Cryptographically verifies the on-disk SHA-256 hash against the database registry.
  Future<AssetIntegrityStatus> verifyAssetIntegrity(String assetId);

  /// Deletes an asset from storage and disk if it is not referenced by any project.
  Future<void> removeAsset(String assetId);

  /// Releases resources associated with this asset gateway.
  Future<void> dispose();
}

/// Exception thrown during [AssetGateway] operations.
class AssetException implements Exception {
  const AssetException(this.message);

  final String message;

  @override
  String toString() => 'AssetException: $message';
}
