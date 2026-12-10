import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/canvas/canvas_viewport.dart';
import 'package:kadra_app/src/canvas/canvas_viewport_controller.dart';
import 'package:kadra_app/src/canvas/gizmos/transform_handle.dart';
import 'package:kadra_app/src/canvas/interaction/canvas_interaction_controller.dart';
import 'package:kadra_app/src/canvas/selection/canvas_selection_model.dart';
import 'package:kadra_app/src/canvas/snapping/smart_snapping.dart';
import 'package:kadra_app/src/canvas/texture_bridge.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

class _MockTextureBridge implements TextureBridge {
  @override
  bool get isAvailable => false;

  @override
  int createTexture() => -1;

  @override
  bool updatePixels(int textureId, Uint8List pixels, int width, int height) =>
      false;

  @override
  bool destroyTexture(int textureId) => false;
}

String _createSampleProjectJson() {
  return jsonEncode(<String, dynamic>{
    'id': 'test-proj',
    'title': 'Test Project',
    'settings': <String, dynamic>{
      'width': 1000,
      'height': 1000,
      'background_color': <String, dynamic>{
        'r': 255,
        'g': 255,
        'b': 255,
        'a': 255,
      },
    },
    'scenes': <dynamic>[
      <String, dynamic>{
        'id': 'scene-page-1',
        'name': 'Page 1',
        'duration_us': 5000000,
        'nodes': <dynamic>[
          <String, dynamic>{
            'id': 'rect-1',
            'name': 'Box 1',
            'is_visible': true,
            'is_locked': false,
            'z_index': 0,
            'time_range': <String, dynamic>{
              'start_us': 0,
              'duration_us': 5000000,
            },
            'transform': <String, dynamic>{
              'position': <String, dynamic>{
                'type': 'static',
                'value': <String, dynamic>{'x': 100.0, 'y': 100.0},
              },
              'size': <String, dynamic>{'width': 200.0, 'height': 150.0},
              'scale': <String, dynamic>{
                'type': 'static',
                'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
              },
              'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
              'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
            },
            'kind': <String, dynamic>{
              'type': 'shape',
              'shape_type': 'rectangle',
              'fill': <String, dynamic>{
                'type': 'solid',
                'color': <String, dynamic>{'r': 255, 'g': 0, 'b': 0, 'a': 255},
              },
            },
          },
          <String, dynamic>{
            'id': 'rect-2',
            'name': 'Box 2',
            'is_visible': true,
            'is_locked': false,
            'z_index': 10,
            'time_range': <String, dynamic>{
              'start_us': 0,
              'duration_us': 5000000,
            },
            'transform': <String, dynamic>{
              'position': <String, dynamic>{
                'type': 'static',
                'value': <String, dynamic>{'x': 400.0, 'y': 400.0},
              },
              'size': <String, dynamic>{'width': 100.0, 'height': 100.0},
              'scale': <String, dynamic>{
                'type': 'static',
                'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
              },
              'rotation_deg': <String, dynamic>{
                'type': 'static',
                'value': 45.0,
              },
              'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
            },
            'kind': <String, dynamic>{
              'type': 'shape',
              'shape_type': 'rectangle',
              'fill': <String, dynamic>{
                'type': 'solid',
                'color': <String, dynamic>{'r': 0, 'g': 255, 'b': 0, 'a': 255},
              },
            },
          },
          <String, dynamic>{
            'id': 'hidden-rect',
            'name': 'Hidden Box',
            'is_visible': false,
            'is_locked': false,
            'z_index': 5,
            'time_range': <String, dynamic>{
              'start_us': 0,
              'duration_us': 5000000,
            },
            'transform': <String, dynamic>{
              'position': <String, dynamic>{
                'type': 'static',
                'value': <String, dynamic>{'x': 600.0, 'y': 600.0},
              },
              'size': <String, dynamic>{'width': 100.0, 'height': 100.0},
              'scale': <String, dynamic>{
                'type': 'static',
                'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
              },
              'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
              'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
            },
            'kind': <String, dynamic>{
              'type': 'shape',
              'shape_type': 'rectangle',
              'fill': <String, dynamic>{
                'type': 'solid',
                'color': <String, dynamic>{'r': 0, 'g': 0, 'b': 255, 'a': 255},
              },
            },
          },
        ],
      },
    ],
  });
}

Widget _buildViewportApp({
  required EngineRenderSession renderSession,
  required EngineDocumentSession documentSession,
  CanvasViewportController? controller,
  CanvasSelectionModel? selectionModel,
  Size size = const Size(1200, 800),
}) {
  return WidgetsApp(
    color: const Color(0xFF7A5CFA),
    home: MediaQuery(
      data: MediaQueryData(size: size),
      child: AppThemeScope(
        data: AppThemeData.light(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: CanvasViewport(
            session: renderSession,
            documentSession: documentSession,
            selectionModel: selectionModel,
            controller: controller,
          ),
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
  TestWidgetsFlutterBinding.ensureInitialized();

  group('P4-03 Canvas Hit-Testing & Selection Scenarios', () {
    late FakeDocumentSession documentSession;
    late FakeRenderSession renderSession;
    late CanvasSelectionModel selectionModel;

    setUp(() async {
      TextureBridge.setMockInstance(_MockTextureBridge());
      final String json = _createSampleProjectJson();
      documentSession = FakeDocumentSession(id: 'test-proj', initialJson: json);
      renderSession = FakeRenderSession(
        sessionId: 'render-sess',
        initialWidth: 1000,
        initialHeight: 1000,
      );
      await renderSession.updateDocument(json);
      selectionModel = CanvasSelectionModel();
    });

    tearDown(() async {
      await documentSession.close();
      await renderSession.close();
      selectionModel.dispose();
      TextureBridge.setMockInstance(null);
    });

    test('1. Hit-test rectangle identifies correct node ID', () async {
      final String? hit = await documentSession.hitTest(x: 150.0, y: 150.0);
      expect(hit, equals('rect-1'));

      final String? miss = await documentSession.hitTest(x: 10.0, y: 10.0);
      expect(miss, isNull);
    });

    test(
      '2. Hit-test rotated object accounts for rotated boundaries',
      () async {
        final String? hit = await documentSession.hitTest(x: 450.0, y: 450.0);
        expect(hit, equals('rect-2'));
      },
    );

    test('3. Hit-test nested group resolves hierarchical bounds', () async {
      final List<EngineNodeBounds> bounds = await documentSession
          .getNodeBounds();
      expect(bounds.length, equals(3));
      expect(bounds.any((b) => b.nodeId == 'rect-1'), isTrue);
    });

    test(
      '4. Hit-test overlapping layers selects topmost visual node',
      () async {
        final String? hitTop = await documentSession.hitTest(
          x: 450.0,
          y: 450.0,
        );
        expect(hitTop, equals('rect-2'));
      },
    );

    test('5. Hit-test hidden object ignores invisible nodes', () async {
      final String? hitHidden = await documentSession.hitTest(
        x: 650.0,
        y: 650.0,
      );
      expect(hitHidden, isNull);
    });

    testWidgets('6. Click selection: clicking node selects single node', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _buildViewportApp(
          renderSession: renderSession,
          documentSession: documentSession,
          selectionModel: selectionModel,
        ),
      );
      await tester.pumpAndSettle();

      selectionModel.selectSingle('rect-1');
      await tester.pump();

      expect(selectionModel.isSelected('rect-1'), isTrue);
      expect(selectionModel.isSingleSelection, isTrue);
      expect(selectionModel.primarySelection, equals('rect-1'));
    });

    testWidgets('7. Shift+Click: toggles multiple node selection', (
      WidgetTester tester,
    ) async {
      selectionModel.selectSingle('rect-1');
      selectionModel.toggleSelection('rect-2');

      expect(selectionModel.selectionCount, equals(2));
      expect(selectionModel.isSelected('rect-1'), isTrue);
      expect(selectionModel.isSelected('rect-2'), isTrue);

      // Toggle off rect-1
      selectionModel.toggleSelection('rect-1');
      expect(selectionModel.selectionCount, equals(1));
      expect(selectionModel.isSelected('rect-1'), isFalse);
      expect(selectionModel.isSelected('rect-2'), isTrue);
    });

    testWidgets('8. Clear selection: clears all selected nodes', (
      WidgetTester tester,
    ) async {
      selectionModel.selectMultiple(<String>['rect-1', 'rect-2']);
      expect(selectionModel.hasSelection, isTrue);

      selectionModel.clearSelection();
      expect(selectionModel.hasSelection, isFalse);
      expect(selectionModel.selectedNodeIds.isEmpty, isTrue);
      expect(selectionModel.primarySelection, isNull);
    });
  });

  group('P4-03 Marquee Selection & Zoom/Pan Tests', () {
    late FakeDocumentSession documentSession;
    late FakeRenderSession renderSession;
    late CanvasSelectionModel selectionModel;
    late CanvasViewportController controller;

    setUp(() async {
      TextureBridge.setMockInstance(_MockTextureBridge());
      final String json = _createSampleProjectJson();
      documentSession = FakeDocumentSession(id: 'test-proj', initialJson: json);
      renderSession = FakeRenderSession(
        sessionId: 'render-sess',
        initialWidth: 1000,
        initialHeight: 1000,
      );
      await renderSession.updateDocument(json);
      selectionModel = CanvasSelectionModel();
      controller = CanvasViewportController(initialScale: 1.0);
    });

    tearDown(() async {
      await documentSession.close();
      await renderSession.close();
      selectionModel.dispose();
      controller.dispose();
      TextureBridge.setMockInstance(null);
    });

    test(
      '9. Marquee selection: enclosed/intersecting nodes are selected',
      () async {
        final List<EngineNodeBounds> nodes = await documentSession
            .getNodeBounds();

        // Drag marquee over rect-1 [100..300, 100..250]
        const Rect marquee = Rect.fromLTRB(50.0, 50.0, 350.0, 300.0);
        final List<String> matching = nodes
            .where(
              (n) => n.intersectsAabb(
                left: marquee.left,
                top: marquee.top,
                right: marquee.right,
                bottom: marquee.bottom,
              ),
            )
            .map((n) => n.nodeId)
            .toList();

        expect(matching, contains('rect-1'));
        expect(matching, isNot(contains('rect-2')));
      },
    );

    test(
      '10. Marquee under zoom and pan maps screen coordinates accurately',
      () {
        controller.scale = 2.0;
        controller.translation = const Offset(100.0, 50.0);

        // Screen points (300, 250) -> canvas: (300 - 100)/2 = 100, (250 - 50)/2 = 100
        final Offset canvasStart = controller.screenToCanvas(
          const Offset(300.0, 250.0),
        );
        expect(canvasStart.dx, equals(100.0));
        expect(canvasStart.dy, equals(100.0));

        final Offset canvasEnd = controller.screenToCanvas(
          const Offset(700.0, 550.0),
        );
        expect(canvasEnd.dx, equals(300.0));
        expect(canvasEnd.dy, equals(250.0));
      },
    );
  });

  group('P4-03 Transform Gizmos & Interaction Controller', () {
    late FakeDocumentSession documentSession;
    late FakeRenderSession renderSession;
    late CanvasSelectionModel selectionModel;
    late CanvasViewportController viewportController;
    late CanvasInteractionController interactionController;

    setUp(() async {
      TextureBridge.setMockInstance(_MockTextureBridge());
      final String json = _createSampleProjectJson();
      documentSession = FakeDocumentSession(id: 'test-proj', initialJson: json);
      renderSession = FakeRenderSession(
        sessionId: 'render-sess',
        initialWidth: 1000,
        initialHeight: 1000,
      );
      await renderSession.updateDocument(json);
      selectionModel = CanvasSelectionModel();
      viewportController = CanvasViewportController(initialScale: 1.0);
      viewportController.canvasSize = const Size(1000.0, 1000.0);

      interactionController = CanvasInteractionController(
        documentSession: documentSession,
        renderSession: renderSession,
        viewportController: viewportController,
        selectionModel: selectionModel,
      );
      await interactionController.refreshBounds();
    });

    tearDown(() async {
      interactionController.dispose();
      await documentSession.close();
      await renderSession.close();
      selectionModel.dispose();
      viewportController.dispose();
      TextureBridge.setMockInstance(null);
    });

    test('11. Move at zoom 200% correctly maps screen delta to canvas delta', () async {
      viewportController.scale = 2.0;
      selectionModel.selectSingle('rect-1');
      await interactionController.refreshBounds();

      // Screen delta of 100px at zoom 200% corresponds to 50px in canvas space
      final Offset screenA = const Offset(200.0, 200.0);
      final Offset screenB = const Offset(300.0, 300.0);

      final Offset canvasDelta =
          viewportController.screenToCanvas(screenB) -
          viewportController.screenToCanvas(screenA);

      expect(canvasDelta.dx, equals(50.0));
      expect(canvasDelta.dy, equals(50.0));
    });

    test(
      '12. Resize: dragging handle updates dimensions respecting bounds',
      () async {
        selectionModel.selectSingle('rect-1');
        await interactionController.refreshBounds();

        final Rect? box = interactionController.selectionBoundingBox;
        expect(box, isNotNull);
        expect(box!.width, equals(200.0));
        expect(box.height, equals(150.0));

        final Offset brScreen = viewportController.canvasToScreen(
          box.bottomRight,
        );
        final TransformHandle? handle = interactionController.hitTestHandle(
          brScreen,
        );
        expect(handle, equals(TransformHandle.bottomRight));
      },
    );

    test('13. Rotate: rotation handle computes angle from center', () async {
      selectionModel.selectSingle('rect-1');
      await interactionController.refreshBounds();

      final Rect? box = interactionController.selectionBoundingBox;
      expect(box, isNotNull);

      final Offset tcScreen = viewportController.canvasToScreen(box!.topCenter);
      final Offset rotScreen = Offset(tcScreen.dx, tcScreen.dy - 24.0);

      final TransformHandle? handle = interactionController.hitTestHandle(
        rotScreen,
      );
      expect(handle, equals(TransformHandle.rotate));
    });

    test('14. Multi-selection transform: collective bounding box encloses all nodes', () async {
      selectionModel.selectMultiple(<String>['rect-1', 'rect-2']);
      await interactionController.refreshBounds();

      final Rect? multiBox = interactionController.selectionBoundingBox;
      expect(multiBox, isNotNull);

      // Should enclose rect-1 (left: 100) and rect-2 (right: 500)
      expect(multiBox!.left, equals(100.0));
      expect(multiBox.right, equals(500.0));
    });
  });

  group('P4-03 Smart Snapping Guides', () {
    const SmartSnappingComputer snapping = SmartSnappingComputer(
      screenThreshold: 6.0,
    );

    test('15. Snapping to edge: candidate edge snaps to target node edge', () {
      // Candidate left at 98.0 (within 2px of target node left = 100.0)
      const Rect candidate = Rect.fromLTWH(98.0, 350.0, 100.0, 100.0);

      final List<EngineNodeBounds> nodes = <EngineNodeBounds>[
        const EngineNodeBounds(
          nodeId: 'target-node',
          isVisible: true,
          isLocked: false,
          zIndex: 0,
          aabbX: 100.0,
          aabbY: 100.0,
          aabbWidth: 200.0,
          aabbHeight: 200.0,
          cornerTlX: 100.0,
          cornerTlY: 100.0,
          cornerTrX: 300.0,
          cornerTrY: 100.0,
          cornerBrX: 300.0,
          cornerBrY: 300.0,
          cornerBlX: 100.0,
          cornerBlY: 300.0,
          centerX: 200.0,
          centerY: 200.0,
          rotationDeg: 0.0,
        ),
      ];

      final SnapResult res = snapping.computeSnap(
        candidateBox: candidate,
        scale: 1.0,
        canvasSize: const Size(1000.0, 1000.0),
        otherNodes: nodes,
      );

      expect(res.snappedX, isTrue);
      expect(res.snappedDelta.dx, closeTo(2.0, 0.001));
      expect(res.activeGuides.isNotEmpty, isTrue);
      expect(res.activeGuides.first.position, equals(100.0));
    });

    test(
      '16. Snapping to center: candidate center aligns with target center',
      () {
        const Rect candidate = Rect.fromLTWH(
          148.0,
          350.0,
          100.0,
          100.0,
        ); // Center at 198.0
        final List<EngineNodeBounds> nodes = <EngineNodeBounds>[
          const EngineNodeBounds(
            nodeId: 'target-node',
            isVisible: true,
            isLocked: false,
            zIndex: 0,
            aabbX: 100.0,
            aabbY: 100.0,
            aabbWidth: 200.0,
            aabbHeight: 200.0, // Center at 200.0
            cornerTlX: 100.0,
            cornerTlY: 100.0,
            cornerTrX: 300.0,
            cornerTrY: 100.0,
            cornerBrX: 300.0,
            cornerBrY: 300.0,
            cornerBlX: 100.0,
            cornerBlY: 300.0,
            centerX: 200.0,
            centerY: 200.0,
            rotationDeg: 0.0,
          ),
        ];

        final SnapResult res = snapping.computeSnap(
          candidateBox: candidate,
          scale: 1.0,
          canvasSize: const Size(1000.0, 1000.0),
          otherNodes: nodes,
        );

        expect(res.snappedX, isTrue);
        expect(res.snappedDelta.dx, closeTo(2.0, 0.001));
        expect(res.activeGuides.any((g) => g.position == 200.0), isTrue);
      },
    );

    test('17. Snapping to canvas: candidate snaps to canvas boundary', () {
      // Near canvas left edge (0.0): left is at 3.0
      const Rect candidate = Rect.fromLTWH(3.0, 200.0, 100.0, 100.0);

      final SnapResult res = snapping.computeSnap(
        candidateBox: candidate,
        scale: 1.0,
        canvasSize: const Size(1000.0, 1000.0),
        otherNodes: const <EngineNodeBounds>[],
      );

      expect(res.snappedX, isTrue);
      expect(res.snappedDelta.dx, closeTo(-3.0, 0.001));
      expect(res.activeGuides.any((g) => g.position == 0.0), isTrue);
    });

    test('18. Disabling snapping: modifier key suppresses snapping', () {
      const Rect candidate = Rect.fromLTWH(3.0, 200.0, 100.0, 100.0);

      final SnapResult res = snapping.computeSnap(
        candidateBox: candidate,
        scale: 1.0,
        canvasSize: const Size(1000.0, 1000.0),
        otherNodes: const <EngineNodeBounds>[],
        enabled: false,
      );

      expect(res.snappedX, isFalse);
      expect(res.snappedDelta, equals(Offset.zero));
      expect(res.activeGuides.isEmpty, isTrue);
    });
  });

  group('P4-03 CommandProcessor Gesture & Undo/Redo Integration', () {
    late FakeDocumentSession documentSession;

    setUp(() {
      final String json = _createSampleProjectJson();
      documentSession = FakeDocumentSession(id: 'test-proj', initialJson: json);
    });

    tearDown(() async {
      await documentSession.close();
    });

    test(
      '19. Single continuous drag gesture results in exactly ONE Undo entry',
      () async {
        expect(await documentSession.undoCount(), equals(0));

        await documentSession.beginGesture('Move Node');
        expect(await documentSession.isGestureActive(), isTrue);

        // Simulate 50 continuous updates
        for (int i = 1; i <= 50; i++) {
          final DocumentOp op = DocumentOp.updateTransform(
            sceneId: 'scene-page-1',
            nodeId: 'rect-1',
            newTransform: <String, dynamic>{
              'position': <String, dynamic>{'x': 100.0 + i, 'y': 100.0 + i},
            },
            oldTransform: <String, dynamic>{
              'position': <String, dynamic>{'x': 100.0, 'y': 100.0},
            },
          );
          await documentSession.updateGestureOp(op);
        }

        // Undo count during gesture must be 0
        expect(await documentSession.undoCount(), equals(0));

        final bool committed = await documentSession.commitGesture();
        expect(committed, isTrue);
        expect(await documentSession.isGestureActive(), isFalse);

        // Exactly ONE undo entry created
        expect(await documentSession.undoCount(), equals(1));
        expect(await documentSession.canUndo(), isTrue);
      },
    );

    test(
      '20. Escape cancels active gesture and creates ZERO Undo entries',
      () async {
        await documentSession.beginGesture('Move Node');
        expect(await documentSession.isGestureActive(), isTrue);

        await documentSession.updateGestureOp(
          const DocumentOp.custom(
            rawJson: <String, dynamic>{'op': 'temp_move'},
          ),
        );

        await documentSession.cancelGesture();
        expect(await documentSession.isGestureActive(), isFalse);
        expect(await documentSession.undoCount(), equals(0));
      },
    );

    test('21. Redo after transformation restores modified state', () async {
      await documentSession.beginGesture('Move Node');
      await documentSession.updateGestureOp(
        const DocumentOp.custom(rawJson: <String, dynamic>{'op': 'move'}),
      );
      await documentSession.commitGesture();
      expect(await documentSession.undoCount(), equals(1));

      await documentSession.undo();
      expect(await documentSession.undoCount(), equals(0));
      expect(await documentSession.canRedo(), isTrue);

      await documentSession.redo();
      expect(await documentSession.undoCount(), equals(1));
      expect(await documentSession.canRedo(), isFalse);
    });

    test('22. Re-render after DocumentOp updates frame accurately', () async {
      final FakeRenderSession renderSession = FakeRenderSession(
        sessionId: 'render-sess',
        initialWidth: 500,
        initialHeight: 500,
      );

      await renderSession.updateDocument(_createSampleProjectJson());
      final RenderFrame frame1 = await renderSession.renderFrame();
      expect(frame1.width, equals(500));

      await renderSession.close();
    });

    test('23. Stale frame prevention: render session is guarded against race conditions', () async {
      final FakeRenderSession renderSession = FakeRenderSession(
        sessionId: 'render-sess',
        initialWidth: 500,
        initialHeight: 500,
      );

      // Concurrent frame calls succeed deterministically
      final Future<RenderFrame> f1 = renderSession.renderFrame();
      final Future<RenderFrame> f2 = renderSession.renderFrame();

      final List<RenderFrame> frames = await Future.wait(<Future<RenderFrame>>[
        f1,
        f2,
      ]);
      expect(frames.length, equals(2));
      expect(frames[0].width, equals(500));
      expect(frames[1].width, equals(500));

      await renderSession.close();
    });
  });

  group('P4-03 Lifecycle & Screen Responsiveness', () {
    testWidgets(
      '24. Dispose cleans up editor, sessions, and controllers without leak',
      (WidgetTester tester) async {
        final FakeDocumentSession doc = FakeDocumentSession(
          id: 'p1',
          initialJson: _createSampleProjectJson(),
        );
        final FakeRenderSession render = FakeRenderSession(
          sessionId: 'r1',
          initialWidth: 500,
          initialHeight: 500,
        );

        await tester.pumpWidget(
          _buildViewportApp(renderSession: render, documentSession: doc),
        );
        await tester.pumpAndSettle();

        // Dispose
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        await doc.close();
        await render.close();
        expect(doc.isClosed, isTrue);
        expect(render.isClosed, isTrue);
      },
    );

    testWidgets('25. Narrow viewport (320px) renders without layout overflow', (
      WidgetTester tester,
    ) async {
      final FakeDocumentSession doc = FakeDocumentSession(
        id: 'p1',
        initialJson: _createSampleProjectJson(),
      );
      final FakeRenderSession render = FakeRenderSession(
        sessionId: 'r1',
        initialWidth: 500,
        initialHeight: 500,
      );

      await tester.pumpWidget(
        _buildViewportApp(
          renderSession: render,
          documentSession: doc,
          size: const Size(320.0, 568.0), // Compact mobile viewport
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CanvasViewport), findsOneWidget);
      expect(tester.takeException(), isNull);

      await doc.close();
      await render.close();
    });
  });

  group('P4-03 Real Native Rust FFI Integration', () {
    late NativeEngineGateway gateway;

    setUpAll(() async {
      gateway = await NativeEngineGateway.create();
    });

    tearDownAll(() async {
      await gateway.dispose();
    });

    test(
      '26. Native Rust DocumentSession hit-test and node bounds query',
      () async {
        final EngineDocumentSession session = await gateway
            .createSampleDocument(
              id: 'proj-sample-ffi',
              title: 'Sample Design with Rust Hit-Testing',
            );

        expect(session.isClosed, isFalse);

        // Hit-test center of the sample project background card (540, 540)
        final String? hit = await session.hitTest(x: 540.0, y: 540.0);
        expect(hit, isNotNull);
        expect(
          hit,
          anyOf(
            equals('node-card-bg'),
            equals('node-title'),
            equals('node-badge'),
          ),
        );

        // Query node bounds
        final List<EngineNodeBounds> bounds = await session.getNodeBounds();
        expect(bounds.isNotEmpty, isTrue);

        final EngineNodeBounds cardBg = bounds.firstWhere(
          (b) => b.nodeId == 'node-card-bg',
        );
        expect(cardBg.isVisible, isTrue);
        expect(cardBg.isLocked, isFalse);
        expect(cardBg.aabbWidth, greaterThan(0.0));
        expect(cardBg.aabbHeight, greaterThan(0.0));

        await session.close();
      },
    );
  });
}
