import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_search.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_models.dart';
import '../../app/providers.dart' show platformServicesProvider;
import '../../shared/ui/results/result_asset.dart' show formatDateTime, smpte;
import '../../shared/ui/results/result_cards.dart' show formatBytesWeb;
import '../../shared/ui/results/workspace.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_results.dart';
import '../people/face_data.dart' show showToast, ToastVariant;
import 'sheet_pdf.dart';

/// What the contact sheet shows: handed over in memory by the screen that opened it.
final contactSheetProvider = NotifierProvider<ContactSheetSource, ({String title, List<CloudAsset> assets})>(
  ContactSheetSource.new,
);

class ContactSheetSource extends Notifier<({String title, List<CloudAsset> assets})> {
  @override
  ({String title, List<CloudAsset> assets}) build() => (title: '', assets: const []);

  void set(String title, List<CloudAsset> assets) => state = (title: title, assets: assets);
}

/// Most pictures on one contact sheet.
const sheetLimit = 500;

/// Opens a contact sheet of [assets] (a selection or the results on screen).
void openContactSheet(BuildContext context, WidgetRef ref, String title, List<CloudAsset> assets) {
  ref.read(contactSheetProvider.notifier).set(title, assets.take(sheetLimit).toList());
  context.go('/contact-sheet');
}

enum _Field { name, date, duration, size, rating, tags, description }

const _papers = ['A4 portrait', 'A4 landscape', 'letter portrait', 'letter landscape'];
const _defaultFields = [_Field.name, _Field.date, _Field.duration, _Field.size, _Field.rating];

/// A printable page of thumbnails with their names and facts (`/contact-sheet`, the web's
/// `components/contact-sheet/contact-sheet.tsx`), for a selection, the results on screen or a
/// folder (`/contact-sheet?bin=12`). Print, or save as PDF.
class ContactSheetPage extends ConsumerStatefulWidget {
  const ContactSheetPage({super.key});

  @override
  ConsumerState<ContactSheetPage> createState() => _ContactSheetPageState();
}

class _ContactSheetPageState extends ConsumerState<ContactSheetPage> {
  int? _bin;
  bool _folderPending = false;
  List<CloudAsset> _folderAssets = const [];
  int _folderTotal = 0;
  String _folderName = '';
  final _tags = <int, List<String>>{};
  bool _readingTags = false;
  bool _printing = false;
  final _now = DateTime.now();
  final _sheet = GlobalKey();
  final _rowKeys = <GlobalKey>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bin = int.tryParse(GoRouterState.of(context).uri.queryParameters['bin'] ?? '');
    final next = bin == null || bin == 0 ? null : bin;
    if (next == _bin && (next == null || _folderPending || _folderAssets.isNotEmpty)) return;
    _bin = next;
    if (next != null) unawaited(_loadFolder(next));
  }

  /// The assets of one folder (not its subfolders), page by page, up to the limit.
  Future<void> _loadFolder(int bin) async {
    setState(() => _folderPending = true);
    final api = ref.read(cloudApiProvider);
    final out = <CloudAsset>[];
    var total = 0;
    try {
      for (var index = 0; out.length < sheetLimit; index++) {
        final page = await api.searchStructured(const {}, index: index, limit: 100, parentBin: bin);
        total = page.total;
        out.addAll(page.items.where((a) => a.binId == bin));
        if (page.items.length < 100 || out.length >= total) break;
      }
      final bins = await api.binsById([bin]).catchError((Object _) => <CloudBin>[]);
      if (!mounted || bin != _bin) return;
      setState(() {
        _folderAssets = out.take(sheetLimit).toList();
        _folderTotal = total;
        _folderName = bins.firstOrNull?.name ?? '';
        _folderPending = false;
      });
    } on Object catch (_) {
      if (mounted) setState(() => _folderPending = false);
    }
  }

  List<_Field> _fields(Workspace ws) {
    final raw = ws.value('contactSheet.fields');
    if (raw == null) return _defaultFields;
    return [for (final f in raw.split(',')) ?_Field.values.asNameMap()[f]];
  }

  int _cols(Workspace ws) => int.tryParse(ws.value('contactSheet.cols') ?? '') ?? 4;
  String _paper(Workspace ws) => ws.value('contactSheet.paper') ?? _papers.first;

  /// Tags of every asset on the sheet, read a few at a time while the option is on.
  Future<void> _readTags(List<CloudAsset> assets) async {
    if (_readingTags) return;
    final missing = [for (final a in assets) if (!_tags.containsKey(a.id)) a];
    if (missing.isEmpty) return;
    setState(() => _readingTags = true);
    final api = ref.read(cloudApiProvider);
    for (var i = 0; i < missing.length; i += 6) {
      final batch = missing.sublist(i, (i + 6).clamp(0, missing.length));
      await Future.wait([
        for (final a in batch)
          api.tags(a.id).then((t) => _tags[a.id] = [for (final x in t) x.value]).catchError((Object _) => <String>[]),
      ]);
      if (!mounted) return;
    }
    setState(() => _readingTags = false);
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/library');
    }
  }

  Future<void> _print(String title, String paperId) async {
    final l = context.l10n;
    final boundary = _sheet.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    setState(() => _printing = true);
    try {
      final paper = Paper.of(paperId);
      final logicalW = boundary.size.width;
      final contentW = paper.width - 2 * pageMargin;
      // About 150 dpi on paper.
      final ratio = (contentW / 72 * 150) / logicalW;
      final image = await boundary.toImage(pixelRatio: ratio);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final pxW = image.width, pxH = image.height;
      image.dispose();
      if (data == null) throw StateError('no pixels');
      final rgba = data.buffer.asUint8List();
      // Page height in sheet pixels (the foot keeps room for the page number).
      final pageH = (paper.height - 2 * pageMargin) / contentW * pxW;
      final rows = <(double, double)>[
        for (final k in _rowKeys)
          if (k.currentContext?.findRenderObject() case final RenderBox box when box.attached)
            () {
              final top = box.localToGlobal(Offset.zero, ancestor: boundary).dy * ratio;
              return (top, top + box.size.height * ratio);
            }(),
      ];
      final cuts = pageBreaks(rows, pxH.toDouble(), pageH);
      final pages = <PagePicture>[];
      for (var i = 0; i + 1 < cuts.length; i++) {
        final y0 = cuts[i].floor(), y1 = cuts[i + 1].ceil().clamp(0, pxH);
        final h = y1 - y0;
        if (h <= 0) continue;
        final rgb = Uint8List(pxW * h * 3);
        for (var y = 0; y < h; y++) {
          final src = (y0 + y) * pxW * 4, dst = y * pxW * 3;
          for (var x = 0; x < pxW; x++) {
            rgb[dst + x * 3] = rgba[src + x * 4];
            rgb[dst + x * 3 + 1] = rgba[src + x * 4 + 1];
            rgb[dst + x * 3 + 2] = rgba[src + x * 4 + 2];
          }
        }
        pages.add(PagePicture(rgb: rgb, width: pxW, height: h));
      }
      final pdf = sheetPdf(paper, pages);
      final dir = await getTemporaryDirectory();
      final safe = (title.isEmpty ? l.cshTitle : title).replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
      final file = File('${dir.path}/${l.cshTitle} - $safe.pdf');
      await file.writeAsBytes(pdf);
      final platform = ref.read(platformServicesProvider);
      if (isDesktopPlatform) {
        await platform.openFile(file.path);
      } else {
        await platform.quickLook([file.path]);
      }
    } on Object catch (e) {
      if (mounted) showToast(context, l.cshCouldNotPrint, description: '$e', variant: ToastVariant.destructive);
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final ws = ref.watch(workspaceProvider);
    final handed = ref.watch(contactSheetProvider);
    final assets = _bin != null ? _folderAssets : handed.assets;
    final title = _bin != null ? _folderName : handed.title;
    final fields = _fields(ws);
    bool show(_Field f) => fields.contains(f);
    final cols = _cols(ws);
    final paper = _paper(ws);

    if (_bin != null && _folderPending) return const MamLoading();
    if (assets.isEmpty) {
      return MamEmpty(
        title: l.cshNothingToPrint,
        body: l.cshNothingToPrintBody,
        action: MamButton(label: l.cshBack, icon: LucideIcons.arrowLeft, onPressed: _back),
      );
    }
    if (show(_Field.tags)) unawaited(_readTags(assets));

    final project = ref.watch(cloudAccountProvider.select((s) => s.project?.name)) ?? '';
    void setFields(List<_Field> next) =>
        unawaited(ref.setPagePref('contactSheet.fields', [for (final f in _Field.values) if (next.contains(f)) f.name].join(',')));
    final labels = {
      _Field.name: l.cshName,
      _Field.date: l.cshDateAdded,
      _Field.duration: l.cshDuration,
      _Field.size: l.cshFrameSize,
      _Field.rating: l.cshRating,
      _Field.tags: l.cshTags,
      _Field.description: l.cshDescription,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
          child: LayoutBuilder(
            builder: (context, box) {
              final left = [
                MamButton(
                  label: l.cshBack,
                  icon: LucideIcons.arrowLeft,
                  size: MamButtonSize.sm,
                  variant: MamButtonVariant.ghost,
                  onPressed: _back,
                ),
                Text(l.cshTitle, style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg)),
                Text(l.cshItems(assets.length), style: TextStyle(fontSize: MamType.sm, color: c.fgFaint)),
              ];
              final right = [
                MamSegmented<int>(
                  selected: cols,
                  onChanged: (v) => unawaited(ref.setPagePref('contactSheet.cols', '$v')),
                  segments: [
                    for (final n in [3, 4, 5, 6]) MamSegment(value: n, label: '$n', tooltip: l.cshPerRow(n)),
                  ],
                ),
                MamSelect<String>(
                  value: paper,
                  width: 160,
                  tooltip: l.cshPaper,
                  options: [
                    ('A4 portrait', l.cshA4Portrait),
                    ('A4 landscape', l.cshA4Landscape),
                    ('letter portrait', l.cshLetterPortrait),
                    ('letter landscape', l.cshLetterLandscape),
                  ],
                  onChanged: (v) => unawaited(ref.setPagePref('contactSheet.paper', v)),
                ),
                MamButton.primary(
                  label: l.cshPrint,
                  icon: _printing ? LucideIcons.loader2 : LucideIcons.printer,
                  onPressed: _printing ? null : () => _print(title, paper),
                ),
              ];
              // One row with the controls at the end, else wrapped as the web's flex-wrap does.
              if (box.maxWidth >= 760) {
                return Row(
                  children: [
                    for (final w in left) ...[w, const SizedBox(width: 12)],
                    const Spacer(),
                    for (final (i, w) in right.indexed) ...[if (i > 0) const SizedBox(width: 12), w],
                  ],
                );
              }
              return Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [...left, ...right],
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
          child: Semantics(
            label: l.cshShow,
            container: true,
            child: Wrap(
              spacing: 16,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final f in _Field.values)
                  MamCheckbox(
                    value: show(f),
                    label: labels[f],
                    onChanged: (on) => setFields(on ? [...fields, f] : fields.where((x) => x != f).toList()),
                  ),
                if (show(_Field.tags) && _readingTags)
                  Text(l.cshReadingTags, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
                if (_bin != null && _folderTotal > sheetLimit)
                  Text(l.cshOnlyFirst(sheetLimit), style: TextStyle(fontSize: MamType.xs, color: c.warn)),
              ],
            ),
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: c.surface0,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(color: Color(0x1F000000), blurRadius: 24, offset: Offset(0, 8)),
                        BoxShadow(color: Color(0x14000000), spreadRadius: 0.5),
                      ],
                    ),
                    padding: const EdgeInsets.all(32),
                    child: RepaintBoundary(
                      key: _sheet,
                      child: ColoredBox(
                        color: Colors.white,
                        child: _Sheet(
                          title: title.isEmpty ? l.cshSelection : title,
                          subtitle: [if (project.isNotEmpty) project, l.cshItems(assets.length)].join(' · '),
                          date: formatDateTime(_now),
                          assets: assets,
                          cols: cols,
                          show: show,
                          tags: _tags,
                          rowKeys: _rowKeys,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The sheet itself: paper colours whatever the app theme.
class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.title,
    required this.subtitle,
    required this.date,
    required this.assets,
    required this.cols,
    required this.show,
    required this.tags,
    required this.rowKeys,
  });

  final String title;
  final String subtitle;
  final String date;
  final List<CloudAsset> assets;
  final int cols;
  final bool Function(_Field f) show;
  final Map<int, List<String>> tags;
  final List<GlobalKey> rowKeys;

  static const _ink = Color(0xFF171717);
  static const _n300 = Color(0xFFD4D4D4);
  static const _n400 = Color(0xFFA3A3A3);
  static const _n500 = Color(0xFF737373);
  static const _n600 = Color(0xFF525252);
  static const _n100 = Color(0xFFF5F5F5);
  static const _amber = Color(0xFFF59E0B);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final rows = (assets.length / cols).ceil();
    while (rowKeys.length < rows) {
      rowKeys.add(GlobalKey());
    }
    if (rowKeys.length > rows) rowKeys.removeRange(rows, rowKeys.length);
    return DefaultTextStyle.merge(
      style: const TextStyle(color: _ink),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 8),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _n300))),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(fontSize: MamType.lg, fontWeight: FontWeight.w600, color: _ink)),
                      Text(subtitle, style: TextStyle(fontSize: MamType.xs, color: _n500)),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Text(date, style: TextStyle(fontSize: MamType.xs, color: _n500)),
              ],
            ),
          ),
          LayoutBuilder(
            builder: (context, box) {
              const gap = 16.0;
              final w = (box.maxWidth - gap * (cols - 1)) / cols;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var r = 0; r < rows; r++)
                    Padding(
                      key: rowKeys[r],
                      padding: EdgeInsets.only(bottom: r == rows - 1 ? 0 : gap),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var j = 0; j < cols; j++) ...[
                            if (j > 0) const SizedBox(width: gap),
                            SizedBox(
                              width: w,
                              child: r * cols + j < assets.length ? _item(context, l, r * cols + j) : null,
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _item(BuildContext context, dynamic l, int i) {
    final a = assets[i];
    final r = a.raw;
    final playable = a.kind == CloudMediaKind.video || a.kind == CloudMediaKind.audio;
    final dims = a.width > 0 && a.height > 0 ? '${a.width}×${a.height}' : '';
    final facts = [
      if (show(_Field.date)) formatDateTime(a.created),
      if (show(_Field.duration) && playable && a.durationSec > 0) smpte(a.durationSec, r['fps'] is num ? a.fps : 25),
      if (show(_Field.size)) [dims, formatBytesWeb(a.size)].where((s) => s.isNotEmpty).join(' · '),
    ].where((s) => s.isNotEmpty).toList();
    final rating = (r['rating'] as num?)?.toInt() ?? 0;
    final tagList = tags[a.id] ?? const <String>[];
    const small = TextStyle(fontSize: 10, height: 1.25, color: _n600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: ColoredBox(
              color: _n100,
              child: IconTheme.merge(
                data: const IconThemeData(size: 24),
                child: CloudPicture(asset: a, fit: BoxFit.contain, width: 320),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        if (show(_Field.name))
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${i + 1} ', style: const TextStyle(color: _n400)),
                TextSpan(text: a.name),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, height: 1.25, fontWeight: FontWeight.w600, color: _ink),
          ),
        for (final f in facts) ...[
          const SizedBox(height: 2),
          Text(f, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
        ],
        if (show(_Field.rating) && rating > 0) ...[
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '★' * rating.clamp(0, 5)),
                TextSpan(text: '★' * (5 - rating.clamp(0, 5)), style: const TextStyle(color: _n300)),
              ],
            ),
            style: const TextStyle(fontSize: 10, height: 1.25, color: _amber),
          ),
        ],
        if (show(_Field.tags) && tagList.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text('#${tagList.join(' #')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
        ],
        if (show(_Field.description) && a.description.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(a.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
        ],
      ],
    );
  }
}
