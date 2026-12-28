import 'package:hive/hive.dart';
import '../models/app_settings.dart';

/// Manages app settings in Hive storage
class SettingsRepository {
  static const String _boxName = 'settings';
  static const String _settingsKey = 'app_settings';
  late Box<AppSettings> _box;

  Future<void> init() async {
    _box = await Hive.openBox<AppSettings>(_boxName);
    if (!_box.containsKey(_settingsKey)) {
      await _box.put(_settingsKey, AppSettings());
    }
  }

  AppSettings get settings =>
      _box.get(_settingsKey) ?? AppSettings();

  Future<void> setThemePreference(ThemePreference pref) async {
    final s = settings;
    s.themePreference = pref;
    await _box.put(_settingsKey, s);
  }

  Future<void> setVaultSyncEnabled(bool enabled) async {
    final s = settings;
    s.vaultSyncEnabled = enabled;
    await _box.put(_settingsKey, s);
  }

  Future<void> setVaultServerUrl(String url) async {
    final s = settings;
    s.vaultServerUrl =
        url.trim().isEmpty ? AppSettings.defaultVaultServerUrl : url.trim();
    await _box.put(_settingsKey, s);
  }

  Future<void> setFeedSyncEnabled(bool enabled) async {
    final s = settings;
    s.feedSyncEnabled = enabled;
    await _box.put(_settingsKey, s);
  }

  Future<void> setFeedSynced(String server, DateTime at) async {
    final s = settings;
    s.feedSyncedServer = server;
    s.feedSyncedAt = at;
    await _box.put(_settingsKey, s);
  }

  Future<void> setDailyPrefetchEnabled(bool enabled) async {
    final s = settings;
    s.dailyPrefetchEnabled = enabled;
    await _box.put(_settingsKey, s);
  }
}
