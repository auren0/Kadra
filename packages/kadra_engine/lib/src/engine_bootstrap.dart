import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import 'degraded_engine_gateway.dart';
import 'engine_gateway.dart';
import 'engine_state.dart';
import 'native_engine_gateway.dart';
import 'web_engine_gateway.dart';

/// True if running in a browser / Web environment.
const bool kIsWeb = bool.fromEnvironment('dart.library.js_interop');

/// Factory method for creating [NativeEngineGateway]. Overridable in tests.
typedef NativeGatewayFactory = Future<NativeEngineGateway> Function({
  ExternalLibrary? externalLibrary,
});

/// Logging callback for engine bootstrap events and diagnostic warnings.
typedef EngineLogger = void Function(
  String message, [
  Object? error,
  StackTrace? stackTrace,
]);

/// Bootstraps the platform-appropriate [EngineGateway] and produces an [EngineState].
///
/// 1. In Web environments, instantiates [WebEngineGateway] without invoking native FFI.
/// 2. On native platforms, attempts to initialize [NativeEngineGateway].
/// 3. If dynamic library loading fails, logs a warning and falls back to [DegradedEngineGateway].
/// 4. If an unexpected error occurs, logs with stack trace and returns [EngineState.failed].
Future<EngineState> bootstrapEngineGateway({
  bool isWeb = kIsWeb,
  ExternalLibrary? externalLibrary,
  String storageDir = '',
  NativeGatewayFactory? nativeGatewayFactory,
  EngineLogger? logger,
}) async {
  final EngineLogger log = logger ?? _defaultLogger;

  if (isWeb) {
    try {
      final WebEngineGateway gateway = WebEngineGateway();
      final EngineInfo info = await gateway.info();
      return EngineState.ready(gateway: gateway, info: info);
    } catch (e, st) {
      log('Failed to initialize WebEngineGateway: $e', e, st);
      final DegradedEngineGateway fallback = DegradedEngineGateway(
        reason: 'Web engine initialization failed: $e',
      );
      final EngineInfo info = await fallback.info();
      return EngineState.failed(gateway: fallback, info: info, error: e);
    }
  }

  // Native platform bootstrap
  try {
    final NativeEngineGateway gateway = nativeGatewayFactory != null
        ? await nativeGatewayFactory(externalLibrary: externalLibrary)
        : await NativeEngineGateway.create(
            externalLibrary: externalLibrary,
            storageDir: storageDir,
          );
    final String pong = await gateway.ping();
    if (pong != 'pong') {
      throw StateError('Unexpected ping response from native Rust core: $pong');
    }
    final EngineInfo info = await gateway.info();
    return EngineState.ready(gateway: gateway, info: info);
  } on Object catch (error, stackTrace) {
    final String errStr = error.toString();
    final bool isLibraryNotFound =
        error is ArgumentError ||
        errStr.contains('Failed to load dynamic library') ||
        errStr.contains('cannot open shared object file') ||
        errStr.contains('not found');

    if (isLibraryNotFound) {
      log(
        '[EngineBootstrap] Native engine library unavailable ($error). Falling back to degraded mode.',
      );
      final DegradedEngineGateway fallback = DegradedEngineGateway(
        reason: 'Native engine library unavailable',
      );
      final EngineInfo info = await fallback.info();
      return EngineState.degraded(
        gateway: fallback,
        info: info,
        degradedReason: 'Native engine library unavailable',
      );
    }

    log(
      '[EngineBootstrap] Unexpected error initializing NativeEngineGateway: $error',
      error,
      stackTrace,
    );
    final DegradedEngineGateway fallback = DegradedEngineGateway(
      reason: 'Engine initialization failed: $error',
    );
    final EngineInfo info = await fallback.info();
    return EngineState.failed(gateway: fallback, info: info, error: error);
  }
}

void _defaultLogger(String message, [Object? error, StackTrace? stackTrace]) {
  // ignore: avoid_print
  print(message);
  if (stackTrace != null) {
    // ignore: avoid_print
    print(stackTrace);
  }
}
