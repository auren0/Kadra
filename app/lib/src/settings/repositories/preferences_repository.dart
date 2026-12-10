import '../models/user_preferences.dart';

/// Exception thrown when preferences cannot be read or written.
class PreferencesException implements Exception {
  const PreferencesException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() {
    if (cause != null) {
      return 'PreferencesException: $message ($cause)';
    }
    return 'PreferencesException: $message';
  }
}

/// Abstract contract for loading and persisting user preferences.
abstract class PreferencesRepository {
  /// Loads saved preferences or returns [UserPreferences.defaults] if none exist.
  Future<UserPreferences> load();

  /// Persists [preferences] to local storage.
  Future<void> save(UserPreferences preferences);

  /// Resets preferences to factory defaults and persists them.
  Future<UserPreferences> resetToDefaults();
}
