import 'dart:async';
import 'dart:convert';

import 'asset_gateway.dart';
import 'asset_record.dart';
import 'document_gateway.dart';
import 'document_op.dart';
import 'document_session.dart';
import 'engine_gateway.dart';
import 'fake_asset_gateway.dart';
import 'fake_document_session.dart';
import 'fake_render_gateway.dart';
import 'jobs.dart';
import 'render_gateway.dart';

/// Pure-Dart stand-in used until the Rust core is linked (ROADMAP P1),
/// and in widget tests.
final class FakeEngineGateway
    implements EngineGateway, DocumentGateway, AssetGateway, RenderGateway {
  FakeEngineGateway({this.version = '0.0.0-fake'});

  final String version;
  final FakeAssetGateway _assetGateway = FakeAssetGateway();
  final FakeRenderGateway _renderGateway = FakeRenderGateway();
  int _jobCounter = 0;
  bool _disposed = false;

  @override
  Future<EngineInfo> info() async {
    _checkNotDisposed();
    return EngineInfo(
      backend: 'fake',
      version: version,
      capabilities: const <EngineCapability>{},
    );
  }

  @override
  Future<EngineDocumentSession> createDocument({
    required String id,
    required String title,
    int width = 1080,
    int height = 1080,
  }) async {
    _checkNotDisposed();
    final Map<String, dynamic> doc = <String, dynamic>{
      'id': id,
      'schema_version': 1,
      'title': title,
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
      'created_at_ms': 0,
      'updated_at_ms': 0,
      'assets': <dynamic>[],
      'scenes': <dynamic>[
        <String, dynamic>{
          'id': 'scene-1',
          'name': 'Page 1',
          'duration': 5000000,
          'tracks': <dynamic>[],
          'nodes': <dynamic>[],
        },
      ],
    };
    return FakeDocumentSession(id: id, initialJson: jsonEncode(doc));
  }

  @override
  Future<EngineDocumentSession> openDocument({required String json}) async {
    _checkNotDisposed();
    String id = 'unknown';
    try {
      final dynamic decoded = jsonDecode(json);
      if (decoded is Map<String, dynamic> && decoded['id'] is String) {
        id = decoded['id'] as String;
      }
    } catch (_) {}
    return FakeDocumentSession(id: id, initialJson: json);
  }

  @override
  Future<EngineDocumentSession> createSampleDocument({
    required String id,
    required String title,
  }) async {
    _checkNotDisposed();
    final Map<String, dynamic> doc = <String, dynamic>{
      'id': id,
      'schema_version': 1,
      'title': title,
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
      'created_at_ms': 0,
      'updated_at_ms': 0,
      'assets': <dynamic>[],
      'scenes': <dynamic>[
        <String, dynamic>{
          'id': 'scene-page-1',
          'name': 'Page 1',
          'duration': 5000000,
          'tracks': <dynamic>[],
          'nodes': <dynamic>[
            <String, dynamic>{
              'id': 'node-card',
              'name': 'Card Background',
              'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
              'transform': <String, dynamic>{
                'position': <String, dynamic>{
                  'type': 'static',
                  'value': <String, dynamic>{'x': 540.0, 'y': 540.0},
                },
                'size': <String, dynamic>{'width': 840.0, 'height': 840.0},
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
              'opacity': <String, dynamic>{'type': 'static', 'value': 1.0},
              'blend_mode': 'normal',
              'is_visible': true,
              'is_locked': false,
              'z_index': 0,
              'kind': <String, dynamic>{
                'kind': 'shape',
                'data': <String, dynamic>{
                  'shape_type': <String, dynamic>{
                    'kind': 'rounded_rectangle',
                    'corner_radius': 24.0,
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
                  'stroke': <String, dynamic>{
                    'color': <String, dynamic>{
                      'r': 209,
                      'g': 213,
                      'b': 219,
                      'a': 255,
                    },
                    'width': 2.0,
                  },
                },
              },
            },
            <String, dynamic>{
              'id': 'node-accent-badge',
              'name': 'Accent Badge',
              'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
              'transform': <String, dynamic>{
                'position': <String, dynamic>{
                  'type': 'static',
                  'value': <String, dynamic>{'x': 540.0, 'y': 360.0},
                },
                'size': <String, dynamic>{'width': 120.0, 'height': 120.0},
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
              'opacity': <String, dynamic>{'type': 'static', 'value': 1.0},
              'blend_mode': 'normal',
              'is_visible': true,
              'is_locked': false,
              'z_index': 1,
              'kind': <String, dynamic>{
                'kind': 'shape',
                'data': <String, dynamic>{
                  'shape_type': <String, dynamic>{'kind': 'ellipse'},
                  'fill': <String, dynamic>{
                    'type': 'solid',
                    'color': <String, dynamic>{
                      'r': 79,
                      'g': 70,
                      'b': 229,
                      'a': 255,
                    },
                  },
                },
              },
            },
            <String, dynamic>{
              'id': 'node-title',
              'name': 'Hero Heading',
              'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
              'transform': <String, dynamic>{
                'position': <String, dynamic>{
                  'type': 'static',
                  'value': <String, dynamic>{'x': 540.0, 'y': 520.0},
                },
                'size': <String, dynamic>{'width': 760.0, 'height': 80.0},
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
              'opacity': <String, dynamic>{'type': 'static', 'value': 1.0},
              'blend_mode': 'normal',
              'is_visible': true,
              'is_locked': false,
              'z_index': 2,
              'kind': <String, dynamic>{
                'kind': 'text',
                'data': <String, dynamic>{
                  'text': 'Design with Kadra',
                  'font_family': 'Inter',
                  'font_size': 56.0,
                  'font_weight': 800,
                  'color': <String, dynamic>{
                    'r': 17,
                    'g': 24,
                    'b': 39,
                    'a': 255,
                  },
                  'alignment': 'center',
                  'letter_spacing': -0.5,
                  'line_height': 1.15,
                },
              },
            },
            <String, dynamic>{
              'id': 'node-subtitle',
              'name': 'Hero Subtitle',
              'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
              'transform': <String, dynamic>{
                'position': <String, dynamic>{
                  'type': 'static',
                  'value': <String, dynamic>{'x': 540.0, 'y': 620.0},
                },
                'size': <String, dynamic>{'width': 720.0, 'height': 60.0},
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
              'opacity': <String, dynamic>{'type': 'static', 'value': 1.0},
              'blend_mode': 'normal',
              'is_visible': true,
              'is_locked': false,
              'z_index': 3,
              'kind': <String, dynamic>{
                'kind': 'text',
                'data': <String, dynamic>{
                  'text':
                      'Free, cross-platform graphic design and video editing.',
                  'font_family': 'Inter',
                  'font_size': 24.0,
                  'font_weight': 400,
                  'color': <String, dynamic>{
                    'r': 75,
                    'g': 85,
                    'b': 99,
                    'a': 255,
                  },
                  'alignment': 'center',
                  'letter_spacing': 0.0,
                  'line_height': 1.3,
                },
              },
            },
          ],
        },
      ],
    };
    return FakeDocumentSession(id: id, initialJson: jsonEncode(doc));
  }

  /// Simulates a long-running, cancellable job (for UI prototyping/tests).
  CancellableJob<int> simulateWork({
    int steps = 10,
    Duration stepDuration = const Duration(milliseconds: 50),
    int? failAtStep,
  }) {
    _checkNotDisposed();
    return CancellableJob<int>.run('fake-${_jobCounter++}', (
      CancellationToken token,
      void Function(JobProgress) report,
    ) async {
      for (int i = 0; i < steps; i++) {
        token.throwIfCancelled();
        if (failAtStep == i) throw StateError('Simulated failure at $i');
        await Future<void>.delayed(stepDuration);
        report(JobProgress((i + 1) / steps));
      }
      token.throwIfCancelled();
      return steps;
    });
  }

  @override
  Future<void> applyDocumentOp(EngineDocumentSession session, DocumentOp op) =>
      session.applyDocumentOp(op);

  @override
  Future<void> undo(EngineDocumentSession session) => session.undo();

  @override
  Future<void> redo(EngineDocumentSession session) => session.redo();

  @override
  Future<bool> canUndo(EngineDocumentSession session) => session.canUndo();

  @override
  Future<bool> canRedo(EngineDocumentSession session) => session.canRedo();

  @override
  Future<void> closeDocument(EngineDocumentSession session) => session.close();

  @override
  Future<AssetImportResult> importAsset({
    required String filePath,
    String? preferredName,
  }) => _assetGateway.importAsset(
    filePath: filePath,
    preferredName: preferredName,
  );

  @override
  Future<List<AssetRecord>> listAssets() => _assetGateway.listAssets();

  @override
  Future<AssetRecord?> getAsset(String assetId) =>
      _assetGateway.getAsset(assetId);

  @override
  Future<AssetIntegrityStatus> verifyAssetIntegrity(String assetId) =>
      _assetGateway.verifyAssetIntegrity(assetId);

  @override
  Future<void> removeAsset(String assetId) =>
      _assetGateway.removeAsset(assetId);

  @override
  Future<EngineRenderSession> openSessionFromJson({
    required String projectJson,
    int width = 0,
    int height = 0,
  }) {
    _checkNotDisposed();
    return _renderGateway.openSessionFromJson(
      projectJson: projectJson,
      width: width,
      height: height,
    );
  }

  @override
  Future<EngineRenderSession> openEmptySession({
    required String title,
    int width = 1080,
    int height = 1080,
  }) {
    _checkNotDisposed();
    return _renderGateway.openEmptySession(
      title: title,
      width: width,
      height: height,
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _assetGateway.dispose();
    await _renderGateway.dispose();
  }

  void _checkNotDisposed() {
    if (_disposed) throw StateError('FakeEngineGateway used after dispose()');
  }
}
