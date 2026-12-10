import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import 'package:kadra_app/src/canvas/canvas_viewport_controller.dart';
import 'package:kadra_app/src/canvas/controller/canvas_editor_controller.dart';
import 'package:kadra_app/src/canvas/models/canvas_document_models.dart';
import 'package:kadra_app/src/canvas/panels/layer_row_item.dart';
import 'package:kadra_app/src/canvas/panels/layer_tree_panel.dart';
import 'package:kadra_app/src/canvas/selection/canvas_selection_model.dart';

void main() {
  group('LayerTreePanel & Layer Stack Integration Tests (P4-05)', () {
    late FakeEngineGateway fakeEngine;
    late EngineDocumentSession docSession;
    late EngineRenderSession renderSession;
    late CanvasSelectionModel selectionModel;
    late CanvasViewportController viewportController;
    late CanvasEditorController controller;

    setUp(() async {
      fakeEngine = FakeEngineGateway();
      docSession = await fakeEngine.createSampleDocument(
        id: 'test_proj',
        title: 'Layer Stack Test Project',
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
              width: 280,
              height: 700,
              child: LayerTreePanel(controller: controller, onClose: onClose),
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
      '1. Displays layer rows in reverse visual stacking order (top-most layer on top)',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        expect(find.byType(LayerTreePanel), findsOneWidget);
        expect(find.byType(LayerRowItem), findsWidgets);

        final List<NodeSnapshot> activeNodes = controller.activeNodes;
        expect(activeNodes.isNotEmpty, isTrue);

        // Visual top layer is the last node in scene.nodes
        final String topVisualNodeName = activeNodes.last.name;
        final String bottomVisualNodeName = activeNodes.first.name;

        // Verify both are present in the widget tree
        expect(find.text(topVisualNodeName), findsOneWidget);
        expect(find.text(bottomVisualNodeName), findsOneWidget);

        // In visual order, topVisualNodeName appears above bottomVisualNodeName
        final Offset topPos = tester.getTopLeft(find.text(topVisualNodeName));
        final Offset bottomPos = tester.getTopLeft(
          find.text(bottomVisualNodeName),
        );
        expect(topPos.dy, lessThan(bottomPos.dy));
      },
    );

    testWidgets(
      '2. Tapping a layer row selects it and synchronizes with CanvasSelectionModel',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final NodeSnapshot targetNode = controller.activeNodes.last;

        // Initially nothing is selected
        expect(selectionModel.hasSelection, isFalse);

        // Tap on target layer name
        await tester.tap(find.text(targetNode.name));
        await tester.pumpAndSettle();

        // Selection model now contains targetNode
        expect(selectionModel.isSelected(targetNode.id), isTrue);
        expect(selectionModel.primarySelection, equals(targetNode.id));

        // Row item is updated to selected state
        final LayerRowItem rowItem = tester.widget<LayerRowItem>(
          find.byWidgetPredicate(
            (Widget w) => w is LayerRowItem && w.node.id == targetNode.id,
          ),
        );
        expect(rowItem.isSelected, isTrue);
      },
    );

    testWidgets(
      '3. External canvas selection highlights layer row automatically',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final NodeSnapshot targetNode = controller.activeNodes.first;

        // Select externally through selection model
        selectionModel.selectSingle(targetNode.id);
        await tester.pumpAndSettle();

        final LayerRowItem rowItem = tester.widget<LayerRowItem>(
          find.byWidgetPredicate(
            (Widget w) => w is LayerRowItem && w.node.id == targetNode.id,
          ),
        );
        expect(rowItem.isSelected, isTrue);
      },
    );

    testWidgets(
      '4. Toggling visibility dispatches UpdateVisibilityOp and supports Undo/Redo',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final NodeSnapshot targetNode = controller.activeNodes.last;
        expect(targetNode.isVisible, isTrue);

        // Tap visibility button on the target layer
        await tester.tap(
          find.bySemanticsLabel('Hide layer ${targetNode.name}'),
        );
        await tester.pumpAndSettle();

        // Node is now hidden in controller
        final NodeSnapshot? updatedNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(updatedNode?.isVisible, isFalse);
        expect(controller.canUndo, isTrue);

        // Undo visibility change
        await controller.undo();
        await tester.pumpAndSettle();

        final NodeSnapshot? revertedNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(revertedNode?.isVisible, isTrue);

        // Redo visibility change
        await controller.redo();
        await tester.pumpAndSettle();

        final NodeSnapshot? redoneNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(redoneNode?.isVisible, isFalse);
      },
    );

    testWidgets(
      '5. Toggling lock dispatches UpdateLockOp and updates state correctly',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final NodeSnapshot targetNode = controller.activeNodes.last;
        expect(targetNode.isLocked, isFalse);

        // Tap lock button on target layer
        await tester.tap(
          find.bySemanticsLabel('Lock layer ${targetNode.name}'),
        );
        await tester.pumpAndSettle();

        final NodeSnapshot? lockedNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(lockedNode?.isLocked, isTrue);

        // Unlock
        await tester.tap(
          find.bySemanticsLabel('Unlock layer ${targetNode.name}'),
        );
        await tester.pumpAndSettle();

        final NodeSnapshot? unlockedNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(unlockedNode?.isLocked, isFalse);
      },
    );

    testWidgets(
      '6. Reordering layers mutates scene order and records single undo entry',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final List<NodeSnapshot> initialNodes = List<NodeSnapshot>.from(
          controller.activeNodes,
        );
        final String topNodeId = initialNodes.last.id;

        // Reorder top node to index 0 (deepest background)
        final bool success = await controller.reorderNode(
          topNodeId,
          initialNodes.length - 1,
          0,
        );
        expect(success, isTrue);
        await tester.pumpAndSettle();

        final List<NodeSnapshot> reorderedNodes = controller.activeNodes;
        expect(reorderedNodes.first.id, equals(topNodeId));

        // Exactly one undo entry exists for this reorder
        expect(controller.canUndo, isTrue);

        // Undo restores original order
        await controller.undo();
        await tester.pumpAndSettle();

        final List<NodeSnapshot> restoredNodes = controller.activeNodes;
        expect(restoredNodes.last.id, equals(topNodeId));
      },
    );

    testWidgets(
      '7. Quick opacity slider commits single undo entry per continuous gesture',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final NodeSnapshot targetNode = controller.activeNodes.last;
        selectionModel.selectSingle(targetNode.id);
        await tester.pumpAndSettle();

        // Opacity slider is visible for selected layer
        expect(find.byType(AppSlider), findsOneWidget);

        // Simulate continuous gesture: begin -> update -> update -> commit
        await controller.beginOpacityGesture('Adjust Opacity');
        await controller.updateOpacityGesture(targetNode.id, 0.75);
        await controller.updateOpacityGesture(targetNode.id, 0.50);
        await controller.commitGesture();
        await tester.pumpAndSettle();

        final NodeSnapshot? updatedNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(updatedNode?.opacity, closeTo(0.50, 0.01));

        // Single undo entry restores original opacity
        expect(controller.canUndo, isTrue);
        await controller.undo();
        await tester.pumpAndSettle();

        final NodeSnapshot? restoredNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(restoredNode?.opacity, equals(targetNode.opacity));
      },
    );

    testWidgets(
      '8. Blend mode popover displays options and updates layer blend mode',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildTestHarness());
        await tester.pumpAndSettle();

        final NodeSnapshot targetNode = controller.activeNodes.last;
        selectionModel.selectSingle(targetNode.id);
        await tester.pumpAndSettle();

        expect(find.text('Blend Mode'), findsOneWidget);

        // Update blend mode to multiply
        final bool success = await controller.updateBlendMode(
          targetNode.id,
          BlendModeEnum.multiply,
        );
        expect(success, isTrue);
        await tester.pumpAndSettle();

        final NodeSnapshot? updatedNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(updatedNode?.blendMode, equals(BlendModeEnum.multiply));

        // Undo restores normal
        await controller.undo();
        await tester.pumpAndSettle();

        final NodeSnapshot? restoredNode = controller.document?.findNode(
          targetNode.id,
        );
        expect(restoredNode?.blendMode, equals(BlendModeEnum.normal));
      },
    );

    testWidgets('9. Panel close button triggers onClose callback', (
      WidgetTester tester,
    ) async {
      bool closed = false;
      await tester.pumpWidget(buildTestHarness(onClose: () => closed = true));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Close layers panel'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close layers panel'));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
    });
  });
}
