import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/canvas/canvas_viewport.dart';
import 'package:kadra_app/src/canvas/controller/canvas_editor_controller.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

String _singlePageProjectJson() => jsonEncode(<String, dynamic>{
  'id': 'proj-legacy-1',
  'schema_version': 1,
  'title': 'Legacy Single Page',
  'settings': <String, dynamic>{
    'width': 1080,
    'height': 1080,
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
  'created_at_ms': 1000,
  'updated_at_ms': 1000,
  'assets': <dynamic>[],
  'scenes': <dynamic>[
    <String, dynamic>{
      'id': 'scene-page-1',
      'name': 'Page 1',
      'duration': 5000000,
      'tracks': <dynamic>[],
      'nodes': <dynamic>[],
    },
  ],
});

void main() {
  group('CanvasEditorController Multi-Page Operations & Active Scene', () {
    test('switching active scene does not enter Undo and routes add/delete to active page', () async {
      final FakeEngineGateway engine = FakeEngineGateway();
      final String json = _singlePageProjectJson();
      final EngineDocumentSession docSession = await engine.openDocument(
        json: json,
      );
      final EngineRenderSession renderSession = await engine
          .openSessionFromJson(projectJson: json, width: 1080, height: 1080);

      final CanvasEditorController ctrl = CanvasEditorController(
        documentSession: docSession,
        renderSession: renderSession,
      );
      await ctrl.initialize();

      // Legacy single-page document opens intact
      expect(ctrl.scenes, hasLength(1));
      expect(ctrl.activeSceneId, 'scene-page-1');
      expect(ctrl.activeSceneIndex, 0);

      // Cannot delete last page
      expect(await ctrl.removeScene('scene-page-1'), isFalse);
      expect(ctrl.scenes, hasLength(1));
      expect(ctrl.undoCount, 0);

      // Add Page 2 (1 Undo) -> becomes active
      final String? page2Id = await ctrl.addScene(name: 'Page 2');
      expect(page2Id, isNotNull);
      expect(ctrl.scenes, hasLength(2));
      expect(ctrl.activeSceneId, page2Id);
      expect(ctrl.undoCount, 1);

      // Add rectangle -> added on Page 2, NOT Page 1 (1 Undo)
      final String? rectOnPage2 = await ctrl.addRectangle();
      expect(rectOnPage2, isNotNull);
      expect(ctrl.scenes[0].nodes, isEmpty);
      expect(ctrl.scenes[1].nodes, hasLength(1));
      expect(ctrl.undoCount, 2);

      // Switch back to Page 1 -> MUST NOT record Undo or bump documentRevision
      final int revBeforeSwitch = ctrl.documentRevision;
      final int undoBeforeSwitch = ctrl.undoCount;
      ctrl.setActiveScene('scene-page-1');
      expect(ctrl.activeSceneId, 'scene-page-1');
      expect(ctrl.undoCount, undoBeforeSwitch);
      expect(ctrl.documentRevision, revBeforeSwitch);

      // Duplicate Page 2 -> new NodeIds, 1 Undo
      final String? page3Id = await ctrl.duplicateScene(
        page2Id!,
        newName: 'Page 2 Copy',
      );
      expect(page3Id, isNotNull);
      expect(ctrl.scenes, hasLength(3));
      expect(ctrl.activeSceneId, page3Id);
      expect(ctrl.activeNodes, hasLength(1));
      expect(ctrl.activeNodes.first.id, isNot(rectOnPage2));
      expect(ctrl.undoCount, 3);

      // Reorder Page 3 to index 0 (1 Undo)
      expect(await ctrl.reorderScene(page3Id!, 0), isTrue);
      expect(ctrl.scenes.first.id, page3Id);
      expect(ctrl.undoCount, 4);

      // Undo reorder -> restores order
      expect(await ctrl.undo(), isTrue);
      expect(ctrl.scenes.last.id, page3Id);

      ctrl.dispose();
      await docSession.close();
      await renderSession.close();
      await engine.dispose();
    });

    testWidgets(
      'CanvasViewport updates active scene render and bounds when activeScene changes',
      (WidgetTester tester) async {
        final FakeEngineGateway engine = FakeEngineGateway();
        final String json = _singlePageProjectJson();
        final EngineDocumentSession docSession = await engine.openDocument(
          json: json,
        );
        final EngineRenderSession renderSession = await engine
            .openSessionFromJson(projectJson: json, width: 1080, height: 1080);

        final CanvasEditorController ctrl = CanvasEditorController(
          documentSession: docSession,
          renderSession: renderSession,
        );
        await ctrl.initialize();

        final String? page2Id = await ctrl.addScene(name: 'Page 2');
        await ctrl.addRectangle();
        ctrl.setActiveScene('scene-page-1');

        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xFF7A5CFA),
            home: AppThemeScope(
              data: AppThemeData.dark(),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: ListenableBuilder(
                  listenable: ctrl,
                  builder: (BuildContext context, _) => CanvasViewport(
                    session: renderSession,
                    documentSession: docSession,
                    editorController: ctrl,
                    sceneId: ctrl.activeSceneId,
                  ),
                ),
              ),
            ),
            pageRouteBuilder:
                <T>(RouteSettings settings, WidgetBuilder builder) =>
                    PageRouteBuilder<T>(
                      settings: settings,
                      pageBuilder: (BuildContext context, _, _) =>
                          builder(context),
                    ),
          ),
        );
        await tester.pumpAndSettle();

        // Initially on Page 1 (empty)
        expect(
          await renderSession.getNodeBounds(sceneId: ctrl.activeSceneId),
          isEmpty,
        );

        // Switch to Page 2 (without Undo!) -> CanvasViewport re-renders & updates sceneId
        final int undoBefore = ctrl.undoCount;
        ctrl.setActiveScene(page2Id!);
        await tester.pumpAndSettle();
        expect(ctrl.undoCount, undoBefore);
        expect(
          await renderSession.getNodeBounds(sceneId: ctrl.activeSceneId),
          hasLength(1),
        );

        ctrl.dispose();
        await docSession.close();
        await renderSession.close();
        await engine.dispose();
      },
    );
  });
}
