import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import 'package:kadra_app/src/canvas/canvas_viewport_controller.dart';
import 'package:kadra_app/src/canvas/controller/canvas_editor_controller.dart';
import 'package:kadra_app/src/canvas/inspector/alignment_section.dart';
import 'package:kadra_app/src/canvas/inspector/canvas_properties_section.dart';
import 'package:kadra_app/src/canvas/inspector/context_inspector.dart';
import 'package:kadra_app/src/canvas/inspector/shape_inspector_section.dart';
import 'package:kadra_app/src/canvas/inspector/transform_section.dart';
import 'package:kadra_app/src/canvas/inspector/typography_inspector_section.dart';
import 'package:kadra_app/src/canvas/models/canvas_document_models.dart';
import 'package:kadra_app/src/canvas/selection/canvas_selection_model.dart';

void main() {
  group('ContextInspector & Property Editing Integration Tests (P4-05)', () {
    late FakeEngineGateway fakeEngine;
    late EngineDocumentSession docSession;
    late EngineRenderSession renderSession;
    late CanvasSelectionModel selectionModel;
    late CanvasViewportController viewportController;
    late CanvasEditorController controller;

    setUp(() async {
      fakeEngine = FakeEngineGateway();
      docSession = await fakeEngine.createSampleDocument(
        id: 'inspector_proj',
        title: 'Inspector Test Project',
      );
      renderSession = await fakeEngine.openSessionFromJson(
        projectJson: await docSession.getJson(),
        width: 1080,
        height: 1080,
      );
      selectionModel = CanvasSelectionModel();
      viewportController = CanvasViewportController();
      controller = CanvasEditorController(
        documentSession: docSession,
        renderSession: renderSession,
        selectionModel: selectionModel,
        viewportController: viewportController,
      );
      await controller.initialize();
    });

    tearDown(() async {
      controller.dispose();
      docSession.close();
      renderSession.close();
      await fakeEngine.dispose();
    });

    Widget buildTestHarness({VoidCallback? onClose}) {
      return WidgetsApp(
        color: const Color(0xFF7A5CFA),
        home: AppThemeScope(
          data: AppThemeData.light(),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              width: 320,
              height: 800,
              child: ContextInspector(controller: controller, onClose: onClose),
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

    testWidgets(
      '1. Empty selection renders CanvasPropertiesSection with artboard metadata',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        expect(find.byType(ContextInspector), findsOneWidget);
        expect(find.byType(CanvasPropertiesSection), findsOneWidget);
        expect(find.text('Artboard Properties'), findsOneWidget);
        expect(find.text('1080 × 1080'), findsOneWidget);
        expect(find.text('Background'), findsOneWidget);
      },
    );

    testWidgets(
      '2. Selecting a ShapeNode mounts TransformSection, AlignmentSection, and ShapeInspectorSection',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        // Find a shape node in the active scene
        final NodeSnapshot shapeNode = controller.activeNodes.firstWhere(
          (NodeSnapshot n) => n.kind is ShapeNodeSnapshot,
        );

        selectionModel.selectSingle(shapeNode.id);
        await tester.pumpAndSettle();

        expect(find.byType(TransformSection), findsOneWidget);
        expect(find.byType(AlignmentSection), findsOneWidget);
        expect(find.byType(ShapeInspectorSection), findsOneWidget);
        expect(find.text('Shape Appearance'), findsOneWidget);
        expect(find.text('Fill'), findsOneWidget);
        expect(find.text('Stroke'), findsOneWidget);
      },
    );

    testWidgets(
      '3. Updating shape fill and stroke dispatches UpdateShapeStyleOp',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final NodeSnapshot shapeNode = controller.activeNodes.firstWhere(
          (NodeSnapshot n) => n.kind is ShapeNodeSnapshot,
        );
        selectionModel.selectSingle(shapeNode.id);
        await tester.pumpAndSettle();

        final ShapeNodeSnapshot originalShape =
            shapeNode.kind as ShapeNodeSnapshot;

        // Update stroke to true with custom width and color
        final ShapeNodeSnapshot updatedShape = originalShape.copyWith(
          hasStroke: true,
          strokeWidth: 4.5,
          strokeColor: const ColorRgbaSnapshot(r: 239, g: 68, b: 68),
        );

        final bool success = await controller.updateShapeStyle(
          shapeNode.id,
          updatedShape,
        );
        expect(success, isTrue);
        await tester.pumpAndSettle();

        final NodeSnapshot? reloadedNode = controller.document?.findNode(
          shapeNode.id,
        );
        final ShapeNodeSnapshot? reloadedShape =
            reloadedNode?.kind as ShapeNodeSnapshot?;
        expect(reloadedShape?.hasStroke, isTrue);
        expect(reloadedShape?.strokeWidth, equals(4.5));
        expect(reloadedShape?.strokeColor.r, equals(239));

        // Undo restores original shape
        await controller.undo();
        await tester.pumpAndSettle();

        final NodeSnapshot? undoneNode = controller.document?.findNode(
          shapeNode.id,
        );
        final ShapeNodeSnapshot? undoneShape =
            undoneNode?.kind as ShapeNodeSnapshot?;
        expect(undoneShape?.hasStroke, equals(originalShape.hasStroke));
      },
    );

    testWidgets(
      '4. Selecting a TextNode mounts TypographyInspectorSection with typography controls',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final NodeSnapshot textNode = controller.activeNodes.firstWhere(
          (NodeSnapshot n) => n.kind is TextNodeSnapshot,
        );
        selectionModel.selectSingle(textNode.id);
        await tester.pumpAndSettle();

        expect(find.byType(TransformSection), findsOneWidget);
        expect(find.byType(AlignmentSection), findsOneWidget);
        expect(find.byType(TypographyInspectorSection), findsOneWidget);
        expect(find.text('Typography'), findsOneWidget);
        expect(find.text('Font Family'), findsOneWidget);
        expect(find.text('Size'), findsOneWidget);
        expect(find.text('Weight'), findsOneWidget);
        expect(find.text('Alignment'), findsWidgets);
        expect(find.text('Line Height'), findsOneWidget);
        expect(find.text('Letter Spacing'), findsOneWidget);
      },
    );

    testWidgets('5. Updating text typography dispatches UpdateTextStyleOp', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildTestHarness());
      await tester.pumpAndSettle();

      final NodeSnapshot textNode = controller.activeNodes.firstWhere(
        (NodeSnapshot n) => n.kind is TextNodeSnapshot,
      );
      selectionModel.selectSingle(textNode.id);
      await tester.pumpAndSettle();

      final TextNodeSnapshot originalText = textNode.kind as TextNodeSnapshot;

      // Update font size, alignment, and letter spacing
      final TextNodeSnapshot updatedText = originalText.copyWith(
        fontSize: 64.0,
        alignment: TextAlignmentEnum.center,
        letterSpacing: 2.0,
      );

      final bool success = await controller.updateTextStyle(
        textNode.id,
        updatedText,
      );
      expect(success, isTrue);
      await tester.pumpAndSettle();

      final NodeSnapshot? reloadedNode = controller.document?.findNode(
        textNode.id,
      );
      final TextNodeSnapshot? reloadedText =
          reloadedNode?.kind as TextNodeSnapshot?;
      expect(reloadedText?.fontSize, equals(64.0));
      expect(reloadedText?.alignment, equals(TextAlignmentEnum.center));
      expect(reloadedText?.letterSpacing, equals(2.0));

      // Undo restores original styling
      await controller.undo();
      await tester.pumpAndSettle();

      final NodeSnapshot? undoneNode = controller.document?.findNode(
        textNode.id,
      );
      final TextNodeSnapshot? undoneText =
          undoneNode?.kind as TextNodeSnapshot?;
      expect(undoneText?.fontSize, equals(originalText.fontSize));
      expect(undoneText?.alignment, equals(originalText.alignment));
    });

    testWidgets(
      '6. Multiple object selection displays AlignmentSection with canvas vs selection mode',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final List<NodeSnapshot> nodes = controller.activeNodes;
        expect(nodes.length, greaterThanOrEqualTo(2));

        selectionModel.selectSingle(nodes[0].id);
        selectionModel.toggleSelection(nodes[1].id);
        await tester.pumpAndSettle();

        expect(find.byType(AlignmentSection), findsOneWidget);
        expect(find.text('Multiple Selection'), findsOneWidget);
        expect(find.text('Selection'), findsOneWidget);
        expect(find.text('Canvas'), findsOneWidget);

        // Aligning left relative to canvas
        await tester.tap(find.text('Canvas'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Align Left'));
        await tester.pumpAndSettle();

        expect(controller.canUndo, isTrue);
      },
    );

    testWidgets(
      '7. Updating transform fields modifies node transform and updates viewport',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final NodeSnapshot targetNode = controller.activeNodes.first;
        selectionModel.selectSingle(targetNode.id);
        await tester.pumpAndSettle();

        final bool success = await controller.updateTransform(
          targetNode.id,
          posX: 120.0,
          posY: 240.0,
          width: 500.0,
          height: 350.0,
          rotationDeg: 45.0,
        );
        expect(success, isTrue);
        await tester.pumpAndSettle();

        final NodeSnapshot? reloadedNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(reloadedNode?.transform.posX, equals(120.0));
        expect(reloadedNode?.transform.posY, equals(240.0));
        expect(reloadedNode?.transform.width, equals(500.0));
        expect(reloadedNode?.transform.height, equals(350.0));
        expect(reloadedNode?.transform.rotationDeg, equals(45.0));

        // Undo restores initial position
        await controller.undo();
        await tester.pumpAndSettle();

        final NodeSnapshot? undoneNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(undoneNode?.transform.posX, equals(targetNode.transform.posX));
      },
    );

    testWidgets('8. ContextInspector close button triggers onClose callback', (
      WidgetTester tester,
    ) async {
      bool closed = false;
      await tester.pumpWidget(buildTestHarness(onClose: () => closed = true));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Close Inspector'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close Inspector'));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
    });
  });
}
