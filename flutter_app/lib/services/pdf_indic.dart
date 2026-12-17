import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart' show PdfGoogleFonts;

/// Correct Hindi (and other Indian script) text in PDFs.
///
/// The `pdf` package draws characters one by one and does not shape Indian scripts: conjuncts
/// (क्ष, प्र), the ि matra and reph come out broken. Flutter's own text engine shapes them
/// correctly, so each word that needs shaping is drawn by Flutter at print resolution and placed in
/// the PDF as a small image; words wrap like normal text. English-only text stays real PDF text.
///
/// Use in two passes (see [buildShaped]): the first pass records which words are needed, then they
/// are drawn, then the second pass builds the real document.
class PdfShaper {
  /// Loads the fonts Flutter draws the words with (only when a document has such text):
  /// Latin regular + bold, then the Indian-script fallback regular + bold.
  final Future<({List<Uint8List> latin, List<Uint8List> indic})> Function() fonts;

  PdfShaper({required this.fonts});

  /// Shaper using the same Google Noto fonts the PDFs use (downloaded once, then cached).
  /// One shared shaper: fonts are registered once per app run and drawn words are reused.
  factory PdfShaper.noto() => _noto ??= PdfShaper(fonts: () async {
        Uint8List bytes(pw.Font f) =>
            (f as pw.TtfFont).data.buffer.asUint8List(f.data.offsetInBytes, f.data.lengthInBytes);
        final r = await Future.wait([
          PdfGoogleFonts.notoSansRegular(),
          PdfGoogleFonts.notoSansBold(),
          PdfGoogleFonts.notoSansDevanagariRegular(),
          PdfGoogleFonts.notoSansDevanagariBold(),
        ]);
        return (latin: [bytes(r[0]), bytes(r[1])], indic: [bytes(r[2]), bytes(r[3])]);
      });

  static final _needsShaping = RegExp(r'[ऀ-෿]'); // Devanagari … Sinhala
  static bool needs(String s) => _needsShaping.hasMatch(s);

  static const double _raster = 52; // pixels per em when drawing (~370 dpi at 10 pt)
  static const double _boxEm = 1.5; // image height in em: room for matras above and below
  static const double _baselineEm = 1.04;

  static PdfShaper? _noto;

  final Map<String, ({pw.MemoryImage image, double aspect})> _done = {};
  final Set<(String, bool, int)> _wanted = {};
  int _fontGen = 0;
  static int _registered = 0;

  String _key(String word, bool bold, int color) => '$bold|$color|$word';

  /// Text that shapes Indian scripts correctly. Same look as `pw.Text(s, style: style)`.
  pw.Widget text(String s, pw.TextStyle style, {pw.TextAlign? textAlign}) {
    if (!needs(s)) return pw.Text(s, style: style, textAlign: textAlign);
    final size = style.fontSize ?? 12;
    final bold = style.fontWeight == pw.FontWeight.bold;
    final color = (style.color ?? PdfColors.black).toInt();
    final h = size * _boxEm;
    final words = s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return pw.Wrap(
      spacing: size * 0.27,
      runSpacing: (style.lineSpacing ?? 0) * 0.4,
      alignment: switch (textAlign) {
        pw.TextAlign.center => pw.WrapAlignment.center,
        pw.TextAlign.right || pw.TextAlign.end => pw.WrapAlignment.end,
        _ => pw.WrapAlignment.start,
      },
      children: [
        for (final w in words)
          if (_done[_key(w, bold, color)] case final hit?)
            pw.Image(hit.image, height: h, width: h * hit.aspect)
          else
            _placeholder(w, bold, color, size, h),
      ],
    );
  }

  pw.Widget _placeholder(String w, bool bold, int color, double size, double h) {
    _wanted.add((w, bold, color));
    return pw.SizedBox(width: size * 0.62 * w.runes.length, height: h);
  }

  /// Draws every word the last pass asked for.
  Future<void> renderPending() async {
    if (_wanted.isEmpty) return;
    if (_done.length > 6000) _done.clear(); // keep memory bounded across many exports
    await _ensureFonts();
    final todo = _wanted.toList();
    _wanted.clear();
    await Future.wait([
      for (final (w, bold, color) in todo) _draw(w, bold, color).then((r) => _done[_key(w, bold, color)] = r),
    ]);
  }

  Future<({pw.MemoryImage image, double aspect})> _draw(String word, bool bold, int argb) async {
    final pb = ui.ParagraphBuilder(ui.ParagraphStyle(textDirection: TextDirection.ltr, maxLines: 1))
      ..pushStyle(TextStyle(
        fontFamily: 'RDPdfLatin$_fontGen',
        fontFamilyFallback: ['RDPdfIndic$_fontGen'],
        fontSize: _raster,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        color: Color(argb),
      ).getTextStyle())
      ..addText(word);
    final p = pb.build()..layout(const ui.ParagraphConstraints(width: double.infinity));
    const pad = _raster * 0.06;
    final width = (p.maxIntrinsicWidth + pad * 2).ceil();
    final height = (_raster * _boxEm).ceil();
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawParagraph(p, Offset(pad, _raster * _baselineEm - p.alphabeticBaseline));
    final img = await rec.endRecording().toImage(width, height);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return (image: pw.MemoryImage(png!.buffer.asUint8List()), aspect: width / height);
  }

  Future<void> _ensureFonts() async {
    if (_fontGen != 0) return;
    final f0 = await fonts();
    _fontGen = ++_registered;
    final l = FontLoader('RDPdfLatin$_fontGen');
    for (final f in f0.latin) {
      l.addFont(Future.value(ByteData.sublistView(f)));
    }
    final i = FontLoader('RDPdfIndic$_fontGen');
    for (final f in f0.indic) {
      i.addFont(Future.value(ByteData.sublistView(f)));
    }
    await Future.wait([l.load(), i.load()]);
  }

  /// Builds a document twice when needed: once to find the words to draw, then for real.
  Future<Uint8List> buildShaped(pw.Document Function() build) async {
    var doc = build();
    var bytes = await doc.save();
    if (_wanted.isEmpty) return bytes;
    await renderPending();
    doc = build();
    bytes = await doc.save();
    return bytes;
  }
}
