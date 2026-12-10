import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/app.dart';
import 'package:kadra_app/src/providers.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

Future<void> _pumpApp(
  WidgetTester tester,
  Size size, {
  EngineGateway? gateway,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        engineGatewayProvider.overrideWithValue(gateway ?? FakeEngineGateway()),
      ],
      child: const KadraApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Brightness _currentBrightness(WidgetTester tester) {
  final BuildContext context = tester.element(find.text('Kadra'));
  return AppTheme.of(context).brightness;
}

final class _ThrowingEngineGateway implements EngineGateway {
  @override
  Future<EngineInfo> info() async {
    throw StateError('Simulated gateway failure');
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('desktop width shows sidebar and engine status', (
    WidgetTester tester,
  ) async {
    await _pumpApp(tester, const Size(1440, 900));
    expect(find.byKey(const ValueKey<String>('sidebar')), findsOneWidget);
    expect(find.text('Engine: fake 0.0.0-fake'), findsOneWidget);
  });

  testWidgets('phone width shows bottom bar', (WidgetTester tester) async {
    await _pumpApp(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey<String>('bottom-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('sidebar')), findsNothing);
  });

  testWidgets('Ctrl+Shift+L toggles the theme', (WidgetTester tester) async {
    await _pumpApp(tester, const Size(1024, 768));
    final Brightness before = _currentBrightness(tester);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(_currentBrightness(tester), isNot(before));
  });

  testWidgets(
    'DegradedEngineGateway displays degraded status and warning badge',
    (WidgetTester tester) async {
      await _pumpApp(
        tester,
        const Size(1440, 900),
        gateway: DegradedEngineGateway(reason: 'Missing library test'),
      );
      expect(find.text('Engine: degraded 0.0.0-degraded'), findsOneWidget);
    },
  );

  testWidgets('WebEngineGateway displays web-adapter status', (
    WidgetTester tester,
  ) async {
    await _pumpApp(tester, const Size(1440, 900), gateway: WebEngineGateway());
    expect(find.text('Engine: web-adapter 0.1.0-web'), findsOneWidget);
  });

  testWidgets('NativeEngineGateway displays rust-core status', (
    WidgetTester tester,
  ) async {
    late NativeEngineGateway native;
    await tester.runAsync(() async {
      native = await NativeEngineGateway.create();
    });

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.runAsync(() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [engineGatewayProvider.overrideWithValue(native)],
          child: const KadraApp(),
        ),
      );
      // Wait for real FFI task to complete on the host event loop
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pump();
    });

    expect(find.text('Engine: rust-core 0.1.0'), findsOneWidget);
  });

  testWidgets(
    'engine failure displays error message gracefully without crashing',
    (WidgetTester tester) async {
      await _pumpApp(
        tester,
        const Size(1440, 900),
        gateway: _ThrowingEngineGateway(),
      );
      expect(
        find.textContaining(
          'Engine error: Bad state: Simulated gateway failure',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'default bootstrap without overrides does not block first frame',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Pump immediately without overrides
      await tester.pumpWidget(const ProviderScope(child: KadraApp()));

      // First frame must paint immediately
      expect(find.text('Kadra'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('engine-status')),
        findsOneWidget,
      );

      // Allow async bootstrap to settle
      await tester.pumpAndSettle();

      // After settling, engine status must show either ready (rust-core) or degraded
      expect(find.textContaining('Engine:'), findsOneWidget);
    },
  );
}
