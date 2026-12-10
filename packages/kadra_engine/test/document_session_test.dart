import 'dart:convert';

import 'package:kadra_engine/kadra_engine.dart';
import 'package:test/test.dart';

void main() {
  group('DocumentGateway & DocumentSession (Native Rust FFI Integration)', () {
    late NativeEngineGateway gateway;

    setUpAll(() async {
      gateway = await NativeEngineGateway.create();
    });

    test(
      '1. Create document through Dart -> Rust and verify metadata',
      () async {
        final EngineDocumentSession session = await gateway.createDocument(
          id: 'proj-native-1',
          title: 'Native FFI Design',
          width: 1920,
          height: 1080,
        );

        expect(session.id, 'proj-native-1');
        expect(session.isClosed, isFalse);

        final String json = await session.getJson();
        expect(json, contains('Native FFI Design'));
        expect(json, contains('1920'));
        expect(json, contains('1080'));

        await session.close();
        expect(session.isClosed, isTrue);
      },
    );

    test('2. Get JSON snapshot and verify schema structure', () async {
      final EngineDocumentSession session = await gateway.createSampleDocument(
        id: 'proj-sample-1',
        title: 'Sample Design',
      );

      final String json = await session.getJson();
      final dynamic decoded = jsonDecode(json);
      expect(decoded, isA<Map<String, dynamic>>());
      final Map<String, dynamic> map = decoded as Map<String, dynamic>;
      expect(map['title'], 'Sample Design');
      expect(map['scenes'], isA<List<dynamic>>());
      expect((map['scenes'] as List<dynamic>).length, 1);

      await session.close();
    });

    test('3. Add node to document and verify in snapshot', () async {
      final EngineDocumentSession session = await gateway.createSampleDocument(
        id: 'proj-add-node',
        title: 'Add Node Test',
      );

      final Map<String, dynamic> newNode = <String, dynamic>{
        'id': 'node-star-1',
        'name': 'Accent Star',
        'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
        'track_id': null,
        'parent_id': null,
        'transform': <String, dynamic>{
          'position': <String, dynamic>{
            'type': 'static',
            'value': <String, dynamic>{'x': 200.0, 'y': 200.0},
          },
          'size': <String, dynamic>{'width': 100.0, 'height': 100.0},
          'scale': <String, dynamic>{
            'type': 'static',
            'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
          },
          'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
          'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
        },
        'opacity': <String, dynamic>{'type': 'static', 'value': 1.0},
        'blend_mode': 'normal',
        'is_visible': true,
        'is_locked': false,
        'z_index': 10,
        'kind': <String, dynamic>{
          'kind': 'shape',
          'data': <String, dynamic>{
            'shape_type': <String, dynamic>{
              'kind': 'star',
              'points': 5,
              'inner_radius_ratio': 0.5,
            },
            'fill': <String, dynamic>{
              'type': 'solid',
              'color': <String, dynamic>{'r': 255, 'g': 215, 'b': 0, 'a': 255},
            },
            'stroke': null,
          },
        },
      };

      await session.applyDocumentOp(
        DocumentOp.addNode(sceneId: 'scene-page-1', node: newNode),
      );

      final String updatedJson = await session.getJson();
      expect(updatedJson, contains('node-star-1'));
      expect(updatedJson, contains('Accent Star'));

      await session.close();
    });

    test('4. Update transform on existing node', () async {
      final EngineDocumentSession session = await gateway.createSampleDocument(
        id: 'proj-transform',
        title: 'Transform Test',
      );

      final Map<String, dynamic> oldTransform = <String, dynamic>{
        'position': <String, dynamic>{
          'type': 'static',
          'value': <String, dynamic>{'x': 540.0, 'y': 540.0},
        },
        'size': <String, dynamic>{'width': 880.0, 'height': 880.0},
        'scale': <String, dynamic>{
          'type': 'static',
          'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
        },
        'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
        'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
      };

      final Map<String, dynamic> newTransform = <String, dynamic>{
        'position': <String, dynamic>{
          'type': 'static',
          'value': <String, dynamic>{'x': 600.0, 'y': 620.0},
        },
        'size': <String, dynamic>{'width': 880.0, 'height': 880.0},
        'scale': <String, dynamic>{
          'type': 'static',
          'value': <String, dynamic>{'x': 1.2, 'y': 1.2},
        },
        'rotation_deg': <String, dynamic>{'type': 'static', 'value': 45.0},
        'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
      };

      await session.applyDocumentOp(
        DocumentOp.updateTransform(
          sceneId: 'scene-page-1',
          nodeId: 'node-card-bg',
          newTransform: newTransform,
          oldTransform: oldTransform,
        ),
      );

      final String json = await session.getJson();
      expect(json, contains('600.0'));
      expect(json, contains('620.0'));

      await session.close();
    });

    test('5. Undo restores prior document state', () async {
      final EngineDocumentSession session = await gateway.createSampleDocument(
        id: 'proj-undo',
        title: 'Undo Test',
      );

      expect(await session.canUndo(), isFalse);

      await session.applyDocumentOp(
        const DocumentOp.renameScene(
          sceneId: 'scene-page-1',
          newName: 'Custom Title',
          oldName: 'Page 1',
        ),
      );

      expect(await session.canUndo(), isTrue);
      expect(await session.getJson(), contains('Custom Title'));

      await session.undo();

      expect(await session.canUndo(), isFalse);
      expect(await session.getJson(), contains('Page 1'));
      expect(await session.getJson(), isNot(contains('Custom Title')));

      await session.close();
    });

    test('6. Redo reapplies undone operation', () async {
      final EngineDocumentSession session = await gateway.createSampleDocument(
        id: 'proj-redo',
        title: 'Redo Test',
      );

      await session.applyDocumentOp(
        const DocumentOp.renameScene(
          sceneId: 'scene-page-1',
          newName: 'Redo Target',
          oldName: 'Page 1',
        ),
      );

      await session.undo();
      expect(await session.canRedo(), isTrue);
      expect(await session.redoCount(), 1);

      await session.redo();
      expect(await session.canRedo(), isFalse);
      expect(await session.redoCount(), 0);
      expect(await session.getJson(), contains('Redo Target'));

      await session.close();
    });

    test(
      '7. canUndo and canRedo accurately reflect history stack state',
      () async {
        final EngineDocumentSession session = await gateway
            .createSampleDocument(id: 'proj-flags', title: 'Flags Test');

        expect(await session.canUndo(), isFalse);
        expect(await session.canRedo(), isFalse);
        expect(await session.undoCount(), 0);
        expect(await session.redoCount(), 0);

        await session.applyDocumentOp(
          const DocumentOp.renameScene(
            sceneId: 'scene-page-1',
            newName: 'Step 1',
            oldName: 'Page 1',
          ),
        );
        expect(await session.canUndo(), isTrue);
        expect(await session.canRedo(), isFalse);
        expect(await session.undoCount(), 1);

        await session.undo();
        expect(await session.canUndo(), isFalse);
        expect(await session.canRedo(), isTrue);
        expect(await session.redoCount(), 1);

        await session.close();
      },
    );

    test('8. Isolation between two distinct sessions', () async {
      final EngineDocumentSession s1 = await gateway.createSampleDocument(
        id: 'session-alpha',
        title: 'Alpha',
      );
      final EngineDocumentSession s2 = await gateway.createSampleDocument(
        id: 'session-beta',
        title: 'Beta',
      );

      await s1.applyDocumentOp(
        const DocumentOp.renameScene(
          sceneId: 'scene-page-1',
          newName: 'Alpha Specific Name',
          oldName: 'Page 1',
        ),
      );

      expect(await s1.getJson(), contains('Alpha Specific Name'));
      expect(await s2.getJson(), isNot(contains('Alpha Specific Name')));
      expect(await s2.getJson(), contains('Page 1'));

      expect(await s1.canUndo(), isTrue);
      expect(await s2.canUndo(), isFalse);

      await s1.close();
      await s2.close();
    });

    test('9. Error does not corrupt document or history', () async {
      final EngineDocumentSession session = await gateway.createSampleDocument(
        id: 'proj-err',
        title: 'Error Safety Test',
      );

      final String beforeJson = await session.getJson();

      // Attempt invalid operation with nonexistent scene
      expect(
        () => session.applyDocumentOp(
          const DocumentOp.renameScene(
            sceneId: 'nonexistent-scene',
            newName: 'Never Applied',
            oldName: 'Old',
          ),
        ),
        throwsA(anything),
      );

      final String afterJson = await session.getJson();
      expect(afterJson, beforeJson);
      expect(await session.canUndo(), isFalse);

      await session.close();
    });

    test('10. Closed session rejects operations with StateError', () async {
      final EngineDocumentSession session = await gateway.createSampleDocument(
        id: 'proj-closed',
        title: 'Closed Test',
      );

      await session.close();
      expect(session.isClosed, isTrue);

      expect(session.getJson, throwsStateError);
      expect(session.undo, throwsStateError);
      expect(session.redo, throwsStateError);
      expect(session.canUndo, throwsStateError);
      expect(session.canRedo, throwsStateError);
      expect(
        () => session.applyDocumentOp(
          const DocumentOp.renameScene(
            sceneId: 'scene-page-1',
            newName: 'After Close',
          ),
        ),
        throwsStateError,
      );
    });

    test('11. Continuous gesture coalescing into single undo step', () async {
      final EngineDocumentSession session = await gateway.createSampleDocument(
        id: 'proj-gesture',
        title: 'Gesture Test',
      );

      expect(await session.isGestureActive(), isFalse);
      await session.beginGesture('Pointer Drag');
      expect(await session.isGestureActive(), isTrue);

      // Simulate 5 rapid pointer move updates
      for (int i = 1; i <= 5; i++) {
        final Map<String, dynamic> newTransform = <String, dynamic>{
          'position': <String, dynamic>{
            'type': 'static',
            'value': <String, dynamic>{
              'x': 540.0 + i * 10,
              'y': 540.0 + i * 10,
            },
          },
          'size': <String, dynamic>{'width': 880.0, 'height': 880.0},
          'scale': <String, dynamic>{
            'type': 'static',
            'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
          },
          'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
          'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
        };

        final Map<String, dynamic> oldTransform = <String, dynamic>{
          'position': <String, dynamic>{
            'type': 'static',
            'value': <String, dynamic>{'x': 540.0, 'y': 540.0},
          },
          'size': <String, dynamic>{'width': 880.0, 'height': 880.0},
          'scale': <String, dynamic>{
            'type': 'static',
            'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
          },
          'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
          'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
        };

        await session.updateGestureOp(
          DocumentOp.updateTransform(
            sceneId: 'scene-page-1',
            nodeId: 'node-card-bg',
            newTransform: newTransform,
            oldTransform: oldTransform,
          ),
        );
      }

      // Commit gesture: coalesces all 5 updates into 1 undo step
      final bool committed = await session.commitGesture();
      expect(committed, isTrue);
      expect(await session.isGestureActive(), isFalse);
      expect(await session.undoCount(), 1);

      // Single undo reverts all 5 pointer updates back to original 540.0
      await session.undo();
      expect(await session.undoCount(), 0);
      final String json = await session.getJson();
      expect(json, contains('540.0'));

      await session.close();
    });

    test(
      '12. Cancel gesture reverts in-place updates without adding undo',
      () async {
        final EngineDocumentSession session = await gateway
            .createSampleDocument(
              id: 'proj-cancel-gesture',
              title: 'Cancel Gesture Test',
            );

        await session.beginGesture('Aborted Drag');
        await session.updateGestureOp(
          DocumentOp.updateTransform(
            sceneId: 'scene-page-1',
            nodeId: 'node-card-bg',
            newTransform: <String, dynamic>{
              'position': <String, dynamic>{
                'type': 'static',
                'value': <String, dynamic>{'x': 999.0, 'y': 999.0},
              },
              'size': <String, dynamic>{'width': 880.0, 'height': 880.0},
              'scale': <String, dynamic>{
                'type': 'static',
                'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
              },
              'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
              'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
            },
            oldTransform: <String, dynamic>{
              'position': <String, dynamic>{
                'type': 'static',
                'value': <String, dynamic>{'x': 540.0, 'y': 540.0},
              },
              'size': <String, dynamic>{'width': 880.0, 'height': 880.0},
              'scale': <String, dynamic>{
                'type': 'static',
                'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
              },
              'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
              'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
            },
          ),
        );

        await session.cancelGesture();
        expect(await session.isGestureActive(), isFalse);
        expect(await session.undoCount(), 0);

        final String json = await session.getJson();
        expect(json, contains('540.0'));
        expect(json, isNot(contains('999.0')));

        await session.close();
      },
    );

    test(
      '13. Gateway convenience methods delegate correctly to session',
      () async {
        final EngineDocumentSession session = await gateway
            .createSampleDocument(
              id: 'proj-delegation',
              title: 'Delegation Test',
            );

        await gateway.applyDocumentOp(
          session,
          const DocumentOp.renameScene(
            sceneId: 'scene-page-1',
            newName: 'Delegated Name',
            oldName: 'Page 1',
          ),
        );

        expect(await gateway.canUndo(session), isTrue);
        await gateway.undo(session);
        expect(await gateway.canUndo(session), isFalse);
        expect(await gateway.canRedo(session), isTrue);
        await gateway.redo(session);
        expect(await gateway.canRedo(session), isFalse);

        await gateway.closeDocument(session);
        expect(session.isClosed, isTrue);
      },
    );

    test('14. Apply UpdateVisibilityOp, UpdateLockOp, UpdateBlendModeOp, UpdateNodeNameOp, ReorderNodeOp', () async {
      final EngineDocumentSession session = await gateway.createSampleDocument(
        id: 'proj-layer-ops',
        title: 'Layer Ops Test',
      );

      // 1. Visibility toggle
      await session.applyDocumentOp(
        const DocumentOp.updateVisibility(
          sceneId: 'scene-page-1',
          nodeId: 'node-card-bg',
          isVisible: false,
        ),
      );
      String json = await session.getJson();
      expect(json, contains('"is_visible":false'));

      // 2. Lock toggle
      await session.applyDocumentOp(
        const DocumentOp.updateLock(
          sceneId: 'scene-page-1',
          nodeId: 'node-card-bg',
          isLocked: true,
        ),
      );
      json = await session.getJson();
      expect(json, contains('"is_locked":true'));

      // 3. Blend mode
      await session.applyDocumentOp(
        const DocumentOp.updateBlendMode(
          sceneId: 'scene-page-1',
          nodeId: 'node-card-bg',
          blendMode: 'multiply',
        ),
      );
      json = await session.getJson();
      expect(json, contains('"blend_mode":"multiply"'));

      // 4. Node name
      await session.applyDocumentOp(
        const DocumentOp.updateNodeName(
          sceneId: 'scene-page-1',
          nodeId: 'node-card-bg',
          newName: 'Updated Card Name',
        ),
      );
      json = await session.getJson();
      expect(json, contains('Updated Card Name'));

      // 5. Reorder node
      await session.applyDocumentOp(
        const DocumentOp.reorderNode(
          sceneId: 'scene-page-1',
          nodeId: 'node-card-bg',
          fromIndex: 0,
          toIndex: 1,
        ),
      );

      expect(await session.canUndo(), isTrue);
      expect(await session.undoCount(), 5);

      // Undo all 5
      for (int i = 0; i < 5; i++) {
        await session.undo();
      }
      expect(await session.canUndo(), isFalse);

      json = await session.getJson();
      expect(json, contains('"is_visible":true'));
      expect(json, contains('"is_locked":false'));
      expect(json, contains('"blend_mode":"normal"'));
      expect(json, contains('Background Card'));

      await session.close();
    });
  });

  group('FakeEngineGateway Document Session Support', () {
    test('supports full document session lifecycle in tests', () async {
      final FakeEngineGateway fake = FakeEngineGateway();
      final EngineDocumentSession session = await fake.createSampleDocument(
        id: 'fake-1',
        title: 'Fake Title',
      );

      expect(session.id, 'fake-1');
      expect(session.isClosed, isFalse);

      final String json = await session.getJson();
      expect(json, contains('Design with Kadra'));

      await session.applyDocumentOp(
        const DocumentOp.renameScene(
          sceneId: 'scene-page-1',
          newName: 'Renamed In Fake',
        ),
      );

      expect(await session.canUndo(), isTrue);
      expect(await session.getJson(), contains('Renamed In Fake'));

      await session.undo();
      expect(await session.canUndo(), isFalse);
      expect(await session.canRedo(), isTrue);

      await session.redo();
      expect(await session.canUndo(), isTrue);

      await session.close();
      expect(session.isClosed, isTrue);
      expect(session.getJson, throwsStateError);
    });
  });

  group('WebEngineGateway Platform Boundaries', () {
    test(
      'throws UnsupportedError indicating WebAssembly requirement',
      () async {
        final WebEngineGateway web = WebEngineGateway();

        expect(
          () => web.createDocument(id: 'w1', title: 'Web Doc'),
          throwsUnsupportedError,
        );
        expect(() => web.openDocument(json: '{}'), throwsUnsupportedError);
        expect(
          () => web.createSampleDocument(id: 'w2', title: 'Web Sample'),
          throwsUnsupportedError,
        );
      },
    );
  });

  group('DegradedEngineGateway Platform Boundaries', () {
    test('throws StateError indicating degraded engine state', () async {
      final DegradedEngineGateway degraded = DegradedEngineGateway(
        reason: 'Missing library in test',
      );

      expect(
        () => degraded.createDocument(id: 'd1', title: 'Degraded Doc'),
        throwsStateError,
      );
      expect(() => degraded.openDocument(json: '{}'), throwsStateError);
      expect(
        () => degraded.createSampleDocument(id: 'd2', title: 'Degraded Sample'),
        throwsStateError,
      );
    });
  });
}
