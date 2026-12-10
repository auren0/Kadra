import 'dart:convert';
import 'dart:io';

import '../models/user_preferences.dart';
import 'preferences_repository.dart';

/// File-based implementation of [PreferencesRepository] storing preferences
/// in a JSON file with atomic write operations.
class FilePreferencesRepository implements PreferencesRepository {
  FilePreferencesRepository({required this.filePath});

  final String filePath;

  File get _file => File(filePath);

  @override
  Future<UserPreferences> load() async {
    final File file = _file;

    try {
      if (!await file.exists()) {
        return UserPreferences.defaults();
      }

      final String content = await file.readAsString();
      if (content.trim().isEmpty) {
        return UserPreferences.defaults();
      }

      final dynamic decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic>) {
        await _backupCorruptedFile(file);
        return UserPreferences.defaults();
      }

      try {
        return UserPreferences.fromJson(decoded);
      } on FormatException {
        // Unsupported format version or malformed model
        await _backupCorruptedFile(file);
        return UserPreferences.defaults();
      }
    } on FormatException {
      // JSON parse error
      await _backupCorruptedFile(file);
      return UserPreferences.defaults();
    } on FileSystemException catch (e) {
      throw PreferencesException(
        'Failed to read preferences file: $filePath',
        e,
      );
    } catch (e) {
      throw PreferencesException(
        'Unexpected error reading preferences: $filePath',
        e,
      );
    }
  }

  @override
  Future<void> save(UserPreferences preferences) async {
    final File targetFile = _file;
    final File tmpFile = File('$filePath.tmp');

    try {
      // Ensure parent directory exists
      final Directory parent = targetFile.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }

      // 1. Serialize to formatted JSON
      final String jsonStr = const JsonEncoder.withIndent('  ')
          .convert(preferences.toJson());

      // 2. Write to temp file and flush to disk
      await tmpFile.writeAsString(jsonStr, flush: true);

      // 3. Atomically replace target file
      await tmpFile.rename(targetFile.path);
    } on FileSystemException catch (e) {
      // Clean up tmp file on error
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      throw PreferencesException('Failed to save preferences to $filePath', e);
    } catch (e) {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      throw PreferencesException('Unexpected error saving preferences', e);
    }
  }

  @override
  Future<UserPreferences> resetToDefaults() async {
    final UserPreferences defaults = UserPreferences.defaults();
    await save(defaults);
    return defaults;
  }

  /// Backs up a corrupted preferences file so the user does not lose data silently.
  Future<void> _backupCorruptedFile(File file) async {
    try {
      final int now = DateTime.now().millisecondsSinceEpoch;
      final File backup = File('${file.path}.corrupt.$now');
      await file.rename(backup.path);
    } catch (_) {
      // If rename fails, ignore to avoid blocking defaults fallback
    }
  }
}
