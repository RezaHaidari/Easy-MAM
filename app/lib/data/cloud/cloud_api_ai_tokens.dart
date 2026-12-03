import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_client.dart';

/// A personal API token for AI tools (the Easy MAM MCP server, GPT Actions). The secret is in
/// [ApiToken.token] only in the answer to [CloudAiTokensApi.createToken].
class ApiToken {
  const ApiToken({
    required this.id,
    required this.name,
    required this.scope,
    this.createdAt,
    this.expiresAt,
    this.lastUsedAt,
    this.token,
  });

  factory ApiToken.fromJson(JsonMap j) => ApiToken(
    id: asIntOr(j['id'], 0),
    name: '${j['name'] ?? ''}',
    scope: j['scope'] == 'write' ? 'write' : 'read',
    createdAt: DateTime.tryParse('${j['createdAt'] ?? ''}'),
    expiresAt: DateTime.tryParse('${j['expiresAt'] ?? ''}'),
    lastUsedAt: DateTime.tryParse('${j['lastUsedAt'] ?? ''}'),
    token: j['token'] is String ? j['token'] as String : null,
  );

  final int id;
  final String name;

  /// `read` (search and read) or `write` (can also change).
  final String scope;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final DateTime? lastUsedAt;
  final String? token;
}

/// Personal API tokens for AI assistants (Connect AI, Manage → AI & API): `ApiToken/list`,
/// `create`, `revoke/{id}` (the web's `lib/api/ai.ts`). Offered only where Login/Capabilities
/// has `apiTokensEnabled`; should such a server still answer 404, [tokens] is null.
extension CloudAiTokensApi on CloudApi {
  /// The user's tokens; null: this server has no token API yet (404 / 405).
  Future<List<ApiToken>?> tokens() async {
    try {
      return [for (final t in asJsonList(await client.get('ApiToken/list'))) ApiToken.fromJson(asJsonMap(t))];
    } on CloudException catch (e) {
      if (e.status == 404 || e.status == 405) return null;
      rethrow;
    }
  }

  /// A new token valid for [days] (null: no expiry); its secret is in the answer only this once.
  Future<ApiToken> createToken({required String name, required String scope, int? days}) async {
    final t = ApiToken.fromJson(
      asJsonMap(await client.post('ApiToken/create', body: {'name': name, 'scope': scope, 'days': days})),
    );
    if ((t.token ?? '').length < 16) throw const CloudException('The server did not return the token.');
    return t;
  }

  Future<void> revokeToken(int id) => client.post('ApiToken/revoke/$id');
}
