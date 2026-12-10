import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:kadra_engine/kadra_engine.dart';
import 'package:kadra_engine/src/native_library_loader_io.dart';
import 'package:test/test.dart';

void main() {
  group('AssetGateway (Native Rust FFI Integration)', () {
    late NativeAssetGateway gateway;
    late Directory tempDir;
    late File pngFile;
    late File mp4File;
    late File mp3File;
    late File txtFile;

    setUpAll(() async {
      final ExternalLibrary? lib = findDefaultKadraCoreLibrary();
      expect(
        lib,
        isNotNull,
        reason: 'libkadra_core must exist for native FFI tests',
      );

      // Create isolated test temp directory
      tempDir = Directory.systemTemp.createTempSync('kadra_asset_test_');

      // 1. Create a valid PNG file (magic bytes: \x89PNG\r\n\x1a\n)
      pngFile = File('${tempDir.path}/test_image.png');
      pngFile.writeAsBytesSync(<int>[
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        ...List<int>.filled(64, 0),
      ]);

      // 2. Create a valid MP4 file (magic bytes: \x00\x00\x00\x18ftypisom)
      mp4File = File('${tempDir.path}/test_video.mp4');
      mp4File.writeAsBytesSync(<int>[
        0x00,
        0x00,
        0x00,
        0x18,
        0x66,
        0x74,
        0x79,
        0x70,
        0x69,
        0x73,
        0x6F,
        0x6D,
        ...List<int>.filled(128, 0),
      ]);

      // 3. Create a valid MP3 file (magic bytes: ID3...)
      mp3File = File('${tempDir.path}/test_audio.mp3');
      mp3File.writeAsBytesSync(<int>[
        0x49,
        0x44,
        0x33,
        0x03,
        0x00,
        0x00,
        0x00,
        0x00,
        0x00,
        0x00,
        ...List<int>.filled(96, 0),
      ]);

      // 4. Invalid file (.txt)
      txtFile = File('${tempDir.path}/notes.txt');
      txtFile.writeAsStringSync('Hello Kadra text file');

      // Open in-memory native asset gateway
      gateway = await NativeAssetGateway.openInMemory();
    });

    tearDownAll(() async {
      await gateway.dispose();
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });

    test('1. Import image file and verify metadata', () async {
      final AssetImportResult result = await gateway.importAsset(
        filePath: pngFile.path,
        preferredName: 'Photo.png',
      );

      expect(result.isDeduplicated, isFalse);
      expect(result.record.name, 'Photo.png');
      expect(result.record.kind, AssetKind.image);
      expect(result.record.fileExtension, 'png');
      expect(result.record.byteSize, pngFile.lengthSync());
      expect(result.record.hash, isNotEmpty);
      expect(result.record.id, startsWith('asset-'));
    });

    test('2. Import video file and verify classification', () async {
      final AssetImportResult result = await gateway.importAsset(
        filePath: mp4File.path,
      );

      expect(result.record.kind, AssetKind.video);
      expect(result.record.fileExtension, 'mp4');
      expect(result.record.name, 'test_video.mp4');
      expect(result.record.byteSize, mp4File.lengthSync());
    });

    test('3. Import audio file and verify classification', () async {
      final AssetImportResult result = await gateway.importAsset(
        filePath: mp3File.path,
      );

      expect(result.record.kind, AssetKind.audio);
      expect(result.record.fileExtension, 'mp3');
      expect(result.record.name, 'test_audio.mp3');
    });

    test('4. Deduplication of identical file content', () async {
      // Re-importing the same PNG
      final AssetImportResult dupResult = await gateway.importAsset(
        filePath: pngFile.path,
        preferredName: 'Duplicate.png',
      );

      expect(dupResult.isDeduplicated, isTrue);
      expect(
        dupResult.record.name,
        'Photo.png',
      ); // Retains existing canonical entry
    });

    test('5. Verify asset integrity (SHA-256 match)', () async {
      final List<AssetRecord> assets = await gateway.listAssets();
      expect(assets, isNotEmpty);

      final AssetIntegrityStatus status = await gateway.verifyAssetIntegrity(
        assets.first.id,
      );
      expect(status, AssetIntegrityStatus.valid);
    });

    test('6. List assets returns all imported assets', () async {
      final List<AssetRecord> assets = await gateway.listAssets();
      expect(assets.length, greaterThanOrEqualTo(3));
    });

    test('7. Get asset by ID', () async {
      final List<AssetRecord> assets = await gateway.listAssets();
      final AssetRecord? found = await gateway.getAsset(assets.first.id);

      expect(found, isNotNull);
      expect(found!.id, assets.first.id);
      expect(found.hash, assets.first.hash);

      final AssetRecord? notFound = await gateway.getAsset('non_existent_id');
      expect(notFound, isNull);
    });

    test('8. Rejection of unsupported format (.txt)', () async {
      expect(
        () => gateway.importAsset(filePath: txtFile.path),
        throwsA(isA<Exception>()),
      );
    });

    test('9. Rejection of mismatched signature (txt content in png)', () async {
      final File fakePng = File('${tempDir.path}/fake.png');
      fakePng.writeAsStringSync('This is not a real image at all');

      expect(
        () => gateway.importAsset(filePath: fakePng.path),
        throwsA(isA<Exception>()),
      );
    });

    test('10. Rejection of missing file', () async {
      expect(
        () => gateway.importAsset(filePath: '${tempDir.path}/nonexistent.png'),
        throwsA(isA<Exception>()),
      );
    });

    test('11. Remove asset', () async {
      final List<AssetRecord> before = await gateway.listAssets();
      final String toRemove = before.first.id;

      await gateway.removeAsset(toRemove);

      final List<AssetRecord> after = await gateway.listAssets();
      expect(after.any((a) => a.id == toRemove), isFalse);
    });
  });

  group('FakeAssetGateway', () {
    late FakeAssetGateway fakeGateway;

    setUp(() {
      fakeGateway = FakeAssetGateway();
    });

    tearDown(() async {
      await fakeGateway.dispose();
    });

    test('supports full asset ingestion, deduplication, and listing', () async {
      final AssetImportResult res1 = await fakeGateway.importAsset(
        filePath: '/mock/path/video.mp4',
        preferredName: 'Video Clip.mp4',
      );

      expect(res1.isDeduplicated, isFalse);
      expect(res1.record.kind, AssetKind.video);
      expect(res1.record.name, 'Video Clip.mp4');

      // Deduplication
      final AssetImportResult res2 = await fakeGateway.importAsset(
        filePath: '/mock/path/video.mp4',
        preferredName: 'Video Clip.mp4',
      );
      expect(res2.isDeduplicated, isTrue);

      final List<AssetRecord> list = await fakeGateway.listAssets();
      expect(list.length, 1);

      final AssetIntegrityStatus integrity = await fakeGateway
          .verifyAssetIntegrity(res1.record.id);
      expect(integrity, AssetIntegrityStatus.valid);

      await fakeGateway.removeAsset(res1.record.id);
      expect(await fakeGateway.listAssets(), isEmpty);
    });

    test('handles errors for missing and invalid files', () async {
      expect(
        () => fakeGateway.importAsset(filePath: '/mock/missing_file.png'),
        throwsArgumentError,
      );

      expect(
        () => fakeGateway.importAsset(filePath: '/mock/unsupported.txt'),
        throwsArgumentError,
      );
    });
  });

  group('Web & Degraded Gateway Platform Boundaries', () {
    test(
      'WebEngineGateway throws UnsupportedError on asset operations',
      () async {
        final WebEngineGateway web = WebEngineGateway();

        expect(
          () => web.importAsset(filePath: '/dummy.png'),
          throwsUnsupportedError,
        );
        expect(() => web.listAssets(), throwsUnsupportedError);
        expect(() => web.getAsset('id'), throwsUnsupportedError);
        expect(() => web.verifyAssetIntegrity('id'), throwsUnsupportedError);
        expect(() => web.removeAsset('id'), throwsUnsupportedError);
      },
    );

    test(
      'DegradedEngineGateway throws StateError on asset operations',
      () async {
        final DegradedEngineGateway degraded = DegradedEngineGateway();

        expect(
          () => degraded.importAsset(filePath: '/dummy.png'),
          throwsStateError,
        );
        expect(() => degraded.listAssets(), throwsStateError);
        expect(() => degraded.getAsset('id'), throwsStateError);
        expect(() => degraded.verifyAssetIntegrity('id'), throwsStateError);
        expect(() => degraded.removeAsset('id'), throwsStateError);
      },
    );
  });
}
