import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:kadra_engine/kadra_engine.dart';
import 'package:test/test.dart';

void main() {
  group('EngineBootstrap & Fallback', () {
    test('bootstrap with isWeb: true initializes WebEngineGateway', () async {
      final EngineState state = await bootstrapEngineGateway(isWeb: true);

      expect(state.status, EngineStatus.ready);
      expect(state.gateway, isA<WebEngineGateway>());
      expect(state.info?.backend, 'web-adapter');
      expect(state.info?.supports(EngineCapability.webCodecsMedia), isTrue);
      expect(state.info?.supports(EngineCapability.ffmpegMedia), isFalse);
      expect(state.isReady, isTrue);
      expect(state.isDegraded, isFalse);

      await state.gateway.dispose();
    });

    test(
      'bootstrap on native initializes NativeEngineGateway when library exists',
      () async {
        final EngineState state = await bootstrapEngineGateway(isWeb: false);

        expect(state.status, EngineStatus.ready);
        expect(state.gateway, isA<NativeEngineGateway>());
        expect(state.info?.backend, 'rust-core');
        expect(state.info?.supports(EngineCapability.documentCore), isTrue);
        expect(state.isReady, isTrue);

        await state.gateway.dispose();
      },
    );

    test(
      'bootstrap falls back to DegradedEngineGateway when library is missing',
      () async {
        final List<String> loggedMessages = <String>[];

        // Provide a non-existent library handle
        final EngineState state = await bootstrapEngineGateway(
          isWeb: false,
          nativeGatewayFactory: ({ExternalLibrary? externalLibrary}) async {
            throw ArgumentError(
              "Failed to load dynamic library 'libkadra_core.so': cannot open shared object file",
            );
          },
          logger: (String msg, [Object? err, StackTrace? st]) {
            loggedMessages.add(msg);
          },
        );

        expect(state.status, EngineStatus.degraded);
        expect(state.gateway, isA<DegradedEngineGateway>());
        expect(state.info?.backend, 'degraded');
        expect(state.info?.capabilities, isEmpty);
        expect(state.isDegraded, isTrue);
        expect(state.degradedReason, contains('unavailable'));

        // Ensure a diagnostic warning was logged
        expect(loggedMessages, isNotEmpty);
        expect(loggedMessages.first, contains('degraded mode'));

        await state.gateway.dispose();
      },
    );

    test('DegradedEngineGateway throws StateError on runSyntheticJob', () {
      final DegradedEngineGateway gateway = DegradedEngineGateway(
        reason: 'Test reason',
      );

      expect(
        () => gateway.runSyntheticJob(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('engine is in degraded mode'),
          ),
        ),
      );
      expect(() => gateway.simulateWork(), throwsA(isA<StateError>()));
    });

    test('InitializingEngineGateway delegates info() once completed', () async {
      final InitializingEngineGateway placeholder = InitializingEngineGateway();
      final FakeEngineGateway fake = FakeEngineGateway(version: '1.2.3-test');

      final Future<EngineInfo> infoFuture = placeholder.info();

      // Complete in the next event turn
      placeholder.complete(fake);

      final EngineInfo info = await infoFuture;
      expect(info.backend, 'fake');
      expect(info.version, '1.2.3-test');

      await placeholder.dispose();
      expect(placeholder.info, throwsStateError);
    });

    test('proper dispose releases gateway and prevents reuse', () async {
      final DegradedEngineGateway gateway = DegradedEngineGateway();
      await gateway.dispose();

      expect(gateway.info, throwsStateError);
      expect(gateway.runSyntheticJob, throwsStateError);
    });
  });
}
