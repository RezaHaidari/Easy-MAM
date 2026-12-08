import 'package:easy_mam/app/theme.dart';
import 'package:easy_mam/data/cloud/cloud_api_ai_tokens.dart';
import 'package:easy_mam/data/cloud/cloud_api_manage.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/features/account/account_menu.dart';
import 'package:easy_mam/features/account/connect_ai.dart';
import 'package:easy_mam/features/account/mfa.dart';
import 'package:easy_mam/features/manage/manage_overview.dart';
import 'package:easy_mam/features/manage/manage_page.dart';
import 'package:easy_mam/features/settings/ui_colors.dart';
import 'package:easy_mam/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Ports of the web's unit tests (tests/unit/account-lines.test.ts, bookmarks-stats.test.ts
// "statistics") and the pure parts of Settings, Security, Connect AI and Manage.
void main() {
  group('accountLines', () {
    test('keeps a name, an email and a project that differ', () {
      expect(
        accountLines(displayName: 'Demo Operator', username: 'demo', email: 'demo@example.com', projectName: 'Newsroom'),
        (name: 'Demo Operator', email: 'demo@example.com', project: 'Newsroom'),
      );
    });
    test('says an email once when it is also the name and the project', () {
      expect(
        accountLines(displayName: '', username: 'ada@example.com', email: 'ada@example.com', projectName: 'Ada@Example.com '),
        (name: 'ada@example.com', email: null, project: null),
      );
    });
    test('drops a project named after the email, keeps the email under a real name', () {
      expect(
        accountLines(displayName: 'Ada Lovelace', username: 'ada', email: 'ada@example.com', projectName: 'ada@example.com'),
        (name: 'Ada Lovelace', email: 'ada@example.com', project: null),
      );
    });
    test('drops a personal project named after its owner', () {
      expect(
        accountLines(displayName: '', username: 'reza@example.com', email: 'reza@example.com', projectName: 'reza@example.com Project'),
        (name: 'reza@example.com', email: null, project: null),
      );
      expect(
        accountLines(displayName: 'Ada Lovelace', username: 'ada', email: 'ada@example.com', projectName: "Ada Lovelace's project"),
        (name: 'Ada Lovelace', email: 'ada@example.com', project: null),
      );
      expect(
        accountLines(displayName: 'Ada', username: 'ada', email: 'ada@example.com', projectName: 'Ada Project Archive'),
        (name: 'Ada', email: 'ada@example.com', project: 'Ada Project Archive'),
      );
    });
    test('has no email line on a server that signs in by user name', () {
      expect(
        accountLines(displayName: '', username: 'demo', projectName: 'Project 1'),
        (name: 'demo', email: null, project: 'Project 1'),
      );
    });
  });

  group('statistics', () {
    test('reads a snapshot with defaults for what is missing', () {
      const s = ProjectStatistics({
        'asset_count': 12,
        'storage_size_bytes': 5e9,
        'video_duration_ms': 3600000,
        'calculated_at': '2026-11-24T09:00:00Z',
        'processing': [
          {'job_type': 'Transcode', 'running_job_count': 2},
        ],
      });
      expect(s.assets, 12);
      expect(s.folders, 0);
      expect(s.storageBytes, 5000000000);
      expect(s.videoDuration, const Duration(hours: 1));
      expect(s.calculatedAt, DateTime.utc(2026, 11, 24, 9));
      expect(s.processing.single.jobType, 'Transcode');
      expect(s.processing.single.running, 2);
      expect(s.processing.single.failed, 0);
    });

    test('writes running times in words', () {
      expect(formatTotalDuration(Duration.zero), '0 min');
      expect(formatTotalDuration(const Duration(seconds: 40)), '1 min');
      expect(formatTotalDuration(const Duration(seconds: 20)), '20 s');
      expect(formatTotalDuration(const Duration(minutes: 3)), '3 min');
      expect(formatTotalDuration(const Duration(hours: 12, minutes: 5)), '12 h 5 min');
      expect(formatTotalDuration(const Duration(hours: 2)), '2 h');
      expect(formatTotalDuration(const Duration(hours: 1200)), '1,200 h');
    });

    test('counts with thousands separators', () {
      expect(formatCount(0), '0');
      expect(formatCount(999), '999');
      expect(formatCount(1234), '1,234');
      expect(formatCount(1234567), '1,234,567');
    });
  });

  group('authenticator', () {
    test('formats waits as the web does', () {
      expect(formatWait(45), '45 s');
      expect(formatWait(60), '1:00');
      expect(formatWait(65), '1:05');
    });

    test('says what to do about each failure', () {
      final l10n = AppLocalizationsEn();
      expect(
        mfaErrorMessage(l10n, const CloudException('x', status: 400, code: 'mfa_invalid_code')),
        l10n.secErrInvalidCode,
      );
      expect(mfaErrorMessage(l10n, const CloudException('x', status: 404), load: true), l10n.secErrNoService);
      expect(mfaErrorMessage(l10n, const CloudException('x', status: 503)), l10n.secErrServer(503));
      expect(mfaErrorMessage(l10n, const CloudException('Bad', status: 418)), 'Bad (HTTP 418)');
    });

    test('locks a rate-limited form for the server’s wait, else 10 s', () {
      expect(mfaRetryAt(const CloudException('x', status: 400)), isNull);
      final at = mfaRetryAt(const CloudException('x', status: 429, retryAfter: Duration(seconds: 30)))!;
      expect(at.difference(DateTime.now()).inSeconds, inInclusiveRange(28, 30));
      final fallback = mfaRetryAt(const CloudException('x', status: 429))!;
      expect(fallback.difference(DateTime.now()).inSeconds, inInclusiveRange(8, 10));
    });

    test('reads setup material with its expiry', () {
      final s = MfaSetup.fromJson({
        'manualEntryKey': 'ABCD EFGH',
        'otpAuthUri': 'otpauth://totp/x',
        'expiresAtUtc': '2026-12-02T10:00:00Z',
      });
      expect(s.key, 'ABCD EFGH');
      expect(s.expiresAt, DateTime.utc(2026, 12, 2, 10));
    });
  });

  group('Connect AI', () {
    test('reads tokens; the secret only when created', () {
      final t = ApiToken.fromJson({
        'id': 3,
        'name': 'AI tools (Claude)',
        'scope': 'write',
        'createdAt': '2026-12-01T10:00:00Z',
        'expiresAt': null,
      });
      expect(t.scope, 'write');
      expect(t.expiresAt, isNull);
      expect(t.token, isNull);
      expect(ApiToken.fromJson({'id': 1, 'name': 'n', 'scope': 'odd', 'token': 'emam_x'}).scope, 'read');
    });

    test('builds the setup with the token made here, or a placeholder', () {
      final env = mcpEnv(server: 'https://mam.example.com', project: 7);
      expect(env, {
        'EASY_MAM_API': 'https://mam.example.com',
        'EASY_MAM_UI': 'https://mam.example.com',
        'EASY_MAM_PROJECT': '7',
        'EASY_MAM_TOKEN': 'emam_…',
      });
      expect(mcpEnv(server: 's', token: 'emam_secret')['EASY_MAM_TOKEN'], 'emam_secret');
      expect(mcpEnv(server: 's').containsKey('EASY_MAM_PROJECT'), isFalse);
      expect(
        claudeCodeCommand({'A': '1', 'B': '2'}),
        'claude mcp add easy-mam --env A=1 --env B=2 -- node /path/to/mcp/easy-mam-server/server.mjs',
      );
      expect(mcpConfig({'A': '1'}), contains('"easy-mam"'));
      expect(mcpBase('http://host:8765/mcp'), 'http://host:8765');
      expect(mcpBase('http://host:8765/mcp/'), 'http://host:8765');
      expect(mcpBase('http://host:8765'), 'http://host:8765');
    });
  });

  group('colours', () {
    test('normalizes hex values', () {
      expect(normalizeHex('#ABC'), '#aabbcc');
      expect(normalizeHex(' #A1B2C3 '), '#a1b2c3');
      expect(normalizeHex('red'), isNull);
    });

    test('resolves aliases and mixes against the overrides', () {
      final light = resolveUiColors(Brightness.light);
      expect(light['surface-1'], '#ffffff');
      expect(light['card-bg'], '#ffffff'); // alias of surface-1
      expect(light['selection-border'], light['accent']);
      final custom = resolveUiColors(Brightness.dark, {'accent': '#ff0000', 'surface-1': '#000000'});
      expect(custom['selection-border'], '#ff0000');
      // hit = accent 28 % over surface-1.
      expect(custom['hit'], '#470000');
    });

    test('keeps only known tokens with hex values, per theme', () {
      final p = sanitizeColorPalettes({
        'version': 1,
        'palettes': {
          'dark': {'accent': '#FFF', 'nope': '#000000', 'fg': 'blue'},
          'light': {'surface-0': '#010203'},
        },
      });
      expect(p[Brightness.dark], {'accent': '#ffffff'});
      expect(p[Brightness.light], {'surface-0': '#010203'});
      expect(sanitizeColorPalettes({'version': 2})[Brightness.dark], isEmpty);
    });

    test('applies overrides to the theme, derived tokens following', () {
      final out = applyUiColors(MamColors.dark, {'surface-1': '#102030'});
      expect(out.surface1, const Color(0xFF102030));
      expect(out.cardBg, const Color(0xFF102030)); // card-bg follows surface-1
      expect(out.surface0, MamColors.dark.surface0);
      expect(identical(applyUiColors(MamColors.dark, const {}), MamColors.dark), isTrue);
    });
  });

  test('Manage sections keep the web’s addresses', () {
    expect(ManageSection.presets.id, 'transcode');
    expect(ManageSection.tryParse('transcode'), ManageSection.presets);
    expect(ManageSection.tryParse('ai'), ManageSection.ai);
    expect(ManageSection.tryParse('servers'), isNull);
  });
}
