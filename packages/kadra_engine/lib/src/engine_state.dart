import 'package:meta/meta.dart';

import 'engine_gateway.dart';

/// Operational status of the Kadra engine.
enum EngineStatus {
  /// The engine is currently being initialized in the background.
  initializing,

  /// The engine is fully operational with its primary platform backend.
  ready,

  /// The native engine could not be loaded; operating in fallback mode.
  degraded,

  /// An unexpected error occurred during engine initialization.
  failed,
}

/// Comprehensive snapshot of the engine gateway and its health state.
@immutable
final class EngineState {
  const EngineState({
    required this.status,
    required this.gateway,
    this.info,
    this.error,
    this.degradedReason,
  });

  const EngineState.initializing(this.gateway)
    : status = EngineStatus.initializing,
      info = null,
      error = null,
      degradedReason = null;

  const EngineState.ready({required this.gateway, required this.info})
    : status = EngineStatus.ready,
      error = null,
      degradedReason = null;

  const EngineState.degraded({
    required this.gateway,
    required this.info,
    required this.degradedReason,
  }) : status = EngineStatus.degraded,
       error = null;

  const EngineState.failed({
    required this.gateway,
    this.info,
    required this.error,
  }) : status = EngineStatus.failed,
       degradedReason = null;

  final EngineStatus status;
  final EngineGateway gateway;
  final EngineInfo? info;
  final Object? error;
  final String? degradedReason;

  bool get isReady => status == EngineStatus.ready;
  bool get isDegraded => status == EngineStatus.degraded;
  bool get isInitializing => status == EngineStatus.initializing;
  bool get isFailed => status == EngineStatus.failed;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EngineState &&
          runtimeType == other.runtimeType &&
          status == other.status &&
          identical(gateway, other.gateway) &&
          info == other.info &&
          degradedReason == other.degradedReason;

  @override
  int get hashCode => Object.hash(status, gateway, info, degradedReason);
}
