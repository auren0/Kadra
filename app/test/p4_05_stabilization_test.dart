import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import 'package:kadra_app/src/canvas/canvas_viewport.dart';
import 'package:kadra_app/src/canvas/canvas_viewport_controller.dart';
import 'package:kadra_app/src/canvas/controller/canvas_editor_controller.dart';
import 'package:kadra_app/src/canvas/inspector/alignment_section.dart';
import 'package:kadra_app/src/canvas/inspector/context_inspector.dart';
import 'package:kadra_app/src/canvas/inspector/transform_section.dart';
import 'package:kadra_app/src/canvas/inspector/typography_inspector_section.dart';
import 'package:kadra_app/src/canvas/interaction/canvas_interaction_controller.dart';
import 'package:kadra_app/src/canvas/models/canvas_document_models.dart';
import 'package:kadra_app/src/canvas/panels/layer_row_item.dart';
import 'package:kadra_app/src/canvas/panels/layer_tree_panel.dart';
import 'package:kadra_app/src/canvas/selection/canvas_selection_model.dart';

Widget _appShell(Widget child, {Size size = const Size(1280, 900)}) {
  return WidgetsApp(
    color: const Color(0xFF7A5CFA),
    home: MediaQuery(
      data: MediaQueryData(size: size),
      child: AppThemeScope(
        data: AppThemeData.light(),
        child: Directionality(textDirection: TextDirection.ltr, child: child),
      ),
    ),
    pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
        PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
  );
}

Map<String, dynamic> _rectNodeJson({
  required String id,
  required String name,
  required double x,
  required double y,
  required double width,
  required double height,
  String? parentId,
  int zIndex = 0,
  bool isLocked = false,
  double opacity = 1.0,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
    'track_id': null,
    'parent_id': parentId,
    'z_index': zIndex,
    'is_visible': true,
    'is_locked': isLocked,
    'opacity': <String, dynamic>{'type': 'static', 'value': opacity},
    'blend_mode': 'normal',
    'transform': <String, dynamic>{
      'position': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': x, 'y': y},
      },
      'size': <String, dynamic>{'width': width, 'height': height},
      'scale': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
      },
      'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
      'anchor': <String, dynamic>{'x': 0.0, 'y': 0.0},
    },
    'kind': <String, dynamic>{
      'kind': 'shape',
      'data': <String, dynamic>{
        'shape_type': <String, dynamic>{
          'kind': 'rounded_rectangle',
          'corner_radius': 16.0,
        },
        'fill': <String, dynamic>{
          'type': 'solid',
          'color': <String, dynamic>{'r': 79, 'g': 70, 'b': 229, 'a': 255},
        },
        'stroke': <String, dynamic>{
          'color': <String, dynamic>{'r': 30, 'g': 41, 'b': 59, 'a': 255},
          'width': 4.0,
        },
      },
    },
  };
}

Map<String, dynamic> _groupNodeJson({
  required String id,
  required String name,
  required List<String> childrenIds,
  String? parentId,
  int zIndex = 0,
  bool isLocked = false,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
    'track_id': null,
    'parent_id': parentId,
    'z_index': zIndex,
    'is_visible': true,
    'is_locked': isLocked,
    'opacity': <String, dynamic>{'type': 'static', 'value': 1.0},
    'blend_mode': 'normal',
    'transform': <String, dynamic>{
      'position': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': 0.0, 'y': 0.0},
      },
      'size': <String, dynamic>{'width': 100.0, 'height': 100.0},
      'scale': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
      },
      'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
      'anchor': <String, dynamic>{'x': 0.0, 'y': 0.0},
    },
    'kind': <String, dynamic>{
      'kind': 'group',
      'data': <String, dynamic>{'children_ids': childrenIds},
    },
  };
}

Map<String, dynamic> _textNodeJson({
  required String id,
  required String name,
  required String text,
  String fontFamily = 'Noto Sans',
  double fontSize = 36.0,
  int fontWeight = 400,
  String? fontAssetId,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
    'track_id': null,
    'parent_id': null,
    'z_index': 0,
    'is_visible': true,
    'is_locked': false,
    'opacity': <String, dynamic>{'type': 'static', 'value': 1.0},
    'blend_mode': 'normal',
    'transform': <String, dynamic>{
      'position': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': 40.0, 'y': 40.0},
      },
      'size': <String, dynamic>{'width': 320.0, 'height': 90.0},
      'scale': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
      },
      'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
      'anchor': <String, dynamic>{'x': 0.0, 'y': 0.0},
    },
    'kind': <String, dynamic>{
      'kind': 'text',
      'data': <String, dynamic>{
        'text': text,
        'font_family': fontFamily,
        'font_size': fontSize,
        'font_weight': fontWeight,
        'color': <String, dynamic>{'r': 17, 'g': 24, 'b': 39, 'a': 255},
        'alignment': 'left',
        'letter_spacing': 0.0,
        'line_height': 1.2,
        'font_asset_id': fontAssetId,
      },
    },
  };
}

String _buildProjectJson({
  String id = 'p4-05-test',
  int width = 800,
  int height = 600,
  required List<Map<String, dynamic>> nodes,
}) {
  return jsonEncode(<String, dynamic>{
    'schema_version': 1,
    'id': id,
    'title': 'P4-05 Stabilization Test',
    'created_at_ms': 0,
    'updated_at_ms': 0,
    'settings': <String, dynamic>{
      'width': width,
      'height': height,
      'frame_rate': <String, dynamic>{'numerator': 30, 'denominator': 1},
      'color_space': 'srgb',
      'sample_rate': 48000,
      'mode': 'design',
      'background_color': <String, dynamic>{
        'r': 255,
        'g': 255,
        'b': 255,
        'a': 255,
      },
    },
    'scenes': <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 's1',
        'name': 'Page 1',
        'duration': 5000000,
        'tracks': <dynamic>[],
        'nodes': nodes,
      },
    ],
    'assets': <dynamic>[],
  });
}

class _TestWorkspace {
  _TestWorkspace({
    required this.gateway,
    required this.docSession,
    required this.renderSession,
    required this.selectionModel,
    required this.viewportController,
    required this.editorController,
    required this.interactionController,
  });

  final FakeEngineGateway gateway;
  final EngineDocumentSession docSession;
  final FakeRenderSession renderSession;
  final CanvasSelectionModel selectionModel;
  final CanvasViewportController viewportController;
  final CanvasEditorController editorController;
  final CanvasInteractionController interactionController;

  static Future<_TestWorkspace> fromJson(
    String projectJson, {
    int width = 800,
    int height = 600,
    List<EngineLoadedFont>? fonts,
  }) async {
    final FakeEngineGateway gateway = FakeEngineGateway();
    final EngineDocumentSession docSession = await gateway.openDocument(
      json: projectJson,
    );
    final FakeRenderSession renderSession = FakeRenderSession(
      sessionId: 'render-test',
      initialWidth: width,
      initialHeight: height,
      initialProjectJson: projectJson,
      initialFonts: fonts,
    );
    final CanvasSelectionModel selectionModel = CanvasSelectionModel();
    final CanvasViewportController viewportController =
        CanvasViewportController();
    final CanvasEditorController editorController = CanvasEditorController(
      documentSession: docSession,
      renderSession: renderSession,
      selectionModel: selectionModel,
      viewportController: viewportController,
    );
    await editorController.initialize();

    final CanvasInteractionController interactionController =
        CanvasInteractionController(
          viewportController: viewportController,
          selectionModel: selectionModel,
          documentSession: docSession,
          renderSession: renderSession,
          sceneId: 's1',
        );
    await interactionController.refreshBounds();

    return _TestWorkspace(
      gateway: gateway,
      docSession: docSession,
      renderSession: renderSession,
      selectionModel: selectionModel,
      viewportController: viewportController,
      editorController: editorController,
      interactionController: interactionController,
    );
  }

  static Future<_TestWorkspace> sample({List<EngineLoadedFont>? fonts}) async {
    final FakeEngineGateway gateway = FakeEngineGateway();
    final EngineDocumentSession docSession = await gateway.createSampleDocument(
      id: 'sample-p405',
      title: 'Sample P4-05',
    );
    final String json = await docSession.getJson();
    final FakeRenderSession renderSession = FakeRenderSession(
      sessionId: 'render-sample',
      initialWidth: 1080,
      initialHeight: 1080,
      initialProjectJson: json,
      initialFonts: fonts,
    );
    final CanvasSelectionModel selectionModel = CanvasSelectionModel();
    final CanvasViewportController viewportController =
        CanvasViewportController();
    final CanvasEditorController editorController = CanvasEditorController(
      documentSession: docSession,
      renderSession: renderSession,
      selectionModel: selectionModel,
      viewportController: viewportController,
    );
    await editorController.initialize();

    final CanvasInteractionController interactionController =
        CanvasInteractionController(
          viewportController: viewportController,
          selectionModel: selectionModel,
          documentSession: docSession,
          renderSession: renderSession,
          sceneId: 'scene-page-1',
        );
    await interactionController.refreshBounds();

    return _TestWorkspace(
      gateway: gateway,
      docSession: docSession,
      renderSession: renderSession,
      selectionModel: selectionModel,
      viewportController: viewportController,
      editorController: editorController,
      interactionController: interactionController,
    );
  }

  Future<void> dispose() async {
    interactionController.dispose();
    editorController.dispose();
    if (!docSession.isClosed) await docSession.close();
    if (!renderSession.isClosed) await renderSession.close();
    await gateway.dispose();
  }
}

void main() {
  group('Defect #1 — Hierarchical Lock Propagation (Widget & Interaction)', () {
    testWidgets(
      '1. Attempt to move child of locked group on canvas is blocked (0 Undo, unchanged position)',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _groupNodeJson(
              id: 'grp-locked',
              name: 'Locked Group',
              childrenIds: <String>['child-box'],
              isLocked: true,
            ),
            _rectNodeJson(
              id: 'child-box',
              name: 'Child Box',
              x: 100,
              y: 100,
              width: 200,
              height: 150,
              parentId: 'grp-locked',
              isLocked: false,
            ),
          ],
        );

        final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
        addTearDown(ws.dispose);

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 800,
              height: 600,
              child: CanvasViewport(
                session: ws.renderSession,
                documentSession: ws.docSession,
                editorController: ws.editorController,
                selectionModel: ws.selectionModel,
                controller: ws.viewportController,
                sceneId: 's1',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Ensure 1:1 viewport transform at origin so canvas coords == screen coords
        ws.viewportController.scale = 1.0;
        ws.viewportController.translation = Offset.zero;
        await tester.pump();

        final Offset centerOfChild = ws.viewportController.canvasToScreen(
          const Offset(200, 175),
        );
        final TestGesture drag = await tester.startGesture(centerOfChild);
        await tester.pump();
        await drag.moveBy(const Offset(80, 60));
        await tester.pump();
        await drag.up();
        await tester.pumpAndSettle();

        await ws.interactionController.flushPendingGestures();
        await ws.editorController.reloadDocument();

        final NodeSnapshot child = ws.editorController.document!.findNode(
          'child-box',
        )!;
        expect(child.transform.posX, closeTo(100, 0.01));
        expect(child.transform.posY, closeTo(100, 0.01));
        expect(ws.editorController.undoCount, equals(0));
        expect(ws.selectionModel.isSelected('child-box'), isFalse);
      },
    );

    testWidgets(
      '2. Marquee selection with locked group excludes locked child and selects unlocked sibling',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _groupNodeJson(
              id: 'grp-locked',
              name: 'Locked Group',
              childrenIds: <String>['locked-child'],
              isLocked: true,
            ),
            _rectNodeJson(
              id: 'locked-child',
              name: 'Locked Child',
              x: 100,
              y: 100,
              width: 120,
              height: 120,
              parentId: 'grp-locked',
              isLocked: false,
            ),
            _rectNodeJson(
              id: 'free-sibling',
              name: 'Free Sibling',
              x: 260,
              y: 100,
              width: 120,
              height: 120,
              isLocked: false,
            ),
          ],
        );

        final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
        addTearDown(ws.dispose);

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 800,
              height: 600,
              child: CanvasViewport(
                session: ws.renderSession,
                documentSession: ws.docSession,
                editorController: ws.editorController,
                selectionModel: ws.selectionModel,
                controller: ws.viewportController,
                sceneId: 's1',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        ws.viewportController.scale = 1.0;
        ws.viewportController.translation = Offset.zero;
        await tester.pump();

        // Drag marquee from (50, 50) across both (100..220) and (260..380) to (420, 260)
        final TestGesture marquee = await tester.startGesture(
          ws.viewportController.canvasToScreen(const Offset(50, 50)),
        );
        await tester.pump();
        await marquee.moveTo(
          ws.viewportController.canvasToScreen(const Offset(420, 260)),
        );
        await tester.pump();
        await marquee.up();
        await tester.pumpAndSettle();

        expect(ws.selectionModel.isSelected('locked-child'), isFalse);
        expect(ws.selectionModel.isSelected('free-sibling'), isTrue);
      },
    );

    testWidgets(
      '3. Attempt to resize already-selected locked object is blocked and locking mid-drag cancels gesture safely',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _groupNodeJson(
              id: 'grp-a',
              name: 'Group A',
              childrenIds: <String>['child-a'],
              isLocked: true,
            ),
            _rectNodeJson(
              id: 'child-a',
              name: 'Child A',
              x: 100,
              y: 100,
              width: 200,
              height: 160,
              parentId: 'grp-a',
              isLocked: false,
            ),
          ],
        );

        final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
        addTearDown(ws.dispose);

        // Select locked child programmatically (as LayerTreePanel allows)
        ws.selectionModel.selectSingle('child-a');
        await ws.interactionController.refreshBounds();
        expect(ws.interactionController.isSelectionLocked, isTrue);

        // Attempt to hit-test and drag the bottom-right resize handle (300, 260)
        ws.viewportController.scale = 1.0;
        ws.viewportController.translation = Offset.zero;

        expect(
          ws.interactionController.hitTestHandle(const Offset(300, 260)),
          isNull,
        );
        await ws.interactionController.onPointerDown(const Offset(300, 260));
        ws.interactionController.onPointerMove(const Offset(380, 320));
        await ws.interactionController.onPointerUp(const Offset(380, 320));
        await ws.interactionController.flushPendingGestures();
        await ws.editorController.reloadDocument();

        final NodeSnapshot childAfter = ws.editorController.document!.findNode(
          'child-a',
        )!;
        expect(childAfter.transform.width, closeTo(200, 0.01));
        expect(childAfter.transform.height, closeTo(160, 0.01));
        expect(ws.editorController.undoCount, equals(0));

        // Now unlock group, start dragging child, then lock parent mid-drag -> active gesture cancelled!
        await ws.editorController.toggleNodeLock('grp-a');
        await ws.interactionController.refreshBounds();
        expect(ws.interactionController.isSelectionLocked, isFalse);

        await ws.interactionController.onPointerDown(const Offset(200, 180));
        ws.interactionController.onPointerMove(const Offset(250, 210));
        expect(ws.interactionController.isTransformGestureActive, isTrue);

        // Lock parent group while gesture is active -> refreshBounds cancels gesture safely
        await ws.editorController.toggleNodeLock('grp-a');
        await ws.interactionController.refreshBounds();
        await ws.interactionController.flushPendingGestures();

        expect(ws.interactionController.isTransformGestureActive, isFalse);
        expect(ws.interactionController.isSelectionLocked, isTrue);
      },
    );

    testWidgets(
      '4. Attempt to edit geometry via TransformSection & AlignmentSection is blocked when effectively locked',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _groupNodeJson(
              id: 'grp-lock',
              name: 'Locked Parent',
              childrenIds: <String>['child-geom'],
              isLocked: true,
            ),
            _rectNodeJson(
              id: 'child-geom',
              name: 'Child Geometry',
              x: 120,
              y: 140,
              width: 200,
              height: 150,
              parentId: 'grp-lock',
              isLocked: false,
            ),
          ],
        );

        final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
        addTearDown(ws.dispose);
        ws.selectionModel.selectSingle('child-geom');

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 320,
              height: 800,
              child: ContextInspector(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // TransformSection displays locked indicator and all geometry text fields are readOnly
        expect(find.byType(TransformSection), findsOneWidget);
        expect(find.byType(AlignmentSection), findsOneWidget);
        expect(find.text('Locked by Group'), findsOneWidget);

        final Iterable<EditableText> fields = tester.widgetList<EditableText>(
          find.descendant(
            of: find.byType(TransformSection),
            matching: find.byType(EditableText),
          ),
        );
        expect(fields.length, greaterThanOrEqualTo(5));
        for (final EditableText field in fields) {
          expect(field.readOnly, isTrue);
        }

        // Direct updateTransform & alignSelection calls are also rejected
        expect(
          await ws.editorController.updateTransform('child-geom', posX: 400),
          isFalse,
        );
        expect(
          await ws.editorController.alignSelection(
            CanvasAlignmentAction.left,
            relativeToCanvas: true,
          ),
          isFalse,
        );

        // Tap an alignment button in UI -> must not move locked node
        final Finder alignLeft = find.bySemanticsLabel('Align Left');
        if (alignLeft.evaluate().isNotEmpty) {
          await tester.tap(alignLeft);
          await tester.pumpAndSettle();
        }

        final NodeSnapshot node = ws.editorController.document!.findNode(
          'child-geom',
        )!;
        expect(node.transform.posX, closeTo(120, 0.01));
        expect(ws.editorController.undoCount, equals(0));
      },
    );

    testWidgets(
      '5. LayerTreePanel displays inherited effective lock and unlocking parent preserves child own lock',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _groupNodeJson(
              id: 'grp-1',
              name: 'Parent Group',
              childrenIds: <String>['child-1', 'child-2'],
              isLocked: true,
            ),
            _rectNodeJson(
              id: 'child-1',
              name: 'Child Unlocked Own',
              x: 20,
              y: 20,
              width: 80,
              height: 80,
              parentId: 'grp-1',
              isLocked: false,
            ),
            _rectNodeJson(
              id: 'child-2',
              name: 'Child Locked Own',
              x: 120,
              y: 20,
              width: 80,
              height: 80,
              parentId: 'grp-1',
              isLocked: true,
            ),
          ],
        );

        final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
        addTearDown(ws.dispose);

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 300,
              height: 700,
              child: LayerTreePanel(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Inherited lock indicator is visible for child-1 (own isLocked=false, ancestor locked)
        expect(
          find.byKey(const ValueKey<String>('layer-inherited-lock-child-1')),
          findsOneWidget,
        );

        // Selecting a locked child in LayerTreePanel is still allowed so user can inspect/unlock it
        await tester.tap(find.text('Child Unlocked Own'));
        await tester.pumpAndSettle();
        expect(ws.selectionModel.primarySelection, equals('child-1'));

        // Unlock Parent Group via LayerTreePanel UI button
        await tester.tap(find.bySemanticsLabel('Unlock layer Parent Group'));
        await tester.pumpAndSettle();

        // child-1 is now unlocked, while child-2 retains its own isLocked == true!
        expect(ws.editorController.isNodeEffectivelyLocked('child-1'), isFalse);
        expect(
          find.byKey(const ValueKey<String>('layer-inherited-lock-child-1')),
          findsNothing,
        );
        expect(
          ws.editorController.document!.findNode('child-2')!.isLocked,
          isTrue,
        );
        expect(ws.editorController.isNodeEffectivelyLocked('child-2'), isTrue);
      },
    );
  });

  group(
    'Defect #2 — Deterministic Hierarchical Layer Ordering (Widget D&D)',
    () {
      testWidgets(
        '6. Real pointer drag-and-drop in LayerTreePanel reorders layers with different z_index',
        (WidgetTester tester) async {
          final String json = _buildProjectJson(
            nodes: <Map<String, dynamic>>[
              _rectNodeJson(
                id: 'layer-low',
                name: 'Low Z Layer',
                x: 10,
                y: 10,
                width: 100,
                height: 100,
                zIndex: 0,
              ),
              _rectNodeJson(
                id: 'layer-high',
                name: 'High Z Layer',
                x: 10,
                y: 10,
                width: 100,
                height: 100,
                zIndex: 50,
              ),
            ],
          );

          final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
          addTearDown(ws.dispose);

          await tester.pumpWidget(
            _appShell(
              SizedBox(
                width: 300,
                height: 700,
                child: LayerTreePanel(controller: ws.editorController),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Initially High Z is displayed at top (y smaller), Low Z below it
          final Finder highRow = find.byWidgetPredicate(
            (Widget w) => w is LayerRowItem && w.node.id == 'layer-high',
          );
          final Finder lowRow = find.byWidgetPredicate(
            (Widget w) => w is LayerRowItem && w.node.id == 'layer-low',
          );
          expect(
            tester.getCenter(highRow).dy,
            lessThan(tester.getCenter(lowRow).dy),
          );

          // Drag Low Z row upward above the top half of High Z row
          final Offset start = tester.getCenter(lowRow);
          final Offset targetTop =
              tester.getTopLeft(highRow) + const Offset(40, 6);
          final TestGesture drag = await tester.startGesture(start);
          await tester.pump();
          await drag.moveTo(Offset(start.dx, (start.dy + targetTop.dy) / 2));
          await tester.pump();
          await drag.moveTo(targetTop);
          await tester.pump();
          await drag.up();
          await tester.pumpAndSettle();

          // Now Low Z must be visually above High Z AND hit-test must return layer-low!
          expect(
            tester.getCenter(lowRow).dy,
            lessThan(tester.getCenter(highRow).dy),
          );
          expect(
            await ws.docSession.hitTest(x: 50, y: 50),
            equals('layer-low'),
          );
          expect(ws.editorController.undoCount, equals(1));
        },
      );

      testWidgets(
        '7. Real pointer drag-and-drop inside group updates children_ids and rejects cross-group drop',
        (WidgetTester tester) async {
          final String json = _buildProjectJson(
            nodes: <Map<String, dynamic>>[
              _rectNodeJson(
                id: 'outside-node',
                name: 'Outside Root',
                x: 10,
                y: 10,
                width: 60,
                height: 60,
                zIndex: 0,
              ),
              _groupNodeJson(
                id: 'grp',
                name: 'My Group',
                childrenIds: <String>['c1', 'c2'],
                zIndex: 10,
              ),
              _rectNodeJson(
                id: 'c1',
                name: 'Child One',
                x: 20,
                y: 20,
                width: 60,
                height: 60,
                parentId: 'grp',
                zIndex: 1,
              ),
              _rectNodeJson(
                id: 'c2',
                name: 'Child Two',
                x: 20,
                y: 20,
                width: 60,
                height: 60,
                parentId: 'grp',
                zIndex: 9,
              ),
            ],
          );

          final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
          addTearDown(ws.dispose);

          await tester.pumpWidget(
            _appShell(
              SizedBox(
                width: 300,
                height: 700,
                child: LayerTreePanel(controller: ws.editorController),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final Finder c1Row = find.byWidgetPredicate(
            (Widget w) => w is LayerRowItem && w.node.id == 'c1',
          );
          final Finder c2Row = find.byWidgetPredicate(
            (Widget w) => w is LayerRowItem && w.node.id == 'c2',
          );
          final Finder outsideRow = find.byWidgetPredicate(
            (Widget w) => w is LayerRowItem && w.node.id == 'outside-node',
          );

          // Attempt invalid cross-group drop: drag c1 onto outside-node -> rejected (0 undo!)
          final TestGesture badDrag = await tester.startGesture(
            tester.getCenter(c1Row),
          );
          await tester.pump();
          await badDrag.moveTo(tester.getCenter(outsideRow));
          await tester.pump();
          await badDrag.up();
          await tester.pumpAndSettle();
          expect(ws.editorController.undoCount, equals(0));

          // Valid drop inside group: drag c1 above c2
          final Offset c1Center = tester.getCenter(c1Row);
          final Offset c2Top = tester.getTopLeft(c2Row) + const Offset(40, 6);
          final TestGesture goodDrag = await tester.startGesture(c1Center);
          await tester.pump();
          await goodDrag.moveTo(c2Top);
          await tester.pump();
          await goodDrag.up();
          await tester.pumpAndSettle();

          expect(ws.editorController.undoCount, equals(1));
          final GroupNodeSnapshot grpKind =
              ws.editorController.document!.findNode('grp')!.kind
                  as GroupNodeSnapshot;
          expect(grpKind.childrenIds, equals(<String>['c2', 'c1']));
          expect(
            ws.editorController.document!.findNode('c1')!.parentId,
            equals('grp'),
          );
        },
      );

      testWidgets(
        '8. Undo and Redo after real LayerTreePanel drag-and-drop restore exact order and z_index',
        (WidgetTester tester) async {
          final String json = _buildProjectJson(
            nodes: <Map<String, dynamic>>[
              _rectNodeJson(
                id: 'a',
                name: 'Alpha',
                x: 10,
                y: 10,
                width: 80,
                height: 80,
                zIndex: 2,
              ),
              _rectNodeJson(
                id: 'b',
                name: 'Beta',
                x: 10,
                y: 10,
                width: 80,
                height: 80,
                zIndex: 20,
              ),
            ],
          );

          final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
          addTearDown(ws.dispose);

          await tester.pumpWidget(
            _appShell(
              SizedBox(
                width: 300,
                height: 700,
                child: LayerTreePanel(controller: ws.editorController),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final Finder aRow = find.byWidgetPredicate(
            (Widget w) => w is LayerRowItem && w.node.id == 'a',
          );
          final Finder bRow = find.byWidgetPredicate(
            (Widget w) => w is LayerRowItem && w.node.id == 'b',
          );

          // Drag Alpha above Beta
          final TestGesture drag = await tester.startGesture(
            tester.getCenter(aRow),
          );
          await tester.pump();
          await drag.moveTo(tester.getTopLeft(bRow) + const Offset(40, 6));
          await tester.pump();
          await drag.up();
          await tester.pumpAndSettle();

          expect(ws.editorController.undoCount, equals(1));
          expect(await ws.docSession.hitTest(x: 40, y: 40), equals('a'));

          // Undo restores Beta on top & Alpha's original zIndex == 2
          await ws.editorController.undo();
          await tester.pumpAndSettle();
          expect(await ws.docSession.hitTest(x: 40, y: 40), equals('b'));
          expect(
            ws.editorController.document!.findNode('a')!.zIndex,
            equals(2),
          );

          // Redo restores Alpha on top
          await ws.editorController.redo();
          await tester.pumpAndSettle();
          expect(await ws.docSession.hitTest(x: 40, y: 40), equals('a'));
        },
      );
    },
  );

  group('Defect #3 — Font Asset Identity Synchronization (Typography UI)', () {
    const List<EngineLoadedFont> testFonts = <EngineLoadedFont>[
      EngineLoadedFont(
        id: 'builtin-noto-sans',
        family: 'Noto Sans',
        weight: 400,
        style: 'normal',
        sha256Hash: 'hash-noto-400',
        byteSize: 100000,
        isFallback: true,
      ),
      EngineLoadedFont(
        id: 'asset-brand-serif-bold',
        family: 'Brand Serif',
        weight: 700,
        style: 'normal',
        sha256Hash: 'hash-brand-700',
        byteSize: 80000,
        isFallback: false,
      ),
      EngineLoadedFont(
        id: 'asset-mono-regular',
        family: 'Brand Mono',
        weight: 400,
        style: 'normal',
        sha256Hash: 'hash-mono-400',
        byteSize: 70000,
        isFallback: false,
      ),
    ];

    testWidgets(
      '9. Selecting a project font via TypographyInspectorSection sets fontFamily, fontWeight, and fontAssetId atomically and shows only available weights',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _textNodeJson(
              id: 'txt-1',
              name: 'Title',
              text: 'Kadra Headline',
              fontFamily: 'Noto Sans',
              fontWeight: 400,
              fontAssetId: null,
            ),
          ],
        );

        final _TestWorkspace ws = await _TestWorkspace.fromJson(
          json,
          fonts: testFonts,
        );
        addTearDown(ws.dispose);
        ws.selectionModel.selectSingle('txt-1');

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 340,
              height: 800,
              child: ContextInspector(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(TypographyInspectorSection), findsOneWidget);

        // Open Font Family selector popover and pick project font Brand Serif (700)
        await tester.tap(
          find.byKey(const ValueKey<String>('typography-font-selector')),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(
            const ValueKey<String>('font-option-asset-brand-serif-bold'),
          ),
        );
        await tester.pumpAndSettle();

        // Atomic update: fontFamily, fontWeight (aligned to 700), and fontAssetId in 1 Undo!
        expect(ws.editorController.undoCount, equals(1));
        final TextNodeSnapshot updated =
            ws.editorController.document!.findNode('txt-1')!.kind
                as TextNodeSnapshot;
        expect(updated.fontFamily, equals('Brand Serif'));
        expect(updated.fontWeight, equals(700));
        expect(updated.fontAssetId, equals('asset-brand-serif-bold'));

        // Weight selector only displays actually available weights for Brand Serif (700, not fake 400/500/600)
        await tester.tap(
          find.byKey(const ValueKey<String>('typography-weight-selector')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('font-weight-700')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('font-weight-500')),
          findsNothing,
        );
      },
    );

    testWidgets(
      '10. Selecting a builtin font via TypographyInspectorSection explicitly clears fontAssetId to null (1 Undo)',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _textNodeJson(
              id: 'txt-1',
              name: 'Title',
              text: 'Kadra Headline',
              fontFamily: 'Brand Serif',
              fontWeight: 700,
              fontAssetId: 'asset-brand-serif-bold',
            ),
          ],
        );

        final _TestWorkspace ws = await _TestWorkspace.fromJson(
          json,
          fonts: testFonts,
        );
        addTearDown(ws.dispose);
        ws.selectionModel.selectSingle('txt-1');

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 340,
              height: 800,
              child: ContextInspector(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey<String>('typography-font-selector')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('font-option-builtin-noto-sans')),
        );
        await tester.pumpAndSettle();

        expect(ws.editorController.undoCount, equals(1));
        final TextNodeSnapshot cleared =
            ws.editorController.document!.findNode('txt-1')!.kind
                as TextNodeSnapshot;
        expect(cleared.fontFamily, equals('Noto Sans'));
        expect(cleared.fontWeight, equals(400));
        expect(cleared.fontAssetId, isNull);

        // Undo restores exact project font identity
        await ws.editorController.undo();
        await tester.pumpAndSettle();
        final TextNodeSnapshot restored =
            ws.editorController.document!.findNode('txt-1')!.kind
                as TextNodeSnapshot;
        expect(restored.fontFamily, equals('Brand Serif'));
        expect(restored.fontWeight, equals(700));
        expect(restored.fontAssetId, equals('asset-brand-serif-bold'));
      },
    );

    testWidgets(
      '11. Changing font via TypographyInspectorSection updates RenderSession and refreshes CanvasViewport bounds',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _textNodeJson(
              id: 'txt-1',
              name: 'Title',
              text: 'Bounds Sync',
              fontFamily: 'Noto Sans',
              fontWeight: 400,
              fontAssetId: null,
            ),
          ],
        );

        final _TestWorkspace ws = await _TestWorkspace.fromJson(
          json,
          fonts: testFonts,
        );
        addTearDown(ws.dispose);
        ws.selectionModel.selectSingle('txt-1');

        await tester.pumpWidget(
          _appShell(
            Row(
              children: <Widget>[
                Expanded(
                  child: CanvasViewport(
                    session: ws.renderSession,
                    documentSession: ws.docSession,
                    editorController: ws.editorController,
                    selectionModel: ws.selectionModel,
                    controller: ws.viewportController,
                    sceneId: 's1',
                  ),
                ),
                SizedBox(
                  width: 340,
                  height: 800,
                  child: ContextInspector(controller: ws.editorController),
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        final int revBefore = ws.editorController.documentRevision;

        await tester.tap(
          find.byKey(const ValueKey<String>('typography-font-selector')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey<String>('font-option-asset-brand-serif-bold'),
          ),
        );
        await tester.pumpAndSettle();

        expect(ws.editorController.documentRevision, greaterThan(revBefore));
        expect(ws.interactionController.selectionBoundingBox, isNotNull);
        expect(
          ws.interactionController.sceneNodeBounds.any(
            (EngineNodeBounds b) => b.nodeId == 'txt-1',
          ),
          isTrue,
        );
      },
    );
  });

  group('Defect #4 — AppSlider Gesture Transactions & Async Consistency', () {
    testWidgets(
      '12, 14, 15, 16. Real AppSlider drag in LayerTreePanel coalesces many pointer moves into 1 Undo, preserves final value, and supports Undo/Redo',
      (WidgetTester tester) async {
        final _TestWorkspace ws = await _TestWorkspace.sample();
        addTearDown(ws.dispose);

        final String targetId = ws.editorController.activeNodes.last.id;
        ws.selectionModel.selectSingle(targetId);

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 300,
              height: 700,
              child: LayerTreePanel(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final double initialOpacity = ws.editorController.document!
            .findNode(targetId)!
            .opacity;
        expect(initialOpacity, closeTo(1.0, 0.001));

        final Finder slider = find.byKey(
          const ValueKey<String>('layers-opacity-slider'),
        );
        expect(slider, findsOneWidget);

        // Perform a continuous drag with 12 incremental pointer moves
        final Offset start = tester.getCenter(slider);
        final TestGesture drag = await tester.startGesture(start);
        await tester.pump();
        for (int i = 0; i < 12; i++) {
          await drag.moveBy(const Offset(-8, 0));
          await tester.pump();
        }
        await drag.up();
        await tester.pumpAndSettle();
        await ws.editorController.flushPendingOperations();

        // Exactly ONE Undo record created!
        expect(ws.editorController.undoCount, equals(1));
        final double finalOpacity = ws.editorController.document!
            .findNode(targetId)!
            .opacity;
        expect(finalOpacity, lessThan(0.4));

        // 15. Undo restores exact initial opacity
        await ws.editorController.undo();
        await tester.pumpAndSettle();
        expect(
          ws.editorController.document!.findNode(targetId)!.opacity,
          closeTo(initialOpacity, 0.001),
        );

        // 16. Redo restores exact final opacity
        await ws.editorController.redo();
        await tester.pumpAndSettle();
        expect(
          ws.editorController.document!.findNode(targetId)!.opacity,
          closeTo(finalOpacity, 0.001),
        );
      },
    );

    testWidgets(
      '13. Real AppSlider drags in TransformSection, ShapeInspectorSection, and TypographyInspectorSection each create exactly 1 Undo',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _rectNodeJson(
              id: 'shape-1',
              name: 'Rounded Box',
              x: 40,
              y: 40,
              width: 240,
              height: 180,
            ),
            _textNodeJson(
              id: 'txt-1',
              name: 'Title Text',
              text: 'Hello Kadra',
              fontSize: 40,
            ),
          ],
        );

        final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
        addTearDown(ws.dispose);
        ws.selectionModel.selectSingle('shape-1');

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 340,
              height: 900,
              child: ContextInspector(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> dragSlider(String keyName, Offset step) async {
          final Finder f = find.byKey(ValueKey<String>(keyName));
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          final TestGesture g = await tester.startGesture(tester.getCenter(f));
          await tester.pump();
          for (int i = 0; i < 6; i++) {
            await g.moveBy(step);
            await tester.pump();
          }
          await g.up();
          await tester.pumpAndSettle();
          await ws.editorController.flushPendingOperations();
        }

        // Transform opacity slider -> 1 Undo
        await dragSlider('transform-opacity-slider', const Offset(-10, 0));
        expect(ws.editorController.undoCount, equals(1));

        // Shape corner radius slider -> 2 Undos total
        await dragSlider('shape-corner-radius-slider', const Offset(10, 0));
        expect(ws.editorController.undoCount, equals(2));

        // Shape stroke width slider -> 3 Undos total
        await dragSlider('shape-stroke-width-slider', const Offset(10, 0));
        expect(ws.editorController.undoCount, equals(3));

        // Switch selection to text node and drag all 3 typography sliders
        ws.selectionModel.selectSingle('txt-1');
        await tester.pumpAndSettle();

        await dragSlider('typography-font-size-slider', const Offset(10, 0));
        expect(ws.editorController.undoCount, equals(4));

        await dragSlider('typography-line-height-slider', const Offset(10, 0));
        expect(ws.editorController.undoCount, equals(5));

        await dragSlider(
          'typography-letter-spacing-slider',
          const Offset(10, 0),
        );
        expect(ws.editorController.undoCount, equals(6));
      },
    );

    testWidgets(
      '17. Cancelling slider gesture via pointer cancel restores initial opacity with 0 Undo entries',
      (WidgetTester tester) async {
        final _TestWorkspace ws = await _TestWorkspace.sample();
        addTearDown(ws.dispose);
        final String targetId = ws.editorController.activeNodes.last.id;
        ws.selectionModel.selectSingle(targetId);

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 300,
              height: 700,
              child: LayerTreePanel(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Finder slider = find.byKey(
          const ValueKey<String>('layers-opacity-slider'),
        );
        final TestGesture drag = await tester.startGesture(
          tester.getCenter(slider),
        );
        await tester.pump();
        for (int i = 0; i < 6; i++) {
          await drag.moveBy(const Offset(-14, 0));
          await tester.pump();
        }
        // Cancel mid-drag
        await drag.cancel();
        await tester.pumpAndSettle();
        await ws.editorController.flushPendingOperations();

        expect(ws.editorController.undoCount, equals(0));
        expect(
          ws.editorController.document!.findNode(targetId)!.opacity,
          closeTo(1.0, 0.001),
        );
        expect(ws.editorController.isGestureActive, isFalse);
      },
    );

    testWidgets(
      '18. Dragging AppSlider without net change creates 0 Undo entries',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _rectNodeJson(
              id: 'n1',
              name: 'Half Opacity Box',
              x: 20,
              y: 20,
              width: 100,
              height: 100,
              opacity: 0.5,
            ),
          ],
        );
        final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
        addTearDown(ws.dispose);
        ws.selectionModel.selectSingle('n1');

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 300,
              height: 700,
              child: LayerTreePanel(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Finder slider = find.byKey(
          const ValueKey<String>('layers-opacity-slider'),
        );
        final Offset center = tester.getCenter(slider);
        final TestGesture drag = await tester.startGesture(center);
        await tester.pump();
        await drag.moveTo(center + const Offset(40, 0));
        await tester.pump();
        // Return right back to exact 0.5 center position
        await drag.moveTo(center);
        await tester.pump();
        await drag.up();
        await tester.pumpAndSettle();
        await ws.editorController.flushPendingOperations();

        expect(ws.editorController.undoCount, equals(0));
        expect(
          ws.editorController.document!.findNode('n1')!.opacity,
          closeTo(0.5, 0.02),
        );
      },
    );

    testWidgets(
      '19. Keyboard control of AppSlider updates opacity and creates clean Undo entries',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _rectNodeJson(
              id: 'n1',
              name: 'Key Box',
              x: 20,
              y: 20,
              width: 100,
              height: 100,
              opacity: 0.5,
            ),
          ],
        );
        final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
        addTearDown(ws.dispose);
        ws.selectionModel.selectSingle('n1');

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 300,
              height: 700,
              child: LayerTreePanel(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Finder slider = find.byKey(
          const ValueKey<String>('layers-opacity-slider'),
        );
        // Click slider center (at current 0.5) to focus it, just like a real user
        await tester.tap(slider);
        await tester.pumpAndSettle();
        await ws.editorController.flushPendingOperations();
        final int undoBeforeKeys = ws.editorController.undoCount;
        final double opacityBeforeKeys = ws.editorController.document!
            .findNode('n1')!
            .opacity;

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        await ws.editorController.flushPendingOperations();

        expect(
          ws.editorController.document!.findNode('n1')!.opacity,
          greaterThan(opacityBeforeKeys),
        );
        expect(ws.editorController.undoCount, equals(undoBeforeKeys + 1));

        await tester.sendKeyEvent(LogicalKeyboardKey.home);
        await tester.pumpAndSettle();
        await ws.editorController.flushPendingOperations();
        expect(
          ws.editorController.document!.findNode('n1')!.opacity,
          closeTo(0.0, 0.001),
        );
        expect(ws.editorController.undoCount, equals(undoBeforeKeys + 2));
      },
    );

    testWidgets(
      '20. Closing panel during active slider drag cancels transaction cleanly and restores initial opacity',
      (WidgetTester tester) async {
        final _TestWorkspace ws = await _TestWorkspace.sample();
        addTearDown(ws.dispose);
        final String targetId = ws.editorController.activeNodes.last.id;
        ws.selectionModel.selectSingle(targetId);

        await tester.pumpWidget(
          _appShell(
            AnimatedBuilder(
              animation: ws.editorController,
              builder: (BuildContext context, _) {
                if (!ws.editorController.isLayersPanelOpen) {
                  return const SizedBox.shrink();
                }
                return SizedBox(
                  width: 300,
                  height: 700,
                  child: LayerTreePanel(controller: ws.editorController),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Finder slider = find.byKey(
          const ValueKey<String>('layers-opacity-slider'),
        );
        final TestGesture drag = await tester.startGesture(
          tester.getCenter(slider),
        );
        await tester.pump();
        await drag.moveBy(const Offset(-50, 0));
        await tester.pump();

        expect(ws.editorController.isGestureActive, isTrue);

        // Close Layers panel while user is mid-drag
        ws.editorController.setLayersPanelOpen(false);
        await tester.pumpAndSettle();
        await drag.up();
        await ws.editorController.flushPendingOperations();

        expect(ws.editorController.isGestureActive, isFalse);
        expect(await ws.docSession.isGestureActive(), isFalse);
        expect(ws.editorController.undoCount, equals(0));
        expect(
          ws.editorController.document!.findNode(targetId)!.opacity,
          closeTo(1.0, 0.001),
        );
      },
    );

    testWidgets(
      '21. Rapid sequential edits of two properties commit strictly in order as 2 Undo entries',
      (WidgetTester tester) async {
        final String json = _buildProjectJson(
          nodes: <Map<String, dynamic>>[
            _rectNodeJson(
              id: 'shape-seq',
              name: 'Sequential Box',
              x: 40,
              y: 40,
              width: 240,
              height: 180,
            ),
          ],
        );
        final _TestWorkspace ws = await _TestWorkspace.fromJson(json);
        addTearDown(ws.dispose);
        ws.selectionModel.selectSingle('shape-seq');

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 340,
              height: 900,
              child: ContextInspector(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Rapid drag 1: opacity slider
        final Finder opacitySlider = find.byKey(
          const ValueKey<String>('transform-opacity-slider'),
        );
        final TestGesture g1 = await tester.startGesture(
          tester.getCenter(opacitySlider),
        );
        await tester.pump();
        await g1.moveBy(const Offset(-40, 0));
        await tester.pump();
        await g1.up();

        // Immediately start drag 2: corner radius slider without waiting for settle
        final Finder radiusSlider = find.byKey(
          const ValueKey<String>('shape-corner-radius-slider'),
        );
        await tester.ensureVisible(radiusSlider);
        await tester.pump();
        final TestGesture g2 = await tester.startGesture(
          tester.getCenter(radiusSlider),
        );
        await tester.pump();
        await g2.moveBy(const Offset(45, 0));
        await tester.pump();
        await g2.up();

        await tester.pumpAndSettle();
        await ws.editorController.flushPendingOperations();

        expect(ws.editorController.undoCount, equals(2));
        expect(ws.editorController.isGestureActive, isFalse);
      },
    );

    testWidgets(
      '22. Concurrent conflicting slider transactions from two panels are rejected without corruption',
      (WidgetTester tester) async {
        final _TestWorkspace ws = await _TestWorkspace.sample();
        addTearDown(ws.dispose);
        final String targetId = ws.editorController.activeNodes.last.id;
        ws.selectionModel.selectSingle(targetId);

        await tester.pumpWidget(
          _appShell(
            Row(
              children: <Widget>[
                SizedBox(
                  width: 300,
                  height: 700,
                  child: LayerTreePanel(controller: ws.editorController),
                ),
                SizedBox(
                  width: 340,
                  height: 700,
                  child: ContextInspector(controller: ws.editorController),
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Finder layersSlider = find.byKey(
          const ValueKey<String>('layers-opacity-slider'),
        );
        final Finder transformSlider = find.byKey(
          const ValueKey<String>('transform-opacity-slider'),
        );

        // Start drag in LayerTreePanel (acquires owner 'layers:opacity')
        final TestGesture g1 = await tester.startGesture(
          tester.getCenter(layersSlider),
        );
        await tester.pump();
        await g1.moveBy(const Offset(-40, 0));
        await tester.pump();
        expect(
          ws.editorController.activeGestureOwner,
          equals('layers:opacity'),
        );

        // Simultaneously attempt a second transaction from TransformSection -> rejected!
        final bool secondAccepted = await ws.editorController
            .beginOpacityGesture('Conflict', owner: 'transform:opacity');
        expect(secondAccepted, isFalse);
        expect(
          ws.editorController.activeGestureOwner,
          equals('layers:opacity'),
        );

        // Even starting a second pointer on transformSlider cannot hijack ownership
        final TestGesture g2 = await tester.startGesture(
          tester.getCenter(transformSlider),
        );
        await tester.pump();
        await g2.moveBy(const Offset(30, 0));
        await tester.pump();
        expect(
          ws.editorController.activeGestureOwner,
          equals('layers:opacity'),
        );

        await g2.up();
        await g1.up();
        await tester.pumpAndSettle();
        await ws.editorController.flushPendingOperations();

        expect(ws.editorController.isGestureActive, isFalse);
        expect(ws.editorController.undoCount, equals(1));
      },
    );

    testWidgets(
      '23. Disposing widget and controller during active slider gesture cancels cleanly without stuck session',
      (WidgetTester tester) async {
        final _TestWorkspace ws = await _TestWorkspace.sample();
        final String targetId = ws.editorController.activeNodes.last.id;
        ws.selectionModel.selectSingle(targetId);

        await tester.pumpWidget(
          _appShell(
            SizedBox(
              width: 300,
              height: 700,
              child: LayerTreePanel(controller: ws.editorController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Finder slider = find.byKey(
          const ValueKey<String>('layers-opacity-slider'),
        );
        final TestGesture drag = await tester.startGesture(
          tester.getCenter(slider),
        );
        await tester.pump();
        await drag.moveBy(const Offset(-45, 0));
        await tester.pump();
        expect(ws.editorController.isGestureActive, isTrue);

        // Unmount the panel mid-drag -> AppSlider.dispose triggers onChangeCancel cleanly
        await tester.pumpWidget(_appShell(const SizedBox.shrink()));
        await tester.pumpAndSettle();
        await drag.up();
        await ws.editorController.flushPendingOperations();

        expect(ws.editorController.isGestureActive, isFalse);
        expect(await ws.docSession.isGestureActive(), isFalse);
        expect(ws.editorController.undoCount, equals(0));

        // Now begin another gesture directly and dispose controller mid-gesture
        await ws.editorController.beginOpacityGesture(
          'Dispose Test',
          owner: 'test',
        );
        expect(await ws.docSession.isGestureActive(), isTrue);
        ws.editorController.dispose();
        await tester.pumpAndSettle();

        // Rust/Fake document session must not be left with a dangling active gesture!
        expect(await ws.docSession.isGestureActive(), isFalse);

        ws.interactionController.dispose();
        await ws.docSession.close();
        await ws.renderSession.close();
        await ws.gateway.dispose();
      },
    );
  });

  test('24. TextNodeSnapshot.copyWith sentinel distinguishes omitted, value, and explicit null fontAssetId', () {
    const TextNodeSnapshot initial = TextNodeSnapshot(
      text: 'Hello',
      fontFamily: 'CustomFont',
      fontSize: 32,
      fontWeight: 400,
      color: ColorRgbaSnapshot.black,
      alignment: TextAlignmentEnum.left,
      letterSpacing: 0,
      lineHeight: 1.2,
      fontAssetId: 'asset-font-1',
    );

    // Omitted preserves existing value
    expect(initial.copyWith(fontSize: 48).fontAssetId, equals('asset-font-1'));
    // Non-null updates value
    expect(
      initial.copyWith(fontAssetId: 'asset-font-2').fontAssetId,
      equals('asset-font-2'),
    );
    // Explicit null clears value
    expect(
      initial.copyWith(fontFamily: 'Noto Sans', fontAssetId: null).fontAssetId,
      isNull,
    );
  });
}
