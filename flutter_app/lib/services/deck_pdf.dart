import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../widgets/pro_widgets.dart';
import '../widgets/tg_widgets.dart';
import 'api_service.dart';
import 'pdf_indic.dart';

/// Pro: downloads a deck's cards and shares them as a printable A4 PDF (question + answer per card).
Future<void> exportDeckPdf(BuildContext context, int deckId) async {
  final api = context.read<ApiService>();
  showTgSnack(context, 'Preparing PDF…');
  try {
    final res = await api.get('/decks/export', params: {'deck_id': deckId});
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    final deck = Map<String, dynamic>.from(data['deck'] as Map);
    final cards = (data['cards'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

    // Noto Sans covers Latin; the Devanagari face is a fallback so Hindi cards still print.
    final base = await PdfGoogleFonts.notoSansRegular();
    final bold = await PdfGoogleFonts.notoSansBold();
    final hindi = await PdfGoogleFonts.notoSansDevanagariRegular();
    final theme = pw.ThemeData.withFont(base: base, bold: bold, fontFallback: [hindi]);
    const blue = PdfColor.fromInt(0xFF2563EB);
    const grey = PdfColor.fromInt(0xFF64748B);

    // Hindi words are drawn by Flutter so their letters join correctly (see PdfShaper).
    final shaper = PdfShaper.noto();
    final t = shaper.text;
    pw.Document build() {
      final doc = pw.Document(title: '${deck['title']}', author: 'RevisionDeck');
      doc.addPage(pw.MultiPage(
        theme: theme,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 36),
        header: (ctx) => ctx.pageNumber == 1
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 10),
                child: t('${deck['title']}', const pw.TextStyle(color: grey, fontSize: 9)),
              ),
        footer: (ctx) => pw.Row(children: [
          pw.Text('Made with RevisionDeck', style: const pw.TextStyle(color: grey, fontSize: 9)),
          pw.Spacer(),
          pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(color: grey, fontSize: 9)),
        ]),
        build: (ctx) => [
          t('${deck['title']}', pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          t(
            [deck['exam'], deck['subject'], '${cards.length} cards'].where((s) => '$s'.trim().isNotEmpty).join('  ·  '),
            const pw.TextStyle(color: grey, fontSize: 11),
          ),
          pw.SizedBox(height: 14),
          pw.Divider(color: PdfColors.grey300),
          for (var i = 0; i < cards.length; i++)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 9),
              decoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.6)),
              ),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.SizedBox(
                    width: 30,
                    child: pw.Text('Q${i + 1}', style: pw.TextStyle(color: blue, fontWeight: pw.FontWeight.bold)),
                  ),
                  pw.Expanded(
                    child: t('${cards[i]['question']}', pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  ),
                ]),
                pw.SizedBox(height: 4),
                pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.SizedBox(width: 30, child: pw.Text('Ans', style: const pw.TextStyle(color: grey))),
                  pw.Expanded(child: t('${cards[i]['answer']}', const pw.TextStyle(lineSpacing: 2))),
                ]),
              ]),
            ),
        ],
      ));
      return doc;
    }

    final safeName = '${deck['title']}'.replaceAll(RegExp(r'[^\w\- ]+'), '').trim();
    await Printing.sharePdf(
      bytes: await shaper.buildShaped(build),
      filename: '${safeName.isEmpty ? 'deck' : safeName}.pdf',
    );
  } catch (e) {
    if (!context.mounted) return;
    if (!await handleProError(context, e) && context.mounted) {
      showTgSnack(context, apiErrorMessage(e, 'Could not create the PDF. Please try again.'));
    }
  }
}
