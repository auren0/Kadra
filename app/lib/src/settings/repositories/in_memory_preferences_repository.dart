import '../models/user_preferences.dart';
import 'preferences_repository.dart';

/// In-memory implementation of [PreferencesRepository] for unit/widget tests and Web.
class InMemoryPreferencesRepository implements PreferencesRepository {
  InMemoryPreferencesRepository({
    UserPreferences? initialPreferences,
    this.throwOnSave = false,
    this.throwOnLoad = false,
    this.rawCorruptedData,
    this.unsupportedVersionData,
  }) : _preferences = initialPreferences;

  UserPreferences? _preferences;
  bool throwOnSave;
  bool throwOnLoad;
  String? rawCorruptedData;
  Map<String, dynamic>? unsupportedVersionData;

  int loadCount = 0;
  int saveCount = 0;
  int resetCount = 0;

  @override
  Future<UserPreferences> load() async {
    loadCount++;
    if (throwOnLoad) {
      throw const PreferencesException('Simulated repository read fault');
    }

    if (rawCorruptedData != null) {
      // Simulate reading corrupted JSON
      return UserPreferences.defaults();
    }

    if (unsupportedVersionData != null) {
      // Simulate unsupported version
      return UserPreferences.defaults();
    }

    _preferences ??= UserPreferences.defaults();
    return _preferences!;
  }

  @override
  Future<void> save(UserPreferences preferences) async {
    saveCount++;
    if (throwOnSave) {
      throw const PreferencesException('Simulated repository write fault');
    }
    _preferences = preferences;
  }

  @override
  Future<UserPreferences> resetToDefaults() async {
    resetCount++;
    final UserPreferences defaults = UserPreferences.defaults();
    await save(defaults);
    return defaults;
  }
}
