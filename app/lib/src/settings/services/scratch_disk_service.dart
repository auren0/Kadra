import 'dart:io';

import 'package:flutter/foundation.dart';

/// Validation status of a candidate scratch disk directory.
enum ScratchDiskStatus {
  /// Directory exists and is writable.
  valid,

  /// Directory does not exist on disk.
  notFound,

  /// Directory exists but is not writable (permission denied).
  readOnly,

  /// Custom filesystem selection is not supported on the current platform (e.g. Web).
  unsupportedOnPlatform,
}

/// Diagnostic result from validating a scratch disk directory.
@immutable
class ScratchDiskValidationResult {
  const ScratchDiskValidationResult({
    required this.status,
    required this.message,
  });

  final ScratchDiskStatus status;
  final String message;

  bool get isValid => status == ScratchDiskStatus.valid;
}

/// Service providing validation and platform capability checks for scratch disk paths.
class ScratchDiskService {
  const ScratchDiskService({this.platform});

  final TargetPlatform? platform;

  TargetPlatform get _effectivePlatform => platform ?? defaultTargetPlatform;

  /// Whether the host platform supports picking arbitrary filesystem directories.
  bool get isCustomDirectorySupported {
    if (kIsWeb) return false;
    final TargetPlatform p = _effectivePlatform;
    return p == TargetPlatform.linux ||
        p == TargetPlatform.macOS ||
        p == TargetPlatform.windows;
  }

  /// Validates that [path] exists and is writable without damaging existing files.
  Future<ScratchDiskValidationResult> validatePath(String path) async {
    final String trimmed = path.trim();
    if (trimmed.isEmpty) {
      return const ScratchDiskValidationResult(
        status: ScratchDiskStatus.notFound,
        message: 'Path cannot be empty.',
      );
    }

    if (kIsWeb) {
      return const ScratchDiskValidationResult(
        status: ScratchDiskStatus.unsupportedOnPlatform,
        message: 'Web platform uses Origin Private File System (OPFS). Custom local directories are not available in browser sandboxes.',
      );
    }

    final TargetPlatform p = _effectivePlatform;
    if (p == TargetPlatform.android || p == TargetPlatform.iOS) {
      return const ScratchDiskValidationResult(
        status: ScratchDiskStatus.valid,
        message: 'Mobile scratch disk is isolated to the application sandbox.',
      );
    }

    // Expand ~ on unix platforms for validation
    final String resolvedPath = _expandUserPath(trimmed);
    final Directory dir = Directory(resolvedPath);

    try {
      if (!dir.existsSync()) {
        return ScratchDiskValidationResult(
          status: ScratchDiskStatus.notFound,
          message: 'Directory does not exist: $trimmed',
        );
      }

      // Test write capability by writing and immediately removing a non-destructive probe file
      final int timestamp = DateTime.now().microsecondsSinceEpoch;
      final File probeFile = File(
        '${dir.path}${Platform.pathSeparator}.kadra_probe_$timestamp.tmp',
      );

      try {
        probeFile.writeAsStringSync('probe', flush: true);
        probeFile.deleteSync();
      } on FileSystemException catch (e) {
        return ScratchDiskValidationResult(
          status: ScratchDiskStatus.readOnly,
          message: 'Directory is read-only or permission denied: ${e.message}',
        );
      }

      return const ScratchDiskValidationResult(
        status: ScratchDiskStatus.valid,
        message: 'Directory exists and is writable.',
      );
    } catch (e) {
      return ScratchDiskValidationResult(
        status: ScratchDiskStatus.readOnly,
        message: 'Unable to access directory: $e',
      );
    }
  }

  static String _expandUserPath(String path) {
    if (path.startsWith('~/') || path == '~') {
      final String? home = Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        return path == '~' ? home : '$home${path.substring(1)}';
      }
    }
    return path;
  }
}
