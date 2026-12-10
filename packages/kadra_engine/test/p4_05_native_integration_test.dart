import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:kadra_engine/kadra_engine.dart';
import 'package:test/test.dart';

Map<String, dynamic> _transform(
  double x,
  double y,
  double width,
  double height,
) {
  return <String, dynamic>{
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
  };
}

Map<String, dynamic> _rectNode({
  required String id,
  required String name,
  required double x,
  required double y,
  required double width,
  required double height,
  required int r,
  required int g,
  required int b,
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
    'transform': _transform(x, y, width, height),
    'keyframes': <String, dynamic>{},
    'kind': <String, dynamic>{
      'kind': 'shape',
      'data': <String, dynamic>{
        'shape_type': <String, dynamic>{'kind': 'rectangle'},
        'fill': <String, dynamic>{
          'type': 'solid',
          'color': <String, dynamic>{'r': r, 'g': g, 'b': b, 'a': 255},
        },
        'stroke': null,
      },
    },
  };
}

Map<String, dynamic> _groupNode({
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
    'transform': _transform(0.0, 0.0, 100.0, 100.0),
    'keyframes': <String, dynamic>{},
    'kind': <String, dynamic>{
      'kind': 'group',
      'data': <String, dynamic>{'children_ids': childrenIds},
    },
  };
}

Map<String, dynamic> _textNode({
  required String id,
  required String name,
  required String text,
  required String fontFamily,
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
    'transform': _transform(20.0, 20.0, 260.0, 80.0),
    'keyframes': <String, dynamic>{},
    'kind': <String, dynamic>{
      'kind': 'text',
      'data': <String, dynamic>{
        'text': text,
        'font_family': fontFamily,
        'font_size': fontSize,
        'font_weight': fontWeight,
        'color': <String, dynamic>{'r': 20, 'g': 20, 'b': 20, 'a': 255},
        'alignment': 'left',
        'letter_spacing': 0.0,
        'line_height': 1.2,
        'font_asset_id': fontAssetId,
      },
    },
  };
}

String _projectJson({
  required String id,
  required int width,
  required int height,
  required List<Map<String, dynamic>> nodes,
}) {
  return jsonEncode(<String, dynamic>{
    'schema_version': 1,
    'id': id,
    'title': 'Native P4-05 Test',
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

List<int> _pixelAt(RenderFrame frame, int x, int y) {
  final int offset = (y * frame.width + x) * 4;
  return <int>[
    frame.rgbaBytes[offset],
    frame.rgbaBytes[offset + 1],
    frame.rgbaBytes[offset + 2],
    frame.rgbaBytes[offset + 3],
  ];
}

Uint8List _loadRepoFont(String fileName) {
  final List<String> candidates = <String>[
    'rust/crates/kadra_render/assets/fonts/$fileName',
    '../../rust/crates/kadra_render/assets/fonts/$fileName',
  ];
  for (final String path in candidates) {
    final File f = File(path);
    if (f.existsSync()) {
      return f.readAsBytesSync();
    }
  }
  throw StateError('Unable to locate test font $fileName');
}

void main() {
  group('P4-05 Native Linux FFI End-to-End Integration (Real Rust Sessions)', () {
    late NativeEngineGateway gateway;

    setUpAll(() async {
      gateway = await NativeEngineGateway.create();
    });

    test('Native FFI #1: Hierarchical lock propagates through DocumentSession & RenderSession without altering pixels', () async {
      final String json = _projectJson(
        id: 'native-lock-1',
        width: 120,
        height: 120,
        nodes: <Map<String, dynamic>>[
          _groupNode(
            id: 'grp-outer',
            name: 'Outer',
            childrenIds: <String>['grp-inner'],
            isLocked: false,
          ),
          _groupNode(
            id: 'grp-inner',
            name: 'Inner',
            childrenIds: <String>['child-rect'],
            parentId: 'grp-outer',
            isLocked: false,
          ),
          _rectNode(
            id: 'child-rect',
            name: 'Child Rect',
            x: 10,
            y: 10,
            width: 80,
            height: 80,
            r: 220,
            g: 40,
            b: 60,
            parentId: 'grp-inner',
            isLocked: false,
          ),
        ],
      );

      final EngineDocumentSession doc = await gateway.openDocument(json: json);
      final EngineRenderSession render = await gateway.openSessionFromJson(
        projectJson: json,
        width: 120,
        height: 120,
      );

      try {
        final RenderFrame unlockedFrame = await render.renderFrame();
        expect(await doc.hitTest(x: 50, y: 50), equals('child-rect'));
        expect(await render.hitTest(x: 50, y: 50), equals('child-rect'));

        // Lock outer ancestor group
        await doc.applyDocumentOp(
          const DocumentOp.updateLock(
            sceneId: 's1',
            nodeId: 'grp-outer',
            isLocked: true,
          ),
        );
        final String lockedJson = await doc.getJson();
        expect(lockedJson.contains('effective_locked'), isFalse);
        await render.updateDocument(lockedJson);

        // Child must be excluded from hit-test in BOTH DocumentSession and RenderSession
        expect(await doc.hitTest(x: 50, y: 50), isNull);
        expect(await render.hitTest(x: 50, y: 50), isNull);

        // Bounds report isLocked == false, effectiveLocked == true, isLockedByAncestor == true
        final List<EngineNodeBounds> bounds = await render.getNodeBounds();
        final EngineNodeBounds childBounds = bounds.firstWhere(
          (EngineNodeBounds b) => b.nodeId == 'child-rect',
        );
        expect(childBounds.isLocked, isFalse);
        expect(childBounds.effectiveLocked, isTrue);
        expect(childBounds.isLockedByAncestor, isTrue);

        // Visual pixels are completely unchanged
        final RenderFrame lockedFrame = await render.renderFrame();
        expect(lockedFrame.rgbaBytes, equals(unlockedFrame.rgbaBytes));

        // Lock child itself, then unlock outer group -> child retains own lock!
        await doc.applyDocumentOp(
          const DocumentOp.updateLock(
            sceneId: 's1',
            nodeId: 'child-rect',
            isLocked: true,
          ),
        );
        await doc.applyDocumentOp(
          const DocumentOp.updateLock(
            sceneId: 's1',
            nodeId: 'grp-outer',
            isLocked: false,
          ),
        );
        await render.updateDocument(await doc.getJson());
        expect(await render.hitTest(x: 50, y: 50), isNull);
        final EngineNodeBounds afterUnlock = (await render.getNodeBounds())
            .firstWhere((EngineNodeBounds b) => b.nodeId == 'child-rect');
        expect(afterUnlock.isLocked, isTrue);
        expect(afterUnlock.effectiveLocked, isTrue);
        expect(afterUnlock.isLockedByAncestor, isFalse);
      } finally {
        await render.close();
        await doc.close();
      }
    });

    test('Native FFI #2: Reorder overlapping shapes with distinct z_index updates real RGBA pixels, hitTest, and Undo/Redo', () async {
      final String json = _projectJson(
        id: 'native-order-2',
        width: 100,
        height: 100,
        nodes: <Map<String, dynamic>>[
          _rectNode(
            id: 'red',
            name: 'Red Bottom',
            x: 10,
            y: 10,
            width: 80,
            height: 80,
            r: 255,
            g: 0,
            b: 0,
            zIndex: 0,
          ),
          _rectNode(
            id: 'blue',
            name: 'Blue Top',
            x: 10,
            y: 10,
            width: 80,
            height: 80,
            r: 0,
            g: 0,
            b: 255,
            zIndex: 25,
          ),
        ],
      );

      final EngineDocumentSession doc = await gateway.openDocument(json: json);
      final EngineRenderSession render = await gateway.openSessionFromJson(
        projectJson: json,
        width: 100,
        height: 100,
      );

      try {
        // Initially blue (z=25) is on top
        final RenderFrame initialFrame = await render.renderFrame();
        expect(_pixelAt(initialFrame, 50, 50), equals(<int>[0, 0, 255, 255]));
        expect(await render.hitTest(x: 50, y: 50), equals('blue'));

        // Move red above blue in root sibling scope -> 1 Undo record
        await doc.applyDocumentOp(
          const DocumentOp.reorderNode(
            sceneId: 's1',
            nodeId: 'red',
            fromIndex: 0,
            toIndex: 1,
            toSiblingIndex: 1,
            validateParent: true,
            targetParentId: null,
            validateTrack: true,
            targetTrackId: null,
          ),
        );
        expect(await doc.undoCount(), equals(1));
        await render.updateDocument(await doc.getJson());

        // Now red must be rendered on top AND returned by hitTest!
        final RenderFrame reorderedFrame = await render.renderFrame();
        expect(_pixelAt(reorderedFrame, 50, 50), equals(<int>[255, 0, 0, 255]));
        expect(await render.hitTest(x: 50, y: 50), equals('red'));

        // Undo restores blue on top AND restores exact z_index
        await doc.undo();
        await render.updateDocument(await doc.getJson());
        final RenderFrame undoneFrame = await render.renderFrame();
        expect(_pixelAt(undoneFrame, 50, 50), equals(<int>[0, 0, 255, 255]));
        expect(await render.hitTest(x: 50, y: 50), equals('blue'));

        // Redo brings red back to top
        await doc.redo();
        await render.updateDocument(await doc.getJson());
        final RenderFrame redoneFrame = await render.renderFrame();
        expect(_pixelAt(redoneFrame, 50, 50), equals(<int>[255, 0, 0, 255]));
        expect(await render.hitTest(x: 50, y: 50), equals('red'));
      } finally {
        await render.close();
        await doc.close();
      }
    });

    test('Native FFI #3: Font asset identity synchronization via loadFont, UpdateTextStyle, getNodeBounds, and Undo/Redo', () async {
      final Uint8List latinFontBytes = _loadRepoFont('NotoSans.ttf');
      final Uint8List arabicFontBytes = _loadRepoFont('NotoSansArabic.ttf');

      final String json = _projectJson(
        id: 'native-font-3',
        width: 320,
        height: 160,
        nodes: <Map<String, dynamic>>[
          _textNode(
            id: 'txt-1',
            name: 'Headline',
            text: 'Kadra Typography',
            fontFamily: 'Noto Sans',
            fontSize: 32.0,
            fontWeight: 400,
            fontAssetId: null,
          ),
        ],
      );

      final EngineDocumentSession doc = await gateway.openDocument(json: json);
      final EngineRenderSession render = await gateway.openSessionFromJson(
        projectJson: json,
        width: 320,
        height: 160,
      );

      try {
        final List<EngineLoadedFont> loadedA = await render.loadFont(
          preferredId: 'asset-font-latin',
          bytes: latinFontBytes,
        );
        final List<EngineLoadedFont> loadedB = await render.loadFont(
          preferredId: 'asset-font-arabic',
          bytes: arabicFontBytes,
        );
        final EngineLoadedFont projectFontA = loadedA.first;
        final EngineLoadedFont projectFontB = loadedB.first;
        expect(projectFontA.id, equals('asset-font-latin'));
        expect(projectFontB.id, equals('asset-font-arabic'));

        // Switch builtin -> project font B atomically (1 Undo)
        await doc.applyDocumentOp(
          DocumentOp.updateTextStyle(
            sceneId: 's1',
            nodeId: 'txt-1',
            newStyle: <String, dynamic>{
              'text': 'Kadra Typography',
              'font_family': projectFontB.family,
              'font_size': 36.0,
              'font_weight': projectFontB.weight,
              'color': <String, dynamic>{'r': 20, 'g': 20, 'b': 20, 'a': 255},
              'alignment': 'left',
              'letter_spacing': 0.0,
              'line_height': 1.2,
              'font_asset_id': projectFontB.id,
            },
          ),
        );
        expect(await doc.undoCount(), equals(1));

        final String jsonWithAsset = await doc.getJson();
        expect(jsonWithAsset, contains('asset-font-arabic'));
        await render.updateDocument(jsonWithAsset);
        final RenderFrame frameWithAsset = await render.renderFrame();
        expect(frameWithAsset.renderedNodesCount, equals(1));
        final List<EngineNodeBounds> boundsWithAsset = await render
            .getNodeBounds();
        expect(boundsWithAsset.length, equals(1));
        expect(boundsWithAsset.first.aabbWidth, greaterThan(0));

        // Switch project font -> builtin font explicitly clearing font_asset_id to null (1 Undo)
        await doc.applyDocumentOp(
          const DocumentOp.updateTextStyle(
            sceneId: 's1',
            nodeId: 'txt-1',
            newStyle: <String, dynamic>{
              'text': 'Kadra Typography',
              'font_family': 'Noto Sans',
              'font_size': 36.0,
              'font_weight': 400,
              'color': <String, dynamic>{'r': 20, 'g': 20, 'b': 20, 'a': 255},
              'alignment': 'left',
              'letter_spacing': 0.0,
              'line_height': 1.2,
              'font_asset_id': null,
            },
          ),
        );
        expect(await doc.undoCount(), equals(2));

        final Map<String, dynamic> clearedMap =
            jsonDecode(await doc.getJson()) as Map<String, dynamic>;
        final Map<String, dynamic> clearedNode =
            (((clearedMap['scenes'] as List<dynamic>)[0]
                        as Map<String, dynamic>)['nodes']
                    as List<dynamic>)[0]
                as Map<String, dynamic>;
        final Map<String, dynamic> clearedKind =
            (clearedNode['kind'] as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(clearedKind['font_asset_id'], isNull);

        // Undo restores projectFontB identity cleanly
        await doc.undo();
        final Map<String, dynamic> undoneMap =
            jsonDecode(await doc.getJson()) as Map<String, dynamic>;
        final Map<String, dynamic> undoneNode =
            (((undoneMap['scenes'] as List<dynamic>)[0]
                        as Map<String, dynamic>)['nodes']
                    as List<dynamic>)[0]
                as Map<String, dynamic>;
        final Map<String, dynamic> undoneKind =
            (undoneNode['kind'] as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(undoneKind['font_asset_id'], equals('asset-font-arabic'));
        expect(undoneKind['font_family'], equals(projectFontB.family));

        // Project font remains loaded in RenderSession FontManager (never deleted)
        final List<EngineLoadedFont> loaded = await render.listFonts();
        expect(
          loaded.any((EngineLoadedFont f) => f.id == 'asset-font-arabic'),
          isTrue,
        );
      } finally {
        await render.close();
        await doc.close();
      }
    });

    test('Native FFI #4: Continuous opacity, shape style, and text style gestures coalesce to 1 Undo each and cancel cleanly', () async {
      final EngineDocumentSession doc = await gateway.createSampleDocument(
        id: 'native-gesture-4',
        title: 'Native Gesture Coalescing',
      );

      try {
        // 1. Continuous opacity drag (20 steps -> 1 Undo)
        await doc.beginGesture('Adjust Opacity');
        for (int i = 1; i <= 20; i++) {
          await doc.updateGestureOp(
            DocumentOp.updateOpacity(
              sceneId: 'scene-page-1',
              nodeId: 'node-card-bg',
              newOpacity: 1.0 - (i * 0.03),
              oldOpacity: 1.0,
            ),
          );
        }
        expect(await doc.undoCount(), equals(0));
        expect(await doc.commitGesture(), isTrue);
        expect(await doc.undoCount(), equals(1));

        // 2. Continuous shape style drag (15 steps -> 1 Undo)
        await doc.beginGesture('Adjust Corner Radius');
        for (int i = 1; i <= 15; i++) {
          await doc.updateGestureOp(
            DocumentOp.updateShapeStyle(
              sceneId: 'scene-page-1',
              nodeId: 'node-card-bg',
              newShape: <String, dynamic>{
                'shape_type': <String, dynamic>{
                  'kind': 'rounded_rectangle',
                  'corner_radius': 10.0 + i * 2.0,
                },
                'fill': <String, dynamic>{
                  'type': 'solid',
                  'color': <String, dynamic>{
                    'r': 243,
                    'g': 244,
                    'b': 246,
                    'a': 255,
                  },
                },
                'stroke': null,
              },
            ),
          );
        }
        expect(await doc.commitGesture(), isTrue);
        expect(await doc.undoCount(), equals(2));

        // 3. Continuous text style drag (15 steps -> 1 Undo)
        await doc.beginGesture('Adjust Font Size');
        for (int i = 1; i <= 15; i++) {
          await doc.updateGestureOp(
            DocumentOp.updateTextStyle(
              sceneId: 'scene-page-1',
              nodeId: 'node-title',
              newStyle: <String, dynamic>{
                'text': 'Design with Kadra',
                'font_family': 'Inter',
                'font_size': 40.0 + i.toDouble(),
                'font_weight': 800,
                'color': <String, dynamic>{'r': 17, 'g': 24, 'b': 39, 'a': 255},
                'alignment': 'center',
                'letter_spacing': -0.5,
                'line_height': 1.15,
                'font_asset_id': null,
              },
            ),
          );
        }
        expect(await doc.commitGesture(), isTrue);
        expect(await doc.undoCount(), equals(3));

        // 4. Cancelled opacity drag -> 0 additional Undo entries & restores value
        final String jsonBeforeCancel = await doc.getJson();
        await doc.beginGesture('Cancelled Opacity');
        await doc.updateGestureOp(
          const DocumentOp.updateOpacity(
            sceneId: 'scene-page-1',
            nodeId: 'node-card-bg',
            newOpacity: 0.1,
            oldOpacity: 0.4,
          ),
        );
        await doc.cancelGesture();
        expect(await doc.undoCount(), equals(3));
        expect(await doc.getJson(), equals(jsonBeforeCancel));

        // 5. Zero-delta opacity drag -> 0 additional Undo entries
        await doc.beginGesture('Zero Delta Opacity');
        await doc.updateGestureOp(
          const DocumentOp.updateOpacity(
            sceneId: 'scene-page-1',
            nodeId: 'node-card-bg',
            newOpacity: 0.2,
            oldOpacity: 0.4,
          ),
        );
        await doc.updateGestureOp(
          const DocumentOp.updateOpacity(
            sceneId: 'scene-page-1',
            nodeId: 'node-card-bg',
            newOpacity: 0.4, // matches 1.0 - 20 * 0.03
            oldOpacity: 0.4,
          ),
        );
        expect(await doc.commitGesture(), isFalse);
        expect(await doc.undoCount(), equals(3));
      } finally {
        await doc.close();
      }
    });
  });
}
