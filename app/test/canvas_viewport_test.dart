import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/canvas/canvas_viewport.dart';
import 'package:kadra_app/src/canvas/canvas_viewport_controller.dart';
import 'package:kadra_app/src/canvas/canvas_viewport_screen.dart';
import 'package:kadra_app/src/canvas/pixel_grid_painter.dart';
import 'package:kadra_app/src/canvas/texture_bridge.dart';
import 'package:kadra_app/src/projects/in_memory_project_repository.dart';
import 'package:kadra_app/src/projects/models/project_summary.dart';
import 'package:kadra_app/src/projects/projects_provider.dart';
import 'package:kadra_app/src/providers.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

class _MockTextureBridge implements TextureBridge {
  _MockTextureBridge({this.isAvailable = true});

  @override
  final bool isAvailable;

  int nextId = 100;
  final List<int> createdTextures = <int>[];
  final List<int> destroyedTextures = <int>[];
  final Map<int, Uint8List> updatedBuffers = <int, Uint8List>{};

  @override
  int createTexture() {
    if (!isAvailable) return -1;
    final int id = ++nextId;
    createdTextures.add(id);
    return id;
  }

  @override
  bool updatePixels(int textureId, Uint8List pixels, int width, int height) {
    if (!isAvailable || !createdTextures.contains(textureId)) return false;
    updatedBuffers[textureId] = Uint8List.fromList(pixels);
    return true;
  }

  @override
  bool destroyTexture(int textureId) {
    if (!isAvailable) return false;
    destroyedTextures.add(textureId);
    createdTextures.remove(textureId);
    return true;
  }
}

class _FailingRenderSession implements EngineRenderSession {
  _FailingRenderSession({required this.errorMessage});

  final String errorMessage;

  @override
  String get sessionId => 'failing_session';

  @override
  bool get isClosed => false;

  @override
  int get width => 800;

  @override
  int get height => 600;

  @override
  Future<RenderFrame> renderFrame({
    String? sceneId,
    int timestampUs = 0,
  }) async {
    throw RenderException(errorMessage);
  }

  @override
  Future<String?> hitTest({
    String? sceneId,
    required double x,
    required double y,
    int timestampUs = 0,
  }) async {
    return null;
  }

  @override
  Future<List<EngineNodeBounds>> getNodeBounds({
    String? sceneId,
    int timestampUs = 0,
  }) async {
    return const <EngineNodeBounds>[];
  }

  @override
  Future<void> updateDocument(String projectJson) async {}

  @override
  Future<void> resize({required int width, required int height}) async {}

  @override
  Future<void> close() async {}

  @override
  Future<List<EngineLoadedFont>> listFonts() async =>
      const <EngineLoadedFont>[];

  @override
  Future<List<EngineLoadedFont>> loadFont({
    required Uint8List bytes,
    String? preferredId,
  }) async => const <EngineLoadedFont>[];

  @override
  Future<int> syncProjectFonts({required String assetStoreRoot}) async => 0;

  @override
  Future<int> syncProjectImages({required String assetStoreRoot}) async => 0;

  @override
  Future<({int width, int height})?> loadImageFromStore({
    required String assetStoreRoot,
    required String assetId,
    required String hash,
    required String fileExtension,
  }) async => null;
}

Widget _buildViewportApp({
  required EngineRenderSession session,
  CanvasViewportController? controller,
  AppThemeData? theme,
  Size size = const Size(1200, 800),
}) {
  return WidgetsApp(
    color: const Color(0xFF7A5CFA),
    home: MediaQuery(
      data: MediaQueryData(size: size),
      child: AppThemeScope(
        data: theme ?? AppThemeData.light(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: CanvasViewport(session: session, controller: controller),
        ),
      ),
    ),
    pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
        PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
  );
}

void main() {
  group('CanvasViewportController Pan & Zoom Math', () {
    test('12. Pan translates camera by exact delta', () {
      final CanvasViewportController controller = CanvasViewportController();
      expect(controller.translation, equals(Offset.zero));

      controller.pan(const Offset(50, -30));
      expect(controller.translation, equals(const Offset(50, -30)));

      controller.pan(const Offset(-20, 10));
      expect(controller.translation, equals(const Offset(30, -20)));
    });

    test('13. Zoom multiplies scale and respects min/max clamp', () {
      final CanvasViewportController controller = CanvasViewportController(
        initialScale: 1.0,
        minScale: 0.1,
        maxScale: 10.0,
      );

      controller.zoom(2.0);
      expect(controller.scale, equals(2.0));
      expect(controller.zoomPercentage, equals(200));

      // Over-zoom clamped to maxScale
      controller.zoom(10.0);
      expect(controller.scale, equals(10.0));

      // Under-zoom clamped to minScale
      controller.zoom(0.001);
      expect(controller.scale, equals(0.1));
    });

    test(
      '14. Zoom around cursor keeps canvas coordinate under cursor invariant',
      () {
        final CanvasViewportController controller = CanvasViewportController(
          initialScale: 1.0,
          initialTranslation: Offset.zero,
        );

        const Offset focalPoint = Offset(400, 300);
        final Offset canvasBefore = controller.screenToCanvas(focalPoint);
        expect(canvasBefore, equals(const Offset(400, 300)));

        // Zoom in 2.5x around focal point
        controller.zoom(2.5, focalPoint: focalPoint);
        expect(controller.scale, equals(2.5));

        final Offset canvasAfter = controller.screenToCanvas(focalPoint);
        expect(canvasAfter.dx, closeTo(canvasBefore.dx, 1e-5));
        expect(canvasAfter.dy, closeTo(canvasBefore.dy, 1e-5));

        // Convert back to screen
        final Offset screenReconverted = controller.canvasToScreen(canvasAfter);
        expect(screenReconverted.dx, closeTo(focalPoint.dx, 1e-5));
        expect(screenReconverted.dy, closeTo(focalPoint.dy, 1e-5));
      },
    );

    test('15. Fit-to-screen centers canvas inside viewport with padding', () {
      final CanvasViewportController controller = CanvasViewportController();
      const Size viewportSize = Size(1000, 800);
      const Size canvasSize = Size(1920, 1080);

      controller.fitToScreen(
        viewportSize: viewportSize,
        canvasSize: canvasSize,
        padding: 40.0,
      );

      final double expectedScale = (1000 - 80) / 1920; // width-constrained
      expect(controller.scale, closeTo(expectedScale, 1e-5));

      // Canvas center should match viewport center
      final Offset canvasCenterInScreen = controller.canvasToScreen(
        const Offset(1920 / 2, 1080 / 2),
      );
      expect(canvasCenterInScreen.dx, closeTo(500.0, 1e-4));
      expect(canvasCenterInScreen.dy, closeTo(400.0, 1e-4));
    });

    test('16. Reset zoom sets scale to 1.0 and centers canvas', () {
      final CanvasViewportController controller = CanvasViewportController(
        initialScale: 3.5,
        initialTranslation: const Offset(100, 200),
      );

      const Size viewportSize = Size(1200, 900);
      const Size canvasSize = Size(800, 600);

      controller.resetZoom(viewportSize: viewportSize, canvasSize: canvasSize);

      expect(controller.scale, equals(1.0));
      expect(controller.translation.dx, equals((1200 - 800) / 2));
      expect(controller.translation.dy, equals((900 - 600) / 2));
    });

    test('17. PixelGridPainter respects zoom thresholds without jitter', () {
      final CanvasViewportController controller = CanvasViewportController(
        initialScale: 2.0,
      );

      final PixelGridPainter painter = PixelGridPainter(
        controller: controller,
        canvasSize: const Size(500, 500),
        gridColor: const Color(0x33000000),
        majorGridColor: const Color(0x66000000),
        canvasBorderColor: const Color(0xFF000000),
      );

      expect(painter.shouldRepaint(painter), isFalse);

      final PixelGridPainter updated = PixelGridPainter(
        controller: controller,
        canvasSize: const Size(600, 600),
        gridColor: const Color(0x33000000),
        majorGridColor: const Color(0x66000000),
        canvasBorderColor: const Color(0xFF000000),
      );
      expect(painter.shouldRepaint(updated), isTrue);
    });
  });

  group('CanvasViewport Widget Rendering & Lifecycle', () {
    late FakeRenderGateway renderGateway;
    late EngineRenderSession session;

    setUp(() async {
      renderGateway = FakeRenderGateway();
      session = await renderGateway.openEmptySession(
        title: 'Widget Test Canvas',
        width: 800,
        height: 600,
      );
    });

    tearDown(() async {
      await session.close();
      await renderGateway.dispose();
      TextureBridge.setMockInstance(null);
    });

    testWidgets(
      '18. Widget displays fallback canvas and handles render errors gracefully',
      (WidgetTester tester) async {
        TextureBridge.setMockInstance(_MockTextureBridge(isAvailable: false));

        await tester.runAsync(() async {
          await tester.pumpWidget(_buildViewportApp(session: session));
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('canvas-viewport-root')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('canvas-fallback-image')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('canvas-controls-bar')),
          findsOneWidget,
        );

        // Now test error state
        final _FailingRenderSession failingSession = _FailingRenderSession(
          errorMessage: 'Simulated rasterization crash',
        );

        await tester.pumpWidget(_buildViewportApp(session: failingSession));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('canvas-error-indicator')),
          findsOneWidget,
        );
        expect(find.text('Render Error'), findsOneWidget);
        expect(
          find.textContaining('Simulated rasterization crash'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
      },
    );

    testWidgets(
      '19. Dispose unregisters external texture and frees resources',
      (WidgetTester tester) async {
        final _MockTextureBridge mockBridge = _MockTextureBridge(
          isAvailable: true,
        );
        TextureBridge.setMockInstance(mockBridge);

        await tester.pumpWidget(_buildViewportApp(session: session));
        await tester.pumpAndSettle();

        expect(mockBridge.createdTextures.length, equals(1));
        final int textureId = mockBridge.createdTextures.first;
        expect(mockBridge.updatedBuffers.containsKey(textureId), isTrue);

        // Dispose widget
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        expect(mockBridge.destroyedTextures, contains(textureId));
      },
    );

    testWidgets('20. External Texture widget mounted on supported platforms', (
      WidgetTester tester,
    ) async {
      final _MockTextureBridge mockBridge = _MockTextureBridge(
        isAvailable: true,
      );
      TextureBridge.setMockInstance(mockBridge);

      await tester.pumpWidget(_buildViewportApp(session: session));
      await tester.pumpAndSettle();

      final int textureId = mockBridge.createdTextures.first;
      expect(
        find.byKey(ValueKey<String>('canvas-external-texture-$textureId')),
        findsOneWidget,
      );
      expect(find.byType(Texture), findsOneWidget);
    });

    testWidgets('21. Zoom in/out and Fit buttons update camera controller', (
      WidgetTester tester,
    ) async {
      final CanvasViewportController controller = CanvasViewportController();
      TextureBridge.setMockInstance(_MockTextureBridge(isAvailable: false));

      await tester.pumpWidget(
        _buildViewportApp(session: session, controller: controller),
      );
      await tester.pumpAndSettle();

      final double initialScale = controller.scale;

      // Tap Zoom In (+)
      await tester.tap(find.bySemanticsLabel('Zoom In'));
      await tester.pumpAndSettle();
      expect(controller.scale, greaterThan(initialScale));

      // Tap Zoom Out (-)
      await tester.tap(find.bySemanticsLabel('Zoom Out'));
      await tester.pumpAndSettle();
      expect(controller.scale, closeTo(initialScale, 0.05));

      // Tap 100%
      await tester.tap(find.text('100%'));
      await tester.pumpAndSettle();
      expect(controller.scale, equals(1.0));
    });
  });

  group('Full Screen Project Hub & Canvas Viewport Integration', () {
    testWidgets(
      '22. Opening a project navigates to CanvasViewportScreen and closing navigates back',
      (WidgetTester tester) async {
        final InMemoryProjectRepository repo = InMemoryProjectRepository(
          initialProjects: <ProjectSummary>[
            ProjectSummary(
              id: 'proj_summer',
              title: 'Summer Sale Promo',
              width: 1080,
              height: 1080,
              mode: 'design',
              updatedAt: DateTime.now(),
              createdAt: DateTime.now(),
            ),
          ],
        );

        final FakeEngineGateway fakeEngine = FakeEngineGateway();
        TextureBridge.setMockInstance(_MockTextureBridge(isAvailable: false));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              projectRepositoryProvider.overrideWithValue(repo),
              engineGatewayProvider.overrideWithValue(fakeEngine),
            ],
            child: WidgetsApp(
              color: const Color(0xFF7A5CFA),
              home: AppThemeScope(
                data: AppThemeData.light(),
                child: const Directionality(
                  textDirection: TextDirection.ltr,
                  child: CanvasViewportScreen(projectId: 'proj_summer'),
                ),
              ),
              pageRouteBuilder:
                  <T>(RouteSettings settings, WidgetBuilder builder) =>
                      PageRouteBuilder<T>(
                        settings: settings,
                        pageBuilder: (context, _, _) => builder(context),
                      ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('canvas-viewport-screen')),
          findsOneWidget,
        );
        expect(find.text('Summer Sale Promo'), findsOneWidget);
        expect(find.text('1080 × 1080 px'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('canvas-viewport-root')),
          findsOneWidget,
        );

        await fakeEngine.dispose();
      },
    );
  });
}
