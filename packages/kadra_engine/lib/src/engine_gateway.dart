import 'package:meta/meta.dart';

import 'asset_gateway.dart';
import 'document_gateway.dart';
import 'project_storage_gateway.dart';
import 'render_gateway.dart';

/// Features an engine backend may provide. The UI must query capabilities
/// instead of checking the platform (see ARCHITECTURE.md §10, Web adapters).
enum EngineCapability {
  /// Rust document core is linked (native or WASM).
  documentCore,
  ffmpegMedia,
  webCodecsMedia,
  hardwareVideoDecode,
  hardwareVideoEncode,
  gpuCompositing,
  externalTextures,
  localAi,
}

@immutable
final class EngineInfo {
  const EngineInfo({
    required this.backend,
    required this.version,
    required this.capabilities,
  });

  /// e.g. `fake`, `native-frb`, `web-frb`.
  final String backend;
  final String version;
  final Set<EngineCapability> capabilities;

  bool supports(EngineCapability c) => capabilities.contains(c);
}

/// Dart-side contract of the engine. Editor state depends ONLY on this
/// interface; implementations: [FakeEngineGateway] now, an FRB-backed one
/// after ROADMAP P1 (native + Web/WASM).
abstract interface class EngineGateway {
  Future<EngineInfo> info();

  /// Releases native resources. The gateway must not be used afterwards.
  Future<void> dispose();
}

/// Convenience extension accessing document operations when an [EngineGateway]
/// implements [DocumentGateway].
extension EngineGatewayDocumentX on EngineGateway {
  /// Casts this gateway to [DocumentGateway] if supported, otherwise null.
  DocumentGateway? get documentGateway =>
      this is DocumentGateway ? this as DocumentGateway : null;
}

/// Convenience extension accessing media asset operations when an [EngineGateway]
/// implements [AssetGateway].
extension EngineGatewayAssetX on EngineGateway {
  /// Casts this gateway to [AssetGateway] if supported, otherwise null.
  AssetGateway? get assetGateway =>
      this is AssetGateway ? this as AssetGateway : null;
}

/// Convenience extension accessing 2D scene rendering operations when an [EngineGateway]
/// implements [RenderGateway].
extension EngineGatewayRenderX on EngineGateway {
  /// Casts this gateway to [RenderGateway] if supported, otherwise null.
  RenderGateway? get renderGateway =>
      this is RenderGateway ? this as RenderGateway : null;
}

/// Convenience extension accessing persistent project storage when an [EngineGateway]
/// implements [ProjectStorageGateway].
extension EngineGatewayProjectStorageX on EngineGateway {
  /// Casts this gateway to [ProjectStorageGateway] if supported, otherwise null.
  ProjectStorageGateway? get projectStorageGateway =>
      this is ProjectStorageGateway ? this as ProjectStorageGateway : null;
}
