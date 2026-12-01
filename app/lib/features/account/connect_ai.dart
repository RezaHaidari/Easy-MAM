import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../shared/ui/ui.dart';

/// Connect AI (`components/ai/connect-ai.tsx`): personal API tokens and the setup of an AI
/// assistant (Claude, ChatGPT, Gemini) through the MCP server. Opened from the top bar's button
/// and the command palette; only offered where the server has personal API tokens.
// TODO(ws5): the token list (ApiToken/list|create|revoke), the setup snippets and the MCP check.
void openConnectAi(BuildContext context) => unawaited(
  showMamDialog<void>(
    context,
    builder: (context) => MamDialog(
      title: context.l10n.connectAi,
      icon: LucideIcons.bot,
      body: Text(context.l10n.connectAiTip),
    ),
  ),
);
