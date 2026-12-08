import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../shared/ui/ui.dart';

/// The public legal policies, each a section of the legal page (the web's `/legal/`). The
/// copy is the store's legal text, in English as on the web.
enum Policy {
  terms('terms-of-service', 'Terms of Service'),
  refund('refund-policy', 'Refund Policy'),
  privacy('privacy-policy', 'Privacy Policy');

  const Policy(this.id, this.title);

  /// The section's anchor on the web (`/legal/#refund-policy`), and its `section=` here.
  final String id;
  final String title;

  static Policy? byId(String? id) => values.where((p) => p.id == id).firstOrNull;
}

/// Where the legal page was opened from, so Back returns there (the web's `?from=`).
enum PolicySource { login, about, help }

/// The address of the legal page, at [policy], opened from [from].
String legalLocation({Policy? policy, PolicySource from = PolicySource.login}) => Uri(
  path: '/legal',
  queryParameters: {
    if (from != PolicySource.login) 'from': from.name,
    if (policy != null) 'section': policy.id,
  },
).toString();

/// The three policies as links (the web's `PolicyLinks`): under sign-in, in About, and beside
/// the policies on the legal page, where [onSelect] scrolls to one instead.
class PolicyLinks extends StatelessWidget {
  const PolicyLinks({
    super.key,
    this.from = PolicySource.login,
    this.onSelect,
    this.vertical = false,
    this.center = false,
    this.fontSize,
  });

  final PolicySource from;
  final ValueChanged<Policy>? onSelect;
  final bool vertical;
  final bool center;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final links = [
      for (final p in Policy.values)
        _PolicyLink(
          title: p.title,
          fontSize: fontSize ?? MamType.sm,
          onTap: () => onSelect != null ? onSelect!(p) : context.go(legalLocation(policy: p, from: from)),
        ),
    ];
    return Semantics(
      container: true,
      label: 'Legal policies',
      child: vertical
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, l) in links.indexed) ...[if (i > 0) const SizedBox(height: 12), l],
              ],
            )
          : Wrap(
              alignment: center ? WrapAlignment.center : WrapAlignment.start,
              spacing: 16,
              runSpacing: 8,
              children: links,
            ),
    );
  }
}

class _PolicyLink extends StatefulWidget {
  const _PolicyLink({required this.title, required this.fontSize, required this.onTap});
  final String title;
  final double fontSize;
  final VoidCallback onTap;

  @override
  State<_PolicyLink> createState() => _PolicyLinkState();
}

class _PolicyLinkState extends State<_PolicyLink> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      link: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Text(
            widget.title,
            style: TextStyle(
              fontSize: widget.fontSize,
              color: _hover ? c.accent : c.fgMuted,
              decoration: TextDecoration.underline,
              decorationColor: c.lineStrong,
            ),
          ),
        ),
      ),
    );
  }
}

/// The legal policies (the web's `/legal/` page): Terms of Service, Refund Policy and Privacy
/// Policy on one page, opened without signing in, with Back to where it was opened from.
class LegalPage extends StatefulWidget {
  const LegalPage({super.key, this.policy, this.from = PolicySource.login});

  /// The policy scrolled to when the page opens.
  final Policy? policy;
  final PolicySource from;

  @override
  State<LegalPage> createState() => _LegalPageState();
}

class _LegalPageState extends State<LegalPage> {
  final _keys = {for (final p in Policy.values) p: GlobalKey()};
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    if (widget.policy case final p?) WidgetsBinding.instance.addPostFrameCallback((_) => _show(p, animate: false));
  }

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  void _show(Policy p, {bool animate = true}) {
    final at = _keys[p]!.currentContext;
    if (at == null || !mounted) return;
    unawaited(
      Scrollable.ensureVisible(at, duration: animate ? const Duration(milliseconds: 250) : Duration.zero),
    );
  }

  void _back() => context.go(switch (widget.from) {
    PolicySource.about => '/settings/about',
    PolicySource.help => '/help',
    PolicySource.login => '/login',
  });

  /// [text] with `**bold**` and `[links](href)`: a `#policy-id` link scrolls to that policy,
  /// any other opens outside the app.
  List<InlineSpan> _spans(String text, TextStyle link) {
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in RegExp(r'\*\*(.+?)\*\*|\[(.+?)\]\((.+?)\)').allMatches(text)) {
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
      if (m[1] != null) {
        spans.add(TextSpan(text: m[1], style: const TextStyle(fontWeight: FontWeight.w600)));
      } else {
        final href = m[3]!;
        final r = TapGestureRecognizer()
          ..onTap = () {
            if (href.startsWith('#')) {
              if (Policy.byId(href.substring(1)) case final p?) _show(p);
            } else {
              unawaited(launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication));
            }
          };
        _recognizers.add(r);
        spans.add(TextSpan(text: m[2], style: link, recognizer: r, mouseCursor: SystemMouseCursors.click));
      }
      at = m.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final wide = MediaQuery.sizeOf(context).width >= 768;
    final body = TextStyle(fontSize: MamType.lg, height: 1.6, color: c.fg);
    final link = TextStyle(color: c.accent, decoration: TextDecoration.underline, decorationColor: c.accent);

    Widget section(Policy p, List<String> items, {required bool numbered}) => Column(
      key: _keys[p],
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            p.title,
            style: TextStyle(fontSize: MamType.xxl, fontWeight: FontWeight.w600, color: c.fg),
          ),
        ),
        const SizedBox(height: 4),
        Text('Last updated: December 2, 2026', style: TextStyle(fontSize: MamType.md, color: c.fgMuted)),
        const SizedBox(height: 20),
        for (final (i, item) in items.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: Text(numbered ? '${i + 1}.' : '•', style: body.copyWith(color: c.fgMuted)),
                ),
                Expanded(child: Text.rich(TextSpan(children: _spans(item, link)), style: body)),
              ],
            ),
          ),
      ],
    );

    final policies = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            section(Policy.terms, _terms, numbered: true),
            Divider(height: 48, color: c.line),
            section(Policy.refund, _refund, numbered: false),
            Divider(height: 48, color: c.line),
            section(Policy.privacy, _privacy, numbered: true),
          ],
        ),
      ),
    );
    final title = Text(
      'Legal policies',
      style: TextStyle(fontSize: MamType.xl, fontWeight: FontWeight.w600, color: c.fg),
    );
    final index = PolicyLinks(onSelect: _show, vertical: wide);

    return Scaffold(
      backgroundColor: c.surface0,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: c.surface0,
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1152),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: wide ? 40 : 24, vertical: 12),
                    child: Row(
                      children: [
                        Image.asset('assets/brand/logo.png', width: 28, height: 28, filterQuality: FilterQuality.medium),
                        const SizedBox(width: 8),
                        Text(
                          'Easy MAM',
                          style: TextStyle(fontSize: MamType.lg, fontWeight: FontWeight.w600, color: c.fg),
                        ),
                        const Spacer(),
                        MamButton(label: 'Back', icon: LucideIcons.arrowLeft, variant: MamButtonVariant.ghost, onPressed: _back),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1152),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: wide ? 40 : 24, vertical: wide ? 48 : 32),
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 192,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [title, const SizedBox(height: 16), index],
                                  ),
                                ),
                                const SizedBox(width: 48),
                                Expanded(
                                  child: Align(alignment: AlignmentDirectional.topStart, child: policies),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [title, const SizedBox(height: 16), index, const SizedBox(height: 32), policies],
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _terms = [
  '**Who we are.** Easy Media Suite is a brand of EMS BROADCAST TECHNOLOGY LLC, a Nevada limited liability company, 1205 Bainberry Ridge Ln, Las Vegas, NV 89144, USA ("we", "us"). These Terms govern your purchase and use of the software, licences, subscriptions and cloud services we offer through this store (the "Products"). By creating an account or purchasing, you agree to these Terms.',
  "**The Products.** We offer professional broadcast and media software, including media asset management, playout, newsroom and streaming tools, as software licences or cloud subscriptions. Each Product's features, limits and price are shown on its product page. Additional terms for a specific Product may be shown on its page and apply together with these Terms.",
  '**Accounts.** You must provide accurate information, keep your credentials secure and are responsible for all activity under your account. You must be at least 18 years old or have legal capacity to enter into a contract.',
  '**Plans, billing and renewal.** Paid plans are monthly subscriptions that renew automatically until cancelled. Prices are shown in USD and may change; we will give notice before a change applies to your next renewal. Our order process is conducted by our online reseller Paddle.com, who is the Merchant of Record for all orders. Paddle handles payment, invoicing, taxes and refunds and its [Checkout Buyer Terms](https://www.paddle.com/legal/buyer-terms) apply to your purchase.',
  '**Cancellation.** You can cancel at any time from your account or by emailing us. Cancellation takes effect at the end of the current billing period, and you keep access until then.',
  '**Refunds.** See our [Refund Policy](#refund-policy).',
  '**Licence.** We grant you a limited, non-exclusive, non-transferable licence to use the Services for your internal business purposes during your subscription, within your plan limits. We keep all rights in the software, brand and technology.',
  '**Your content.** You keep ownership of the media and data you upload. You give us the limited right to store, process, transcode and display it only to provide the Services. You confirm that you own or have the rights to everything you upload.',
  '**Acceptable use.** You must not upload unlawful or infringing content, malware, or content you have no rights to; attempt to break, reverse engineer or overload the Services; share your account beyond your plan limits; or use the Services for surveillance or to harm others. We may suspend accounts that violate these rules.',
  '**Availability and support.** We aim for reliable service but do not guarantee uninterrupted availability. Support is available at [info@easymediasuite.com](mailto:info@easymediasuite.com).',
  '**Termination.** We may suspend or terminate access for breach of these Terms or non-payment. After termination you may request an export of your content within 30 days, after which we may delete it.',
  '**Disclaimer and liability.** The Services are provided "as is". To the extent allowed by law, we are not liable for indirect or consequential damages, and our total liability is limited to the amount you paid in the 12 months before the claim.',
  '**Changes.** We may update these Terms; continued use after the update means you accept them.',
  '**Governing law.** These Terms are governed by the laws of the State of Nevada, USA, without regard to conflict of law rules.',
  '**Contact.** EMS BROADCAST TECHNOLOGY LLC, [info@easymediasuite.com](mailto:info@easymediasuite.com).',
];

const _refund = [
  'If you are not satisfied, you can request a full refund of your first subscription payment within 14 days of purchase.',
  'Renewal payments are not refundable after the renewal date, but you may cancel at any time to stop future charges. If you were charged for a renewal by mistake, contact us within 14 days of the charge.',
  "To request a refund, email [info@easymediasuite.com](mailto:info@easymediasuite.com) with your order email, or use Paddle's order management (the link is in your receipt). Orders are processed by Paddle.com, our Merchant of Record, and refunds are issued to the original payment method, usually within 5 to 10 business days.",
  'We may decline refunds in cases of abuse or violation of our Terms.',
];

const _privacy = [
  '**Controller.** EMS BROADCAST TECHNOLOGY LLC (Easy Media Suite), 1205 Bainberry Ridge Ln, Las Vegas, NV 89144, USA, [info@easymediasuite.com](mailto:info@easymediasuite.com).',
  '**Data we collect.** Account data (name, email, company, phone, billing country), usage and technical data (log data, IP address, device and browser information), and the media files and metadata you upload.',
  "**Payment data.** Payments are processed by Paddle.com as Merchant of Record. We do not store your card details. [Paddle's privacy policy](https://www.paddle.com/legal/privacy) applies to payment data.",
  '**How we use data.** To provide and secure the Services, process orders, give support, send service messages, and improve the product. We do not sell your personal data.',
  '**Sharing.** Only with service providers that help us operate the Services (such as hosting, email and Paddle), when required by law, or with your consent.',
  '**Your content.** We process the media you upload only to provide the Services to you.',
  '**Retention.** We keep data while your account is active and for as long as needed for legal and accounting reasons. You can ask us to delete your data.',
  '**Your rights.** Depending on where you live you may have the right to access, correct, delete or export your data and to object to processing. Contact [info@easymediasuite.com](mailto:info@easymediasuite.com).',
  '**Security.** We use reasonable technical and organizational measures to protect data.',
  '**International transfers.** Data may be processed in the United States and other countries where our providers operate.',
  '**Changes.** We will update this page when practices change.',
];
