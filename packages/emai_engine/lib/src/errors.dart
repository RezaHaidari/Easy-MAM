/// An error reported by the native core, with a stable machine-readable [code]
/// (`invalid_argument`, `not_found`, `io`, `decode`, `model`, `unsupported`,
/// `not_indexed`, `cancelled`, `internal`).
class EmaiException implements Exception {
  const EmaiException(this.code, this.message);

  final String code;
  final String message;

  bool get isCancelled => code == 'cancelled';
  bool get isNotIndexed => code == 'not_indexed';

  static EmaiException fromJson(Map<String, dynamic> json) =>
      EmaiException(json['code'] as String? ?? 'internal', json['message'] as String? ?? 'unknown error');

  @override
  String toString() => 'EmaiException($code): $message';
}
