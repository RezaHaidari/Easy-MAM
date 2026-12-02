import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A paper size in PDF points (1/72 inch).
class Paper {
  const Paper(this.id, this.width, this.height);
  final String id;
  final double width;
  final double height;

  static const _a4 = (595.28, 841.89);
  static const _letter = (612.0, 792.0);

  /// "A4 portrait", "letter landscape" … (the web's CSS `@page` sizes).
  static Paper of(String id) {
    final (w, h) = id.startsWith('letter') ? _letter : _a4;
    return id.endsWith('landscape') ? Paper(id, h, w) : Paper(id, w, h);
  }
}

/// 12 mm, the web's `@page` margin.
const pageMargin = 12 / 25.4 * 72;

/// One page of the sheet as a picture: RGB pixels, [width] × [height].
class PagePicture {
  const PagePicture({required this.rgb, required this.width, required this.height});
  final Uint8List rgb;
  final int width;
  final int height;
}

/// A PDF of [pages], each picture fitted to the paper's width inside the margins (top
/// aligned), with "n / N" at the foot of each page, as the web's print style has it.
Uint8List sheetPdf(Paper paper, List<PagePicture> pages) {
  final out = BytesBuilder();
  final offsets = <int>[];
  void write(String s) => out.add(latin1.encode(s));
  void object(int n, void Function() body) {
    offsets.add(out.length);
    write('$n 0 obj\n');
    body();
    write('\nendobj\n');
  }

  final n = pages.length;
  // 1 catalog, 2 pages, 3 font, then 3 objects per page: page, content, image.
  int pageObj(int i) => 4 + i * 3;
  write('%PDF-1.4\n%âãÏÓ\n');
  object(1, () => write('<< /Type /Catalog /Pages 2 0 R >>'));
  object(2, () => write('<< /Type /Pages /Kids [${[for (var i = 0; i < n; i++) '${pageObj(i)} 0 R'].join(' ')}] /Count $n >>'));
  object(3, () => write('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>'));
  final w = paper.width, h = paper.height;
  for (var i = 0; i < n; i++) {
    final p = pages[i];
    final drawW = w - 2 * pageMargin;
    final drawH = drawW * p.height / p.width;
    final x = pageMargin, y = h - pageMargin - drawH;
    final label = '${i + 1} / $n';
    // Helvetica 9 pt is about 0.5 em per figure.
    final labelX = w / 2 - label.length * 9 * 0.27;
    final content =
        'q ${_f(drawW)} 0 0 ${_f(drawH)} ${_f(x)} ${_f(y)} cm /Im0 Do Q\n'
        'BT /F1 9 Tf 0.4 0.4 0.4 rg ${_f(labelX)} ${_f(pageMargin / 2)} Td ($label) Tj ET';
    object(
      pageObj(i),
      () => write(
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${_f(w)} ${_f(h)}] '
        '/Resources << /Font << /F1 3 0 R >> /XObject << /Im0 ${pageObj(i) + 2} 0 R >> >> '
        '/Contents ${pageObj(i) + 1} 0 R >>',
      ),
    );
    object(pageObj(i) + 1, () {
      write('<< /Length ${content.length} >>\nstream\n$content\nendstream');
    });
    final data = ZLibCodec(level: 6).encode(p.rgb);
    object(pageObj(i) + 2, () {
      write(
        '<< /Type /XObject /Subtype /Image /Width ${p.width} /Height ${p.height} '
        '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length ${data.length} >>\nstream\n',
      );
      out.add(data);
      write('\nendstream');
    });
  }
  final xref = out.length;
  write('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    write('${'$o'.padLeft(10, '0')} 00000 n \n');
  }
  write('trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.toBytes();
}

String _f(double v) => v.toStringAsFixed(2);

/// Where to cut a sheet [height] tall into pages [pageHeight] tall: after whole rows (the
/// web's `break-inside: avoid`), each row given by its top and bottom. Returns the tops of the
/// pages and the sheet's end.
List<double> pageBreaks(List<(double top, double bottom)> rows, double height, double pageHeight) {
  final cuts = <double>[0];
  for (final (top, bottom) in rows) {
    if (bottom - cuts.last > pageHeight && top > cuts.last) cuts.add(top);
  }
  // A single row taller than a page is cut where the page ends.
  final out = <double>[cuts.first];
  for (final c in [...cuts.skip(1), height]) {
    while (c - out.last > pageHeight + 0.5) {
      out.add(out.last + pageHeight);
    }
    if (c > out.last) out.add(c);
  }
  return out;
}
