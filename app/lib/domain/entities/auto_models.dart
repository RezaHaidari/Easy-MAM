import '../../core/json.dart';
import 'model_descriptor.dart';

/// What decides which models a device gets: how much memory it has (its class: a
/// "6 GB phone"), and how much the system lets the app use (phones and tablets).
class DeviceProfile {
  const DeviceProfile({required this.deviceBytes, this.limitBytes, this.mobile = false});

  /// Physical memory of the device.
  final int deviceBytes;

  /// Memory the system lets the app use; null where there is no per-app limit (desktops).
  final int? limitBytes;
  final bool mobile;

  double get deviceGb => deviceBytes / (1 << 30);
}

/// One row of the catalog's "auto" table: from [minDeviceGb] of memory up, these models
/// (by role) are the best choice. Later rows override earlier ones role by role.
class AutoTier {
  const AutoTier({required this.minDeviceGb, required this.models, this.desktopOnly = false});

  factory AutoTier.fromJson(JsonMap j) => AutoTier(
    minDeviceGb: asDoubleOr(j['min_device_gb'], 0),
    desktopOnly: asBoolOr(j['desktop_only'], false),
    models: {
      for (final e in asJsonMap(j['models']).entries)
        if (ModelRole.parse(e.key) case final role? when e.value is String) role: e.value as String,
    },
  );

  final double minDeviceGb;
  final bool desktopOnly;
  final Map<ModelRole, String> models;
}

List<AutoTier> parseAutoTiers(Object? catalogJson) =>
    [for (final t in asJsonList(asJsonMap(catalogJson)['auto'])) AutoTier.fromJson(asJsonMap(t))]
      ..sort((a, b) => a.minDeviceGb.compareTo(b.minDeviceGb));

/// The best model per role for [device]: the highest tier its memory class reaches, and
/// for each role the best choice of that tier or a lower one that also fits the app's
/// memory limit. Roles nothing fits are left out (e.g. no vision-language model).
Map<ModelRole, String> autoModelPlan(List<AutoTier> tiers, Iterable<ModelDescriptor> catalog, DeviceProfile device) {
  final byId = {for (final m in catalog) m.id: m};
  // Phones report a little less than their nominal size (a "6 GB" phone shows ~5.6 GB).
  final gb = device.deviceGb + 0.5;
  final reached = [
    for (final t in tiers)
      if (gb >= t.minDeviceGb && !(t.desktopOnly && device.mobile)) t,
  ];
  final plan = <ModelRole, String>{};
  for (final role in ModelRole.values) {
    for (final tier in reached.reversed) {
      final id = tier.models[role];
      final model = id == null ? null : byId[id];
      if (model != null && model.fits(device.limitBytes)) {
        plan[role] = id!;
        break;
      }
    }
  }
  return plan;
}
