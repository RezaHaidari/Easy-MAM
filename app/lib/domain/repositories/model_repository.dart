import '../entities/model_descriptor.dart';

class DownloadProgress {
  const DownloadProgress(this.receivedBytes, this.totalBytes, {this.file = ''});
  final int receivedBytes;
  final int totalBytes;
  final String file;
  double? get fraction => totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0, 1).toDouble() : null;
}

class CancelSignal {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// Known models (catalog) and the ones installed on this machine.
abstract interface class ModelRepository {
  Future<List<ModelDescriptor>> catalog();

  /// Installed model folders by model id (built-ins have no folder).
  Future<Map<String, String>> installed();

  Future<void> install(ModelDescriptor model, {void Function(DownloadProgress)? onProgress, CancelSignal? cancel});
  Future<void> remove(String modelId);

  /// Register an existing folder containing model.json; returns its descriptor.
  Future<ModelDescriptor> addFolder(String dir);
}
