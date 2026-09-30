import '../../core/json.dart';

enum ModelRole {
  frameEncoder('frame_encoder'),
  verifier('verifier'),
  transcriber('transcriber'),
  segmenter('segmenter'),
  shotDetector('shot_detector');

  const ModelRole(this.id);
  final String id;

  static ModelRole? parse(String? id) => ModelRole.values.where((r) => r.id == id).firstOrNull;
}

enum ModelSource { download, export, builtin }

class ModelFile {
  const ModelFile({required this.path, required this.url, this.sha256, this.sizeBytes});
  factory ModelFile.fromJson(JsonMap j) => ModelFile(
    path: j['path'] as String,
    url: j['url'] as String,
    sha256: asStringOrNull(j['sha256']),
    sizeBytes: j['size_bytes'] is num ? (j['size_bytes'] as num).toInt() : null,
  );
  final String path;
  final String url;
  final String? sha256;
  final int? sizeBytes;
}

/// A model as described by the catalog (config/models.catalog.json) or by a
/// model folder's model.json.
class ModelDescriptor {
  const ModelDescriptor({
    required this.id,
    required this.name,
    required this.role,
    required this.backend,
    required this.spec,
    this.description = '',
    this.licenseName = '',
    this.licenseStatus = 'ok',
    this.hardware = '',
    this.sizeBytes = 0,
    this.minMemoryMb = 0,
    this.recommended = false,
    this.source = ModelSource.download,
    this.files = const [],
    this.exportCommand,
  });

  factory ModelDescriptor.fromJson(JsonMap j) {
    final source = asJsonMap(j['source']);
    final license = j['license'];
    return ModelDescriptor(
      id: j['id'] as String,
      name: j['name'] as String? ?? j['id'] as String,
      role: ModelRole.parse(j['role'] as String?) ?? ModelRole.frameEncoder,
      backend: j['backend'] as String? ?? '',
      description: j['description'] as String? ?? '',
      licenseName: license is Map ? (license['name'] as String? ?? '') : (license as String? ?? ''),
      licenseStatus: license is Map ? (license['status'] as String? ?? 'ok') : 'ok',
      hardware: j['hardware'] as String? ?? '',
      sizeBytes: asIntOr(j['size_bytes'], 0),
      minMemoryMb: asIntOr(j['min_memory_mb'], 0),
      recommended: asBoolOr(j['recommended'], false),
      source:
          ModelSource.values.asNameMap()[source['type']] ??
          (j['backend'] == 'histogram' ? ModelSource.builtin : ModelSource.download),
      files: asJsonList(source['files']).map((f) => ModelFile.fromJson(asJsonMap(f))).toList(growable: false),
      exportCommand: asStringOrNull(source['export']),
      spec: j,
    );
  }

  /// Memory the app must be allowed to use for this model to run well (0: any). Phones
  /// and tablets limit each app well below their installed memory.
  final int minMemoryMb;

  final String id;
  final String name;
  final ModelRole role;
  final String backend;
  final String description;
  final String licenseName;

  /// "ok" or "review" (license must be checked before commercial use).
  final String licenseStatus;
  final String hardware;
  final int sizeBytes;
  final bool recommended;
  final ModelSource source;
  final List<ModelFile> files;
  final String? exportCommand;

  /// The raw entry; written as model.json when installed.
  final JsonMap spec;

  bool get isBuiltin => source == ModelSource.builtin;
  bool get isDownloadable => source == ModelSource.download && files.isNotEmpty;

  /// model.json content for an installed copy (install details stripped).
  JsonMap get manifest => {...spec}..remove('source');
}

extension DeviceFit on ModelDescriptor {
  /// Whether the model runs within [limitBytes], the memory the system lets the app use
  /// (null on desktops, where everything is offered).
  bool fits(int? limitBytes) => limitBytes == null || minMemoryMb == 0 || (minMemoryMb << 20) <= limitBytes;
}

/// The model to recommend for [role]: the catalog's choice where it fits the device, else
/// the largest model that does (usually the most capable one it can run).
String? recommendedModelId(Iterable<ModelDescriptor> catalog, ModelRole role, int? limitBytes) {
  final forRole = catalog.where((m) => m.role == role).toList();
  final preferred = forRole.where((m) => m.recommended).firstOrNull;
  if (preferred != null && preferred.fits(limitBytes)) return preferred.id;
  final fitting = forRole.where((m) => m.fits(limitBytes)).toList()..sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
  return fitting.firstOrNull?.id;
}
