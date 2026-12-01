import 'cloud_api.dart';

/// Personal API tokens for AI assistants (Connect AI, Manage → AI & API): `ApiToken/list`, `create`, `revoke/{id}`.
// TODO(ws5): the token endpoints (offered only when Login/Capabilities has apiTokensEnabled).
extension CloudAiTokensApi on CloudApi {}
