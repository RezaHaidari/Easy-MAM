import '../entities/app_settings.dart';

abstract interface class SettingsRepository {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);

  /// Absolute path of the settings file (for "Open settings.json").
  String get location;
}
