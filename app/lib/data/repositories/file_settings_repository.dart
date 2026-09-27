import '../../core/app_paths.dart';
import '../../core/json.dart';
import '../../core/json_store.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/repositories/settings_repository.dart';

class FileSettingsRepository implements SettingsRepository {
  FileSettingsRepository(this.paths);
  final AppPaths paths;

  @override
  Future<AppSettings> load() async => AppSettings.fromJson(asJsonMap(await JsonStore(paths.settingsFile).read()));

  @override
  Future<void> save(AppSettings settings) => JsonStore(paths.settingsFile).write(settings.toJson());

  @override
  String get location => paths.settingsFile.path;
}
