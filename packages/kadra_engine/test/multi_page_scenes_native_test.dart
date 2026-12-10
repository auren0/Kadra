import 'dart:convert';
import 'dart:io';

import 'package:kadra_engine/kadra_engine.dart';
import 'package:test/test.dart';

Map<String, dynamic> _redRectNode(String id) => <String, dynamic>{
  'id': id,
  'name': 'Red Box',
  'time_range': const <String, dynamic>{'start': 0, 'duration': 5000000},
  'track_id': null,
  'parent_id': null,
  'transform': const <String, dynamic>{
    'position': <String, dynamic>{
      'type': 'static',
      'value': <String, dynamic>{'x': 50.0, 'y': 50.0},
    },
    'size': <String, dynamic>{'width': 60.0, 'height': 60.0},
    'scale': <String, dynamic>{
      'type': 'static',
      'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
    },
    'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
    'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
  },
  'opacity': const <String, dynamic>{'type': 'static', 'value': 1.0},
  'blend_mode': 'normal',
  'is_visible': true,
  'is_locked': false,
  'z_index': 5,
  'kind': const <String, dynamic>{
    'kind': 'shape',
    'data': <String, dynamic>{
      'shape_type': <String, dynamic>{'kind': 'rectangle'},
      'fill': <String, dynamic>{
        'type': 'solid',
        'color': <String, dynamic>{'r': 220, 'g': 20, 'b': 20, 'a': 255},
      },
      'stroke': null,
    },
  },
};

void main() {
  group(
    'Native Rust FFI Multi-Page Scenes Persistence & Render (Linux)',
    () {
      late Directory tempDir;

      setUp(() {
        tempDir = Directory.systemTemp.createTempSync(
          'kadra_multipage_ffi_test_',
        );
      });

      tearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      test('add, duplicate, reorder pages, save, reopen, render and hit-test active scenes', () async {
        // 1. Session 1: create project, add Page 2 with red rectangle, duplicate -> Page 3,
        //    reorder, save to SQLite, close.
        final NativeEngineGateway gw1 = await NativeEngineGateway.create(
          storageDir: tempDir.path,
        );
        try {
          await gw1.createStoredProject(
            id: 'proj-multipage',
            title: 'Multi Page FFI',
            width: 100,
            height: 100,
            mode: 'design',
          );

          final String initialJson = await gw1.loadProjectJson(
            'proj-multipage',
          );
          final EngineDocumentSession doc1 = await gw1.openDocument(
            json: initialJson,
          );
          try {
            await doc1.applyDocumentOp(
              DocumentOp.addScene(
                scene: <String, dynamic>{
                  'id': 'scene-page-2',
                  'name': 'Page 2',
                  'duration': 5000000,
                  'tracks': <dynamic>[],
                  'nodes': <dynamic>[_redRectNode('node-p2-red')],
                },
              ),
            );

            await doc1.applyDocumentOp(
              const DocumentOp.duplicateScene(
                sourceSceneId: 'scene-page-2',
                newSceneId: 'scene-page-3',
                newName: 'Page 3',
              ),
            );

            // Move Page 3 before Page 2 -> [scene-page-1, scene-page-3, scene-page-2]
            await doc1.applyDocumentOp(
              const DocumentOp.reorderScene(
                sceneId: 'scene-page-3',
                fromIndex: 2,
                toIndex: 1,
              ),
            );

            expect(await doc1.undoCount(), 3);
            await gw1.saveProjectJson(await doc1.getJson());
          } finally {
            await doc1.close();
          }
        } finally {
          await gw1.dispose();
        }

        // 2. Session 2 (restart): reopen, verify scenes & duplicated NodeIds, render & hit-test each scene.
        final NativeEngineGateway gw2 = await NativeEngineGateway.create(
          storageDir: tempDir.path,
        );
        try {
          final String reloadedJson = await gw2.loadProjectJson(
            'proj-multipage',
          );
          final Map<String, dynamic> decoded =
              jsonDecode(reloadedJson) as Map<String, dynamic>;
          final List<dynamic> scenes = decoded['scenes'] as List<dynamic>;
          expect(
            scenes.map((dynamic s) => (s as Map<String, dynamic>)['id']),
            equals(<String>['scene-page-1', 'scene-page-3', 'scene-page-2']),
          );

          // Duplicated Page 3 node received a brand new NodeId != node-p2-red
          final List<dynamic> p3Nodes =
              (scenes[1] as Map<String, dynamic>)['nodes'] as List<dynamic>;
          expect(p3Nodes, hasLength(1));
          final String p3NodeId =
              (p3Nodes.first as Map<String, dynamic>)['id'] as String;
          expect(p3NodeId, isNot('node-p2-red'));

          final EngineRenderSession render2 = await gw2.openSessionFromJson(
            projectJson: reloadedJson,
            width: 100,
            height: 100,
          );
          try {
            // Render Page 2 -> center pixel is red (220, 20, 20, 255)
            final RenderFrame p2Frame = await render2.renderFrame(
              sceneId: 'scene-page-2',
            );
            final int centerIdx = (50 * 100 + 50) * 4;
            expect(p2Frame.rgbaBytes[centerIdx], greaterThan(200));
            expect(p2Frame.rgbaBytes[centerIdx + 1], lessThan(40));
            expect(p2Frame.rgbaBytes[centerIdx + 2], lessThan(40));

            // Render Page 1 -> center pixel is NOT solid red (has default white/gray/text)
            final RenderFrame p1Frame = await render2.renderFrame(
              sceneId: 'scene-page-1',
            );
            expect(
              p1Frame.rgbaBytes.sublist(centerIdx, centerIdx + 4),
              isNot(
                equals(p2Frame.rgbaBytes.sublist(centerIdx, centerIdx + 4)),
              ),
            );

            // Hit-test respects sceneId
            expect(
              await render2.hitTest(x: 50, y: 50, sceneId: 'scene-page-2'),
              'node-p2-red',
            );
            expect(
              await render2.hitTest(x: 50, y: 50, sceneId: 'scene-page-3'),
              p3NodeId,
            );
          } finally {
            await render2.close();
          }
        } finally {
          await gw2.dispose();
        }
      });
    },
    skip: !Platform.isLinux
        ? 'Native Linux FFI multi-page test runs on Linux only'
        : null,
  );
}
