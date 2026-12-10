import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:kadra_engine/kadra_engine.dart';
import 'package:test/test.dart';

/// Builds a valid uncompressed 1x1 solid bright-green PNG (`#00F000FF`) using
/// pure Dart (no external test fixtures required).
Uint8List _buildSolidGreenPng1x1() {
  // Valid 1x1 RGBA PNG with pixel (0, 240, 0, 255)
  final BytesBuilder out = BytesBuilder();
  // PNG signature
  out.add(const <int>[137, 80, 78, 71, 13, 10, 26, 10]);

  void writeChunk(String type, List<int> data) {
    final ByteData len = ByteData(4)..setUint32(0, data.length);
    out.add(len.buffer.asUint8List());
    final List<int> typeBytes = type.codeUnits;
    out.add(typeBytes);
    out.add(data);
    final int crc = _crc32(<int>[...typeBytes, ...data]);
    final ByteData crcBuf = ByteData(4)..setUint32(0, crc);
    out.add(crcBuf.buffer.asUint8List());
  }

  // IHDR: 1x1, 8-bit RGBA (color type 6)
  writeChunk('IHDR', const <int>[
    0, 0, 0, 1, // width = 1
    0, 0, 0, 1, // height = 1
    8, // bit depth
    6, // color type RGBA
    0, 0, 0, // compression, filter, interlace
  ]);

  // IDAT: zlib-compressed scanline [filter=0, R=0, G=240, B=0, A=255]
  final List<int> rawScanline = const <int>[0, 0, 240, 0, 255];
  final List<int> compressed = zlib.encode(rawScanline);
  writeChunk('IDAT', compressed);

  // IEND
  writeChunk('IEND', const <int>[]);
  return out.toBytes();
}

int _crc32(List<int> bytes) {
  int crc = 0xFFFFFFFF;
  for (final int b in bytes) {
    crc ^= b;
    for (int i = 0; i < 8; i++) {
      crc = (crc & 1) != 0 ? (crc >>> 1) ^ 0xEDB88320 : (crc >>> 1);
    }
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

void main() {
  group(
    'Native Rust FFI Image Render & Restart Persistence (Linux)',
    () {
      late Directory storageDir;
      late Directory sourceDir;

      setUp(() {
        storageDir = Directory.systemTemp.createTempSync(
          'kadra_img_ffi_storage_',
        );
        sourceDir = Directory.systemTemp.createTempSync(
          'kadra_img_ffi_source_',
        );
      });

      tearDown(() {
        if (storageDir.existsSync()) storageDir.deleteSync(recursive: true);
        if (sourceDir.existsSync()) sourceDir.deleteSync(recursive: true);
      });

      test('import PNG, delete original, add image node, save, reopen, sync, and verify rendered green pixels', () async {
        final File sourcePng = File('${sourceDir.path}/sample_green.png');
        sourcePng.writeAsBytesSync(_buildSolidGreenPng1x1());

        late AssetRecord importedAsset;

        // 1. First session: import PNG into project storage, delete source file,
        //    add image node + register asset in 1 atomic Batch, save, close.
        final NativeEngineGateway gw1 = await NativeEngineGateway.create(
          storageDir: storageDir.path,
        );
        try {
          final AssetImportResult importRes = await gw1.importAsset(
            filePath: sourcePng.path,
            preferredName: 'sample_green.png',
          );
          importedAsset = importRes.record;

          // Delete original source file to prove storage copy is self-contained!
          sourcePng.deleteSync();
          expect(sourcePng.existsSync(), isFalse);

          await gw1.createStoredProject(
            id: 'proj-img-ffi',
            title: 'Image FFI Persistence',
            width: 100,
            height: 100,
            mode: 'design',
          );

          final String initialJson = await gw1.loadProjectJson('proj-img-ffi');
          final EngineDocumentSession doc1 = await gw1.openDocument(
            json: initialJson,
          );
          try {
            final int undoBefore = await doc1.undoCount();
            await doc1.applyDocumentOp(
              DocumentOp.batch(
                operations: <DocumentOp>[
                  DocumentOp.registerAsset(
                    asset: <String, dynamic>{
                      'id': importedAsset.id,
                      'name': importedAsset.name,
                      'hash': importedAsset.hash,
                      'kind': 'image',
                      'file_extension': importedAsset.fileExtension,
                      'byte_size': importedAsset.byteSize,
                      'metadata': const <String, dynamic>{
                        'width': 1,
                        'height': 1,
                        'duration': null,
                        'mime_type': 'image/png',
                      },
                    },
                  ),
                  DocumentOp.addNode(
                    sceneId: 'scene-page-1',
                    node: <String, dynamic>{
                      'id': 'node-ffi-img',
                      'name': 'Green Image',
                      'time_range': const <String, dynamic>{
                        'start': 0,
                        'duration': 5000000,
                      },
                      'track_id': null,
                      'parent_id': null,
                      'transform': const <String, dynamic>{
                        'position': <String, dynamic>{
                          'type': 'static',
                          'value': <String, dynamic>{'x': 50.0, 'y': 50.0},
                        },
                        'size': <String, dynamic>{
                          'width': 60.0,
                          'height': 60.0,
                        },
                        'scale': <String, dynamic>{
                          'type': 'static',
                          'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
                        },
                        'rotation_deg': <String, dynamic>{
                          'type': 'static',
                          'value': 0.0,
                        },
                        'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
                      },
                      'opacity': const <String, dynamic>{
                        'type': 'static',
                        'value': 1.0,
                      },
                      'blend_mode': 'normal',
                      'is_visible': true,
                      'is_locked': false,
                      'z_index': 99,
                      'kind': <String, dynamic>{
                        'kind': 'image',
                        'data': <String, dynamic>{
                          'asset_id': importedAsset.id,
                          'fit': 'fill',
                        },
                      },
                    },
                  ),
                ],
              ),
            );
            // Single Undo entry for RegisterAsset + AddNode
            expect(await doc1.undoCount(), undoBefore + 1);

            final String savedJson = await doc1.getJson();
            await gw1.saveProjectJson(savedJson);
          } finally {
            await doc1.close();
          }
        } finally {
          await gw1.dispose();
        }

        // 2. Second session (simulated restart): reopen, sync images & fonts, render & inspect pixels.
        final NativeEngineGateway gw2 = await NativeEngineGateway.create(
          storageDir: storageDir.path,
        );
        try {
          final String reloadedJson = await gw2.loadProjectJson('proj-img-ffi');
          final Map<String, dynamic> decoded =
              jsonDecode(reloadedJson) as Map<String, dynamic>;
          expect(
            (decoded['assets'] as List<dynamic>).any(
              (dynamic a) =>
                  (a as Map<String, dynamic>)['id'] == importedAsset.id,
            ),
            isTrue,
          );

          final EngineRenderSession render2 = await gw2.openSessionFromJson(
            projectJson: reloadedJson,
            width: 100,
            height: 100,
          );
          try {
            final String assetsRoot = '${storageDir.path}/assets';
            await render2.syncProjectFonts(assetStoreRoot: assetsRoot);
            final int syncedImages = await render2.syncProjectImages(
              assetStoreRoot: assetsRoot,
            );
            expect(syncedImages, 1);

            final RenderFrame frame = await render2.renderFrame(
              sceneId: 'scene-page-1',
            );
            final int idx = (50 * 100 + 50) * 4;
            final int r = frame.rgbaBytes[idx];
            final int g = frame.rgbaBytes[idx + 1];
            final int b = frame.rgbaBytes[idx + 2];
            final int a = frame.rgbaBytes[idx + 3];

            expect(r, lessThan(10));
            expect(g, greaterThan(230));
            expect(b, lessThan(10));
            expect(a, 255);
          } finally {
            await render2.close();
          }
        } finally {
          await gw2.dispose();
        }
      });
    },
    skip: !Platform.isLinux
        ? 'Native Linux FFI image render test runs on Linux only'
        : null,
  );
}
