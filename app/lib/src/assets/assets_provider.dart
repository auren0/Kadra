import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_engine/kadra_engine.dart';

import '../providers.dart';
import 'models/asset_filter.dart';

/// Function signature for opening a system file picker.
typedef FilePickerCallback = Future<List<String>> Function();

/// Default file picker implementation using `file_selector`.
Future<List<String>> defaultFilePicker() async {
  const XTypeGroup typeGroup = XTypeGroup(
    label: 'Media files',
    extensions: <String>[
      'png',
      'jpg',
      'jpeg',
      'webp',
      'gif',
      'bmp',
      'mp4',
      'mov',
      'mkv',
      'webm',
      'avi',
      'mp3',
      'wav',
      'ogg',
      'flac',
      'aac',
      'm4a',
      'svg',
    ],
  );

  final List<XFile> files = await openFiles(
    acceptedTypeGroups: const <XTypeGroup>[typeGroup],
  );
  return files.map((XFile f) => f.path).toList();
}

/// Provider for the system file picker callback.
/// Overridable in widget tests with custom mock file picker.
final Provider<FilePickerCallback> filePickerCallbackProvider =
    Provider<FilePickerCallback>((Ref ref) => defaultFilePicker);

/// Provider for the active [AssetGateway].
final Provider<AssetGateway> assetGatewayProvider = Provider<AssetGateway>((
  Ref ref,
) {
  final EngineGateway engine = ref.watch(engineGatewayProvider);
  final AssetGateway? gateway = engine.assetGateway;
  if (gateway != null) {
    return gateway;
  }
  throw StateError(
    'EngineGateway (${engine.runtimeType}) does not implement AssetGateway',
  );
});

/// Batch import summary reported to the UI.
class AssetBatchReport {
  const AssetBatchReport({
    required this.importedCount,
    required this.deduplicatedCount,
    required this.failures,
  });

  final int importedCount;
  final int deduplicatedCount;
  final List<String> failures;

  bool get hasFailures => failures.isNotEmpty;
  bool get isEmpty =>
      importedCount == 0 && deduplicatedCount == 0 && failures.isEmpty;
}

/// Search filter query in the Asset Library.
class AssetSearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) => state = query;
  void clear() => state = '';
}

final NotifierProvider<AssetSearchQueryNotifier, String>
assetSearchQueryProvider = NotifierProvider<AssetSearchQueryNotifier, String>(
  AssetSearchQueryNotifier.new,
);

/// Kind filter (All, Images, Videos, Audio) in the Asset Library.
class AssetKindFilterNotifier extends Notifier<AssetKindFilter> {
  @override
  AssetKindFilter build() => AssetKindFilter.all;

  void setFilter(AssetKindFilter filter) => state = filter;
}

final NotifierProvider<AssetKindFilterNotifier, AssetKindFilter>
assetKindFilterProvider =
    NotifierProvider<AssetKindFilterNotifier, AssetKindFilter>(
      AssetKindFilterNotifier.new,
    );

/// Active batch report banner notifier.
class AssetBatchReportNotifier extends Notifier<AssetBatchReport?> {
  @override
  AssetBatchReport? build() => null;

  void show(AssetBatchReport report) => state = report;
  void dismiss() => state = null;
}

final NotifierProvider<AssetBatchReportNotifier, AssetBatchReport?>
assetBatchReportProvider =
    NotifierProvider<AssetBatchReportNotifier, AssetBatchReport?>(
      AssetBatchReportNotifier.new,
    );

/// Importing state notifier (true while import operations are running).
class IsImportingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setImporting(bool value) => state = value;
}

final NotifierProvider<IsImportingNotifier, bool> isImportingProvider =
    NotifierProvider<IsImportingNotifier, bool>(IsImportingNotifier.new);

/// Notifier managing the list of media assets in the library.
class AssetListNotifier extends AsyncNotifier<List<AssetRecord>> {
  @override
  Future<List<AssetRecord>> build() async {
    final AssetGateway gateway = ref.watch(assetGatewayProvider);
    return gateway.listAssets();
  }

  /// Imports multiple local files into the asset store.
  ///
  /// - Deduplicates input paths before processing.
  /// - Isolates errors per file: failure of one file does NOT stop the remaining batch.
  /// - Updates library state and reports batch summary via [assetBatchReportProvider].
  Future<AssetBatchReport> importFiles(List<String> paths) async {
    if (paths.isEmpty) {
      return const AssetBatchReport(
        importedCount: 0,
        deduplicatedCount: 0,
        failures: <String>[],
      );
    }

    final AssetGateway gateway = ref.read(assetGatewayProvider);
    final IsImportingNotifier importing = ref.read(
      isImportingProvider.notifier,
    );
    importing.setImporting(true);

    final List<String> uniquePaths = paths.toSet().toList();
    int importedCount = 0;
    int deduplicatedCount = 0;
    final List<String> failures = <String>[];

    try {
      for (final String path in uniquePaths) {
        try {
          final AssetImportResult result = await gateway.importAsset(
            filePath: path,
          );
          if (result.isDeduplicated) {
            deduplicatedCount++;
          } else {
            importedCount++;
          }
        } on Object catch (error) {
          final String name = path.contains('/') ? path.split('/').last : path;
          final String msg = error.toString().replaceFirst(
            'AssetException: ',
            '',
          );
          failures.add('$name: $msg');
        }
      }

      // Refresh list
      final List<AssetRecord> updated = await gateway.listAssets();
      state = AsyncData<List<AssetRecord>>(updated);

      final AssetBatchReport report = AssetBatchReport(
        importedCount: importedCount,
        deduplicatedCount: deduplicatedCount,
        failures: failures,
      );

      ref.read(assetBatchReportProvider.notifier).show(report);
      return report;
    } finally {
      importing.setImporting(false);
    }
  }

  /// Removes an asset from the store.
  Future<void> removeAsset(String assetId) async {
    final AssetGateway gateway = ref.read(assetGatewayProvider);
    await gateway.removeAsset(assetId);
    final List<AssetRecord> updated = await gateway.listAssets();
    state = AsyncData<List<AssetRecord>>(updated);
  }

  /// Verifies the cryptographic integrity of an asset.
  Future<AssetIntegrityStatus> verifyAssetIntegrity(String assetId) async {
    final AssetGateway gateway = ref.read(assetGatewayProvider);
    return gateway.verifyAssetIntegrity(assetId);
  }
}

final AsyncNotifierProvider<AssetListNotifier, List<AssetRecord>>
assetListProvider = AsyncNotifierProvider<AssetListNotifier, List<AssetRecord>>(
  AssetListNotifier.new,
);

/// Provides the filtered list of assets matching the current search query and kind filter.
final Provider<AsyncValue<List<AssetRecord>>> filteredAssetsProvider =
    Provider<AsyncValue<List<AssetRecord>>>((Ref ref) {
      final AsyncValue<List<AssetRecord>> asyncAssets = ref.watch(
        assetListProvider,
      );
      if (asyncAssets.hasError) {
        return AsyncError<List<AssetRecord>>(
          asyncAssets.error!,
          asyncAssets.stackTrace ?? StackTrace.current,
        );
      }
      if (asyncAssets.isLoading) {
        return const AsyncLoading<List<AssetRecord>>();
      }
      final List<AssetRecord> assets = asyncAssets.requireValue;
      final String query = ref
          .watch(assetSearchQueryProvider)
          .trim()
          .toLowerCase();
      final AssetKindFilter kindFilter = ref.watch(assetKindFilterProvider);

      final List<AssetRecord> filtered = assets.where((AssetRecord asset) {
        final bool matchesKind = switch (kindFilter) {
          AssetKindFilter.all => true,
          AssetKindFilter.images =>
            asset.kind == AssetKind.image || asset.kind == AssetKind.svg,
          AssetKindFilter.videos => asset.kind == AssetKind.video,
          AssetKindFilter.audio => asset.kind == AssetKind.audio,
        };
        if (!matchesKind) return false;
        if (query.isEmpty) return true;
        return asset.name.toLowerCase().contains(query) ||
            asset.fileExtension.toLowerCase().contains(query);
      }).toList();

      return AsyncData<List<AssetRecord>>(filtered);
    });
