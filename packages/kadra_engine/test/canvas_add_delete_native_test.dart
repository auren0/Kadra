import 'dart:convert';
import 'dart:io';

import 'package:kadra_engine/kadra_engine.dart';
import 'package:test/test.dart';

Map<String, dynamic> _nodeTransform(double x, double y, double w, double h) =>
    <String, dynamic>{
      'position': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': x, 'y': y},
      },
      'size': <String, dynamic>{'width': w, 'height': h},
      'scale': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
      },
      'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
      'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
    };

Map<String, dynamic> _makeRectNode(String id, String name, int zIndex) =>
    <String, dynamic>{
      'id': id,
      'name': name,
      'time_range': const <String, dynamic>{'start': 0, 'duration': 5000000},
      'track_id': null,
      'parent_id': null,
      'transform': _nodeTransform(540, 540, 240, 180),
      'opacity': const <String, dynamic>{'type': 'static', 'value': 1.0},
      'blend_mode': 'normal',
      'is_visible': true,
      'is_locked': false,
      'z_index': zIndex,
      'kind': <String, dynamic>{
        'kind': 'shape',
        'data': <String, dynamic>{
          'shape_type': const <String, dynamic>{'kind': 'rectangle'},
          'fill': const <String, dynamic>{
            'type': 'solid',
            'color': <String, dynamic>{'r': 79, 'g': 70, 'b': 229, 'a': 255},
          },
          'stroke': null,
        },
      },
    };

Map<String, dynamic> _makeEllipseNode(String id, String name, int zIndex) =>
    <String, dynamic>{
      'id': id,
      'name': name,
      'time_range': const <String, dynamic>{'start': 0, 'duration': 5000000},
      'track_id': null,
      'parent_id': null,
      'transform': _nodeTransform(540, 540, 200, 200),
      'opacity': const <String, dynamic>{'type': 'static', 'value': 1.0},
      'blend_mode': 'normal',
      'is_visible': true,
      'is_locked': false,
      'z_index': zIndex,
      'kind': <String, dynamic>{
        'kind': 'shape',
        'data': <String, dynamic>{
          'shape_type': const <String, dynamic>{'kind': 'ellipse'},
          'fill': const <String, dynamic>{
            'type': 'solid',
            'color': <String, dynamic>{'r': 14, 'g': 165, 'b': 233, 'a': 255},
          },
          'stroke': null,
        },
      },
    };

Map<String, dynamic> _makeTextNode(String id, String name, int zIndex) =>
    <String, dynamic>{
      'id': id,
      'name': name,
      'time_range': const <String, dynamic>{'start': 0, 'duration': 5000000},
      'track_id': null,
      'parent_id': null,
      'transform': _nodeTransform(540, 540, 420, 100),
      'opacity': const <String, dynamic>{'type': 'static', 'value': 1.0},
      'blend_mode': 'normal',
      'is_visible': true,
      'is_locked': false,
      'z_index': zIndex,
      'kind': <String, dynamic>{
        'kind': 'text',
        'data': <String, dynamic>{
          'text': 'Hello Kadra',
          'font_family': 'Noto Sans',
          'font_size': 48.0,
          'font_weight': 700,
          'color': const <String, dynamic>{'r': 17, 'g': 24, 'b': 39, 'a': 255},
          'alignment': 'center',
          'letter_spacing': 0.0,
          'line_height': 1.2,
        },
      },
    };

void main() {
  group(
    'Native Rust FFI Add/Delete Persistence (Linux)',
    () {
      late Directory tempDir;

      setUp(() {
        tempDir = Directory.systemTemp.createTempSync(
          'kadra_add_delete_ffi_test_',
        );
      });

      tearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      test('add rectangle, ellipse, text, render, save, reopen and verify persisted nodes', () async {
        final NativeEngineGateway gateway1 = await NativeEngineGateway.create(
          storageDir: tempDir.path,
        );
        try {
          final StoredProjectMeta created = await gateway1.createStoredProject(
            id: 'proj-ffi-add',
            title: 'FFI Add Objects',
            width: 1080,
            height: 1080,
            mode: 'design',
          );

          final String initialJson = await gateway1.loadProjectJson(created.id);
          final EngineDocumentSession doc1 = await gateway1.openDocument(
            json: initialJson,
          );
          final EngineRenderSession render1 = await gateway1
              .openSessionFromJson(
                projectJson: initialJson,
                width: 1080,
                height: 1080,
              );
          try {
            await doc1.applyDocumentOp(
              DocumentOp.addNode(
                sceneId: 'scene-page-1',
                node: _makeRectNode('node-added-rect', 'Added Rect', 10),
              ),
            );
            await doc1.applyDocumentOp(
              DocumentOp.addNode(
                sceneId: 'scene-page-1',
                node: _makeEllipseNode(
                  'node-added-ellipse',
                  'Added Ellipse',
                  11,
                ),
              ),
            );
            await doc1.applyDocumentOp(
              DocumentOp.addNode(
                sceneId: 'scene-page-1',
                node: _makeTextNode('node-added-text', 'Added Text', 12),
              ),
            );

            final String modifiedJson = await doc1.getJson();
            await render1.updateDocument(modifiedJson);
            final RenderFrame frame = await render1.renderFrame(
              sceneId: 'scene-page-1',
            );
            expect(frame.width, 1080);
            expect(frame.height, 1080);
            expect(frame.rgbaBytes.length, 1080 * 1080 * 4);

            await gateway1.saveProjectJson(modifiedJson);
          } finally {
            await render1.close();
            await doc1.close();
          }
        } finally {
          await gateway1.dispose();
        }

        // Reopen in fresh gateway and verify all added objects persisted
        final NativeEngineGateway gateway2 = await NativeEngineGateway.create(
          storageDir: tempDir.path,
        );
        try {
          final String reloadedJson = await gateway2.loadProjectJson(
            'proj-ffi-add',
          );
          final Map<String, dynamic> docMap =
              jsonDecode(reloadedJson) as Map<String, dynamic>;
          final List<dynamic> nodes =
              ((docMap['scenes'] as List<dynamic>).first
                      as Map<String, dynamic>)['nodes']
                  as List<dynamic>;

          final List<String> ids = nodes
              .map((dynamic n) => (n as Map<String, dynamic>)['id'] as String)
              .toList();
          expect(
            ids,
            containsAll(<String>[
              'node-added-rect',
              'node-added-ellipse',
              'node-added-text',
            ]),
          );

          // Verify group batch delete + single Undo restores order and children on real Rust core
          final EngineDocumentSession doc2 = await gateway2.openDocument(
            json: reloadedJson,
          );
          try {
            await doc2.applyDocumentOp(
              DocumentOp.addNode(
                sceneId: 'scene-page-1',
                node: <String, dynamic>{
                  'id': 'node-grp',
                  'name': 'Group 1',
                  'time_range': const <String, dynamic>{
                    'start': 0,
                    'duration': 5000000,
                  },
                  'track_id': null,
                  'parent_id': null,
                  'transform': _nodeTransform(540, 540, 200, 200),
                  'opacity': const <String, dynamic>{
                    'type': 'static',
                    'value': 1.0,
                  },
                  'blend_mode': 'normal',
                  'is_visible': true,
                  'is_locked': false,
                  'z_index': 20,
                  'kind': const <String, dynamic>{
                    'kind': 'group',
                    'data': <String, dynamic>{
                      'children_ids': <String>['node-grp-child'],
                    },
                  },
                },
              ),
            );
            await doc2.applyDocumentOp(
              DocumentOp.addNode(
                sceneId: 'scene-page-1',
                node: <String, dynamic>{
                  ..._makeRectNode('node-grp-child', 'Group Child', 0),
                  'parent_id': 'node-grp',
                },
              ),
            );

            final String beforeDeleteJson = await doc2.getJson();
            final int undoBeforeDelete = await doc2.undoCount();

            await doc2.applyDocumentOp(
              const DocumentOp.batch(
                operations: <DocumentOp>[
                  DocumentOp.removeNode(
                    sceneId: 'scene-page-1',
                    nodeId: 'node-grp-child',
                  ),
                  DocumentOp.removeNode(
                    sceneId: 'scene-page-1',
                    nodeId: 'node-grp',
                  ),
                ],
              ),
            );

            expect(await doc2.undoCount(), undoBeforeDelete + 1);
            expect(await doc2.getJson(), isNot(contains('node-grp-child')));

            await doc2.undo();
            expect(await doc2.getJson(), equals(beforeDeleteJson));
          } finally {
            await doc2.close();
          }
        } finally {
          await gateway2.dispose();
        }
      });
    },
    skip: !Platform.isLinux
        ? 'Native Linux FFI add/delete test runs on Linux only'
        : null,
  );
}
