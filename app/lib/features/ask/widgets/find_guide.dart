import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/ui/ui.dart';
import '../find_tabs.dart';

/// One group of examples: its title, icon, the English and Turkish examples, and the tab.
typedef _Section = ({
  String Function(AppLocalizations) title,
  IconData icon,
  List<String> en,
  List<String> tr,
  FindMode mode,
});

/// What Find understands, by example (`components/ask/find-guide.tsx`): searching (who, what is
/// said, what is written, how it looks) and acting on results, in English and Turkish.
final List<_Section> _guide = [
  (
    title: (l) => l.askGuidePeople,
    icon: LucideIcons.user,
    en: ['Elif Yılmaz in HD video', 'Elif and Daniel together', 'Elif talking about the election'],
    tr: ['Elif Yılmaz videolarını göster', 'Elif ile Daniel birlikte', "Elif'in seçim hakkında konuştuğu videolar"],
    mode: FindMode.find,
  ),
  (
    title: (l) => l.askGuideSaid,
    icon: LucideIcons.messageSquare,
    en: ['clips that mention the election', 'interviews about climate', 'says "welcome back"'],
    tr: ['seçimden bahseden klipler', 'iklim hakkında konuşan röportajlar', "'hoş geldiniz' diyen videolar"],
    mode: FindMode.find,
  ),
  (
    title: (l) => l.askGuideText,
    icon: LucideIcons.scanLine,
    en: ['photos with text breaking news', 'a sign that says exit', '"FINAL SCORE" on screen'],
    tr: ['ekranda son dakika yazan videolar', "'ÇIKIŞ' yazan fotoğraflar"],
    mode: FindMode.find,
  ),
  (
    title: (l) => l.askGuideLooks,
    icon: LucideIcons.search,
    en: ['drone shots at sunset in 4K', 'vertical clips under 30 seconds', 'someone smiling, close-up'],
    tr: ['4K drone çekimleri', '30 saniyeden kısa dikey videolar', 'geçen ay çekilen fotoğraflar'],
    mode: FindMode.find,
  ),
  (
    title: (l) => l.askGuideTags,
    icon: LucideIcons.tag,
    en: ['tag these as archive', 'add tags sport, final to the selected', 'remove tag draft from all'],
    tr: ["bunları 'arşiv' olarak etiketle", 'seçilenleri spor ve final olarak etiketle', "'taslak' etiketini kaldır"],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuideMarkers,
    icon: LucideIcons.flag,
    en: ['mark 1:20 as goal', 'mark here', 'mark every time Elif appears', "mark where she says 'welcome'"],
    tr: ["1:20'ye gol olarak işaretçi koy", 'burayı işaretle', "Elif'in göründüğü yerleri işaretle"],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuideTrims,
    icon: LucideIcons.brackets,
    en: ['trim 0:10 to 0:25 as intro', 'trim the first 30 seconds', 'trim where he says goal'],
    tr: ['0:10 ile 0:25 arasını kesit olarak ekle', 'ilk 30 saniyeyi trimle'],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuideCut,
    icon: LucideIcons.scissors,
    en: [
      'cut 1:00 to 1:30',
      'cut the last 10 seconds and download',
      'cut 0:10 to 0:40 and share a link',
      'find interviews about climate and cut where they say carbon',
    ],
    tr: ['1:00 ile 1:30 arasını kes', 'son 10 saniyeyi kes ve indir', '0:10 ile 0:40 arasını kes ve paylaş'],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuidePictures,
    icon: LucideIcons.crop,
    en: ['rotate it left', 'crop these to square', 'make them a bit brighter', 'make it black and white'],
    tr: ['bunu sola döndür', 'kare olarak kırp', 'siyah beyaz yap', 'daha parlak yap'],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuideFolders,
    icon: LucideIcons.folderInput,
    en: [
      'move these to Archive 2026',
      'copy the selected to Sports',
      "find today's uploads and move them to Review",
      'delete these',
    ],
    tr: ['bunları Arşiv klasörüne taşı', "seçilenleri Spor'a kopyala", 'bunları sil'],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuideNames,
    icon: LucideIcons.edit3,
    en: [
      'rename these to Election ###',
      'set the description to Night shoot in Ankara',
      'set Location of the selected to Istanbul',
    ],
    tr: ["bunları 'Seçim ###' olarak yeniden adlandır", "açıklamasını 'Gece çekimi' yap"],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuideLabels,
    icon: LucideIcons.bookmark,
    en: ['label these red', 'bookmark the selected', 'clear the colour'],
    tr: ['bunlara kırmızı renk ver', 'bunları yer imlerine ekle'],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuideLists,
    icon: LucideIcons.layoutGrid,
    // "transfer these" is On-Prem only (sending to another server): not offered here.
    en: ['make a contact sheet of these', 'export these as CSV', 'make proxies for these'],
    tr: ['kontak baskısı oluştur', 'bunları csv olarak dışa aktar'],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuideIdeas,
    icon: LucideIcons.fileText,
    en: [
      'summarise it',
      'what are these about?',
      'suggest tags',
      'suggest a better title',
      'write a description for it',
      'mark the chapters',
      'mark the key moments',
    ],
    tr: ['bunu özetle', 'etiket öner', 'başlık öner', 'önemli anları işaretle'],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuideTranslate,
    icon: LucideIcons.languages,
    en: ['translate the transcript to English', 'translate the text on screen into Turkish', 'translate the title'],
    tr: ['transkripti İngilizceye çevir'],
    mode: FindMode.work,
  ),
  (
    title: (l) => l.askGuideRatings,
    icon: LucideIcons.star,
    en: ['rate these 4 stars', 'play the second one from 1:20', 'download the first 3', 'share it'],
    tr: ['bunlara 5 yıldız ver', 'ikincisini aç', 'bunu paylaş'],
    mode: FindMode.work,
  ),
];

/// Shows the guide of [mode]; picking an example calls [onPick] with it.
Future<void> showFindGuide(BuildContext context, {required FindMode mode, required ValueChanged<String> onPick}) =>
    showMamDialog<void>(
      context,
      builder: (_) => FindGuide(mode: mode, onPick: onPick),
    );

/// The guide's dialog: the examples of one tab, English or Turkish.
class FindGuide extends StatefulWidget {
  const FindGuide({super.key, required this.mode, required this.onPick});

  final FindMode mode;
  final ValueChanged<String> onPick;

  @override
  State<FindGuide> createState() => _FindGuideState();
}

class _FindGuideState extends State<FindGuide> {
  var _tr = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final work = widget.mode == FindMode.work;
    final sections = _guide.where((g) => g.mode == widget.mode).toList();
    Widget section(_Section g) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(g.icon, size: 14, color: c.accent),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                g.title(l10n),
                style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w600, color: c.fgMuted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [for (final x in _tr ? g.tr : g.en) _Example(text: x, onTap: () => _pick(x))],
        ),
      ],
    );
    return MamDialog(
      title: work ? l10n.askWhatWorkCanDo : l10n.askWhatFindCanDo,
      icon: work ? LucideIcons.wand2 : LucideIcons.sparkles,
      size: MamDialogSize.lg,
      headerActions: [
        MamSegmented<bool>(
          dense: true,
          segments: const [
            MamSegment(value: false, label: 'English'),
            MamSegment(value: true, label: 'Türkçe'),
          ],
          selected: _tr,
          onChanged: (v) => setState(() => _tr = v),
        ),
        const SizedBox(width: 4),
      ],
      body: LayoutBuilder(
        builder: (context, box) {
          final two = box.maxWidth >= 600 - 32;
          final columns = two ? 2 : 1;
          final width = two ? (box.maxWidth - 24) / 2 : box.maxWidth;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                work ? l10n.askGuideWorkIntro : l10n.askGuideFindIntro,
                style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: columns == 2 ? 24 : 0,
                runSpacing: 16,
                children: [for (final g in sections) SizedBox(width: width, child: section(g))],
              ),
            ],
          );
        },
      ),
    );
  }

  void _pick(String text) {
    widget.onPick(text);
    Navigator.maybePop(context);
  }
}

/// An example: a small outlined capsule.
class _Example extends StatefulWidget {
  const _Example({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  State<_Example> createState() => _ExampleState();
}

class _ExampleState extends State<_Example> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MamRadius.capsule),
            border: Border.all(color: _hover ? c.accent : c.line),
          ),
          child: Text(
            widget.text,
            style: TextStyle(fontSize: MamType.xs, color: c.fg, height: 1.5),
          ),
        ),
      ),
    );
  }
}
