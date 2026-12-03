import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_api_ai_tokens.dart';
import '../../data/cloud/cloud_client.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../settings/settings_controller.dart';
import '../settings/widgets/settings_frame.dart' show rem;

/// Connect AI (`components/ai/connect-ai.tsx`): one place to let ChatGPT, Claude or Gemini
/// work with this library through the Easy MAM MCP server: a personal token, then a ready
/// setup per client. Opened from the top bar's button and the command palette, and shown in
/// Manage → AI & API; both only where the server issues personal tokens.
///
/// The setup carries the token made here, or a placeholder: never the app's own session token.
void openConnectAi(BuildContext context) => unawaited(
  showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: context.l10n.close,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: MamMotion.of(context, MamMotion.slide),
    pageBuilder: (context, _, _) => const ConnectAiSheet(),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0.06, 0),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOut)).animate(animation),
        child: child,
      ),
    ),
  ),
);

/// The web's `Sheet side="end"` at `w-[min(520px,94vw)]`: the title band, then [ConnectAi].
class ConnectAiSheet extends StatelessWidget {
  const ConnectAiSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final size = MediaQuery.sizeOf(context);
    final width = size.width * 0.94 < 520 ? size.width * 0.94 : 520.0;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: SizedBox(
        width: width,
        height: size.height,
        child: Material(
          color: c.surface1,
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: c.lineStrong)),
              boxShadow: c.shadowPop,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: rem(context, 40),
                  padding: EdgeInsetsDirectional.only(start: rem(context, 12), end: rem(context, 4)),
                  decoration: BoxDecoration(
                    color: c.surface2,
                    border: Border(bottom: BorderSide(color: c.line)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.l10n.caiTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                        ),
                      ),
                      IconButton(
                        tooltip: context.l10n.close,
                        iconSize: rem(context, 16),
                        constraints: BoxConstraints.tightFor(width: rem(context, 32), height: rem(context, 32)),
                        padding: EdgeInsets.zero,
                        color: c.fgFaint,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(LucideIcons.x),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(padding: EdgeInsets.all(rem(context, 16)), child: const ConnectAi()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The user's personal API tokens; null: this server has no token API.
final apiTokensProvider = FutureProvider.autoDispose<List<ApiToken>?>((ref) {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  return ref.read(cloudApiProvider).tokens();
});

enum AiClient { claude, chatgpt, gemini }

/// Where the MCP server runs in HTTP mode, kept on this device.
const mcpUrlKey = 'ai.mcpUrl';

/// The environment the Easy MAM MCP server is started with.
Map<String, String> mcpEnv({required String server, int? project, String? token}) => {
  'EASY_MAM_API': server,
  'EASY_MAM_UI': server,
  if (project != null) 'EASY_MAM_PROJECT': '$project',
  'EASY_MAM_TOKEN': token ?? 'emam_…',
};

/// The Claude Desktop / Gemini CLI configuration (`mcpServers`).
String mcpConfig(Map<String, String> env) => const JsonEncoder.withIndent('  ').convert({
  'mcpServers': {
    'easy-mam': {
      'command': 'node',
      'args': ['/path/to/mcp/easy-mam-server/server.mjs'],
      'env': env,
    },
  },
});

/// `claude mcp add …` for Claude Code.
String claudeCodeCommand(Map<String, String> env) =>
    'claude mcp add easy-mam ${env.entries.map((e) => '--env ${e.key}=${e.value}').join(' ')} -- node /path/to/mcp/easy-mam-server/server.mjs';

/// The MCP server's address without its `/mcp` path (for /health and /openapi.json).
String mcpBase(String url) => url.replaceFirst(RegExp(r'/mcp/?$'), '');

/// The setup itself; used in the sheet and in Manage → AI & API.
class ConnectAi extends ConsumerStatefulWidget {
  const ConnectAi({super.key, this.httpClient});

  /// For the MCP check (tests).
  final http.Client? httpClient;

  @override
  ConsumerState<ConnectAi> createState() => _ConnectAiState();
}

enum _Health { idle, ok, fail, testing }

class _ConnectAiState extends ConsumerState<ConnectAi> {
  var _client = AiClient.claude;
  var _scope = 'read';
  String? _secret;
  var _making = false;
  late final TextEditingController _mcp;
  var _health = _Health.idle;

  @override
  void initState() {
    super.initState();
    final stored = ref.read(settingsProvider).extra[mcpUrlKey];
    _mcp = TextEditingController(
      text: stored is String && stored.isNotEmpty ? stored : '${ref.read(cloudClientProvider).server}/mcp',
    );
  }

  @override
  void dispose() {
    _mcp.dispose();
    super.dispose();
  }

  void _say(String title, [String? detail]) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(detail == null ? title : '$title: $detail')));

  Future<void> _make() async {
    final l10n = context.l10n;
    setState(() => _making = true);
    final name = switch (_client) {
      AiClient.chatgpt => 'ChatGPT',
      AiClient.claude => 'Claude',
      AiClient.gemini => 'Gemini',
    };
    try {
      final t = await ref.read(cloudApiProvider).createToken(name: 'AI tools ($name)', scope: _scope, days: 90);
      if (!mounted) return;
      setState(() => _secret = t.token);
      ref.invalidate(apiTokensProvider);
    } on CloudException catch (e) {
      if (mounted) _say(l10n.caiCreateFailed, e.message);
    } finally {
      if (mounted) setState(() => _making = false);
    }
  }

  Future<void> _revoke(ApiToken t) async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.caiRevokeTitle,
      message: l10n.caiRevokeBody,
      confirmLabel: l10n.caiRevoke,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(cloudApiProvider).revokeToken(t.id);
      ref.invalidate(apiTokensProvider);
    } on CloudException catch (e) {
      if (mounted) _say(l10n.caiRevokeFailed, e.message);
    }
  }

  void _setMcp(String v) {
    setState(() => _health = _Health.idle);
    unawaited(
      ref.read(settingsProvider.notifier).update((s) => s.copyWith(extra: {...s.extra, mcpUrlKey: v})),
    );
  }

  Future<void> _test() async {
    setState(() => _health = _Health.testing);
    final client = widget.httpClient ?? http.Client();
    try {
      final res = await client
          .get(Uri.parse('${mcpBase(_mcp.text.trim())}/health'), headers: {'Cache-Control': 'no-store'})
          .timeout(const Duration(seconds: 10));
      if (mounted) setState(() => _health = res.statusCode >= 200 && res.statusCode < 300 ? _Health.ok : _Health.fail);
    } on Object {
      if (mounted) setState(() => _health = _Health.fail);
    } finally {
      if (widget.httpClient == null) client.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final tokens = ref.watch(apiTokensProvider);
    final server = ref.watch(cloudClientProvider).server;
    final project = ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    final env = mcpEnv(server: server, project: project, token: _secret);
    final caps = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.fgFaint);
    Widget heading(IconData icon, String text) => Row(
      children: [
        Icon(icon, size: rem(context, 14), color: c.fgFaint),
        SizedBox(width: rem(context, 6)),
        Text(text, style: caps),
      ],
    );
    final radius = BorderRadius.circular(6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.caiIntro, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted, height: 1.45)),
        SizedBox(height: rem(context, 16)),
        Semantics(
          container: true,
          label: l10n.caiToken,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading(LucideIcons.keyRound, l10n.caiStepToken),
              SizedBox(height: rem(context, 8)),
              if (tokens case AsyncData(value: null))
                Container(
                  padding: EdgeInsets.all(rem(context, 10)),
                  decoration: BoxDecoration(
                    color: c.surface2,
                    borderRadius: radius,
                    border: Border.all(color: c.line),
                  ),
                  child: Text(l10n.caiNoTokenApi, style: TextStyle(fontSize: MamType.xs, color: c.fgMuted)),
                )
              else ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      label: l10n.caiAccess,
                      child: MamSegmented<String>(
                        segments: [
                          MamSegment(value: 'read', label: l10n.caiSearchRead),
                          MamSegment(value: 'write', label: l10n.caiCanChange),
                        ],
                        selected: _scope,
                        onChanged: (v) => setState(() => _scope = v),
                      ),
                    ),
                    MamButton.primary(
                      label: l10n.caiCreate,
                      icon: LucideIcons.keyRound,
                      size: MamButtonSize.sm,
                      onPressed: _making ? null : () => unawaited(_make()),
                    ),
                  ],
                ),
                if (_secret != null) ...[
                  SizedBox(height: rem(context, 8)),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: EdgeInsets.all(rem(context, 8)),
                      decoration: BoxDecoration(
                        color: c.readyBg,
                        borderRadius: radius,
                        border: Border.all(color: c.ready.withValues(alpha: 0.5)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.caiCopyNow, style: TextStyle(fontSize: MamType.xs, color: c.fg)),
                          SizedBox(height: rem(context, 4)),
                          SelectableText(_secret!, style: MamType.mono(size: MamType.xs, color: c.fg)),
                        ],
                      ),
                    ),
                  ),
                ],
                if (tokens.value case final list? when list.isNotEmpty) ...[
                  SizedBox(height: rem(context, 8)),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(color: c.line),
                    ),
                    child: Column(
                      children: [
                        for (final (i, t) in list.indexed)
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: rem(context, 8), vertical: rem(context, 6)),
                            decoration: BoxDecoration(
                              border: i == 0 ? null : Border(top: BorderSide(color: c.line)),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    t.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: MamType.xs, color: c.fg),
                                  ),
                                ),
                                SizedBox(width: rem(context, 8)),
                                Text(
                                  t.scope == 'write' ? l10n.caiScopeWrite : l10n.caiScopeRead,
                                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                                ),
                                SizedBox(width: rem(context, 8)),
                                Text(
                                  t.expiresAt == null
                                      ? l10n.caiNoExpiry
                                      : l10n.caiUntil(formatDateTime(t.expiresAt!.toLocal(), seconds: false)),
                                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                                ),
                                SizedBox(width: rem(context, 8)),
                                MamButton.icon(
                                  icon: LucideIcons.trash2,
                                  tooltip: l10n.caiRevokeName(t.name),
                                  variant: MamButtonVariant.ghost,
                                  size: MamButtonSize.xs,
                                  onPressed: () => unawaited(_revoke(t)),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        SizedBox(height: rem(context, 16)),
        Semantics(
          container: true,
          label: l10n.caiSetup,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading(LucideIcons.bot, l10n.caiStepAssistant),
              SizedBox(height: rem(context, 8)),
              Row(
                children: [
                  for (final (i, a) in AiClient.values.indexed) ...[
                    if (i > 0) SizedBox(width: rem(context, 4)),
                    _ClientTab(
                      label: switch (a) {
                        AiClient.claude => 'Claude',
                        AiClient.chatgpt => 'ChatGPT',
                        AiClient.gemini => 'Gemini',
                      },
                      on: _client == a,
                      onTap: () => setState(() => _client = a),
                    ),
                  ],
                ],
              ),
              SizedBox(height: rem(context, 8)),
              ...switch (_client) {
                AiClient.claude => [
                  Snippet(label: l10n.caiClaudeDesktop, text: mcpConfig(env)),
                  SizedBox(height: rem(context, 8)),
                  Snippet(label: l10n.caiClaudeCode, text: claudeCodeCommand(env)),
                ],
                AiClient.chatgpt => [
                  MamField(
                    label: l10n.caiMcpAddress,
                    hint: l10n.caiMcpHint,
                    stacked: true,
                    child: Row(
                      children: [
                        Expanded(
                          child: MamInput(
                            controller: _mcp,
                            mono: true,
                            fontSize: MamType.xs,
                            semanticLabel: l10n.caiMcpAddress,
                            onChanged: _setMcp,
                          ),
                        ),
                        SizedBox(width: rem(context, 8)),
                        MamButton(
                          label: l10n.caiTest,
                          icon: LucideIcons.plugZap,
                          size: MamButtonSize.sm,
                          onPressed: _health == _Health.testing ? null : () => unawaited(_test()),
                        ),
                      ],
                    ),
                  ),
                  if (_health == _Health.ok) ...[
                    SizedBox(height: rem(context, 8)),
                    Text(l10n.caiMcpOk, style: TextStyle(fontSize: MamType.xs, color: c.ready)),
                  ],
                  if (_health == _Health.fail) ...[
                    SizedBox(height: rem(context, 8)),
                    Text(l10n.caiMcpFail, style: TextStyle(fontSize: MamType.xs, color: c.danger)),
                  ],
                  SizedBox(height: rem(context, 8)),
                  ValueListenableBuilder(
                    valueListenable: _mcp,
                    builder: (context, v, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Snippet(label: l10n.caiChatGpt, text: v.text),
                        SizedBox(height: rem(context, 8)),
                        Snippet(label: l10n.caiCustomGpt, text: '${mcpBase(v.text)}/openapi.json'),
                      ],
                    ),
                  ),
                ],
                AiClient.gemini => [Snippet(label: l10n.caiGemini, text: mcpConfig(env))],
              },
              SizedBox(height: rem(context, 8)),
              Text(l10n.caiExample, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
            ],
          ),
        ),
      ],
    );
  }
}

class _ClientTab extends StatefulWidget {
  const _ClientTab({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_ClientTab> createState() => _ClientTabState();
}

class _ClientTabState extends State<_ClientTab> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      button: true,
      selected: widget.on,
      label: widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            height: rem(context, 32),
            padding: EdgeInsets.symmetric(horizontal: rem(context, 12)),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.on ? c.accent : c.surface3,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: MamType.sm,
                color: widget.on ? Colors.white : (_hover ? c.fg : c.fgMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A labelled block of text to copy (a setup snippet).
class Snippet extends StatefulWidget {
  const Snippet({super.key, required this.label, required this.text});

  final String label;
  final String text;

  @override
  State<Snippet> createState() => _SnippetState();
}

class _SnippetState extends State<Snippet> {
  var _done = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(widget.label, style: TextStyle(fontSize: MamType.xs, color: c.fgMuted)),
            ),
            MamButton(
              label: _done ? l10n.copied : l10n.caiCopy,
              icon: _done ? LucideIcons.check : LucideIcons.copy,
              size: MamButtonSize.xs,
              variant: MamButtonVariant.ghost,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: widget.text));
                if (!mounted) return;
                setState(() => _done = true);
                _reset?.cancel();
                _reset = Timer(const Duration(milliseconds: 1500), () {
                  if (mounted) setState(() => _done = false);
                });
              },
            ),
          ],
        ),
        SizedBox(height: rem(context, 4)),
        Container(
          constraints: BoxConstraints(maxHeight: rem(context, 192)),
          padding: EdgeInsets.all(rem(context, 8)),
          decoration: BoxDecoration(
            color: c.surface3,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: c.line),
          ),
          child: SingleChildScrollView(
            child: SelectableText(widget.text, style: MamType.mono(size: MamType.xs, color: c.fg)),
          ),
        ),
      ],
    );
  }
}
