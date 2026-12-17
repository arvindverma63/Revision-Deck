import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../widgets/pro_widgets.dart';
import 'pdf_indic.dart';

/// One multiple-choice question for a printed paper.
class PaperQuestion {
  final String question;
  final List<String> options;
  final int correct;
  final String explanation;
  final String topic;

  /// The student's answer (mock test review); null = skipped / not a review.
  final int? choice;

  const PaperQuestion({
    required this.question,
    required this.options,
    required this.correct,
    this.explanation = '',
    this.topic = '',
    this.choice,
  });

  factory PaperQuestion.fromJson(Map<String, dynamic> j) => PaperQuestion(
        question: '${j['question'] ?? ''}',
        options: (j['options'] as List? ?? []).map((e) => '$e').toList(),
        correct: (j['correct_option'] as num?)?.toInt() ?? 0,
        explanation: '${j['explanation'] ?? ''}',
        topic: '${j['topic'] ?? ''}',
        choice: (j['choice'] as num?)?.toInt(),
      );
}

/// How the paper looks and what it includes.
class PaperSpec {
  final String title;
  final String exam;
  final String subtitle;
  final int minutes;
  final double marks;
  final double negative; // fraction of marks deducted per wrong answer (0.25 = 1/4)
  final bool sections;
  final bool answerKey;
  final bool explanations;
  final bool omr;

  /// Mock test review: show the student's answer under each question and a score box.
  final bool showMyAnswers;
  final DateTime? date;

  const PaperSpec({
    required this.title,
    required this.exam,
    this.subtitle = '',
    required this.minutes,
    this.marks = 1,
    this.negative = 0,
    this.sections = true,
    this.answerKey = true,
    this.explanations = true,
    this.omr = false,
    this.showMyAnswers = false,
    this.date,
  });

  String get fileName {
    final s = '$exam $title'.replaceAll(RegExp(r'[^\w\- ]+'), '').trim().replaceAll(RegExp(r'\s+'), '_');
    return '${s.isEmpty ? 'question_paper' : s}.pdf';
  }
}

/// Noto Sans for Latin; Devanagari as a fallback so Hindi papers print correctly.
Future<pw.ThemeData> _paperTheme() async {
  final base = await PdfGoogleFonts.notoSansRegular();
  final bold = await PdfGoogleFonts.notoSansBold();
  final italic = await PdfGoogleFonts.notoSansItalic();
  final hindi = await PdfGoogleFonts.notoSansDevanagariRegular();
  final hindiBold = await PdfGoogleFonts.notoSansDevanagariBold();
  return pw.ThemeData.withFont(base: base, bold: bold, italic: italic, fontFallback: [hindi, hindiBold]);
}

const _navy = PdfColor.fromInt(0xFF1E3A8A);
const _blue = PdfColor.fromInt(0xFF2563EB);
const _ink = PdfColor.fromInt(0xFF0F172A);
const _grey = PdfColor.fromInt(0xFF64748B);
const _line = PdfColor.fromInt(0xFFCBD5E1);
const _soft = PdfColor.fromInt(0xFFF1F5F9);
const _green = PdfColor.fromInt(0xFF15803D);
const _red = PdfColor.fromInt(0xFFB91C1C);

String _num(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');
String _letter(int i) => String.fromCharCode(97 + i); // a, b, c…

/// Builds the paper as PDF bytes.
/// [theme] and [shaper] are only for tests (the defaults download Noto fonts once and cache them).
/// Hindi and other Indian-script text goes through [PdfShaper] so its letters join correctly.
Future<Uint8List> buildPaperPdf(PaperSpec spec, List<PaperQuestion> qs,
    {pw.ThemeData? theme, PdfShaper? shaper}) async {
  theme ??= await _paperTheme();
  final sh = shaper ?? PdfShaper.noto();
  return sh.buildShaped(() => _paperDoc(spec, qs, theme!, sh.text));
}

typedef _Txt = pw.Widget Function(String s, pw.TextStyle style, {pw.TextAlign? textAlign});

pw.Document _paperDoc(PaperSpec spec, List<PaperQuestion> qs, pw.ThemeData theme, _Txt t) {
  final date = spec.date ?? DateTime.now();
  final maxMarks = qs.length * spec.marks;
  final penalty = spec.marks * spec.negative;

  // Sections: group by topic in first-seen order (keeps numbering continuous).
  final groups = <String, List<int>>{};
  for (var i = 0; i < qs.length; i++) {
    final key = spec.sections && qs[i].topic.trim().isNotEmpty ? qs[i].topic.trim() : '';
    groups.putIfAbsent(key, () => []).add(i);
  }
  final useSections = spec.sections && groups.length > 1;
  final order = useSections ? [for (final g in groups.values) ...g] : [for (var i = 0; i < qs.length; i++) i];
  final numberOf = {for (var n = 0; n < order.length; n++) order[n]: n + 1};

  final doc = pw.Document(title: spec.title, author: 'RevisionDeck', creator: 'RevisionDeck');

  final pageFont = theme;
  pw.PageTheme pageTheme() => pw.PageTheme(
        theme: pageFont,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 34, 36, 30),
        buildBackground: (ctx) => pw.FullPage(
          ignoreMargins: true,
          child: pw.Center(
            child: pw.Transform.rotate(
              angle: 0.55,
              child: pw.Opacity(
                opacity: 0.045,
                child: pw.Text('RevisionDeck',
                    style: pw.TextStyle(fontSize: 78, fontWeight: pw.FontWeight.bold, color: _navy)),
              ),
            ),
          ),
        ),
      );

  pw.Widget footer(pw.Context ctx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 8),
        padding: const pw.EdgeInsets.only(top: 5),
        decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6))),
        child: pw.Row(children: [
          pw.Flexible(child: t('${spec.exam} · ${spec.title}', const pw.TextStyle(color: _grey, fontSize: 8))),
          pw.Spacer(),
          pw.Text('RevisionDeck', style: pw.TextStyle(color: _blue, fontSize: 8, fontWeight: pw.FontWeight.bold)),
          pw.Text('   Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: const pw.TextStyle(color: _grey, fontSize: 8)),
        ]),
      );

  pw.Widget runningHeader(pw.Context ctx) => ctx.pageNumber == 1
      ? pw.SizedBox()
      : pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 10),
          child: pw.Row(children: [
            t(spec.exam.toUpperCase(),
                pw.TextStyle(color: _navy, fontSize: 8, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
            pw.SizedBox(width: 12),
            pw.Expanded(
                child: t(spec.title, const pw.TextStyle(color: _grey, fontSize: 8), textAlign: pw.TextAlign.right)),
          ]),
        );

  pw.Widget infoCell(String label, String value) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.7)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(label.toUpperCase(), style: const pw.TextStyle(color: _grey, fontSize: 7, letterSpacing: 0.6)),
            pw.SizedBox(height: 2),
            pw.Text(value, style: pw.TextStyle(color: _ink, fontSize: 11, fontWeight: pw.FontWeight.bold)),
          ]),
        ),
      );

  pw.Widget blank(String label, {int flex = 1}) => pw.Expanded(
        flex: flex,
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text('$label: ', style: const pw.TextStyle(fontSize: 9.5, color: _grey)),
          pw.Expanded(
            child: pw.Container(
              height: 12,
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _grey, width: 0.6))),
            ),
          ),
          pw.SizedBox(width: 12),
        ]),
      );

  final instructions = <String>[
    'This paper has ${qs.length} multiple-choice questions${useSections ? ' in ${groups.length} sections' : ''}. Each question has one correct answer.',
    'Each question carries ${_num(spec.marks)} mark${spec.marks == 1 ? '' : 's'}. '
        '${penalty > 0 ? '${_num(penalty)} mark${penalty == 1 ? ' is' : 's are'} deducted for every wrong answer.' : 'There is no negative marking.'}',
    spec.omr
        ? 'Mark your answers on the OMR answer sheet at the end by darkening one circle completely.'
        : 'Write the letter of the option you choose next to the question number.',
    'Time allowed is ${spec.minutes} minutes. Do not use calculators or notes unless your exam allows them.',
  ];

  pw.Widget coverBlock() => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: const pw.BoxDecoration(color: _navy),
          child: pw.Row(children: [
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                t(
                    spec.exam.toUpperCase(),
                    pw.TextStyle(
                        color: PdfColors.white, fontSize: 10, fontWeight: pw.FontWeight.bold, letterSpacing: 1.6)),
                pw.SizedBox(height: 3),
                t(spec.title, pw.TextStyle(color: PdfColors.white, fontSize: 19, fontWeight: pw.FontWeight.bold)),
                if (spec.subtitle.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  t(spec.subtitle, const pw.TextStyle(color: PdfColor.fromInt(0xFFBFDBFE), fontSize: 9.5)),
                ],
              ]),
            ),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.white, width: 0.8), borderRadius: pw.BorderRadius.circular(4)),
              child: pw.Column(children: [
                pw.Text(spec.showMyAnswers ? 'ANSWER' : 'PRACTICE',
                    style: pw.TextStyle(
                        color: PdfColors.white, fontSize: 7, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
                pw.Text(spec.showMyAnswers ? 'REVIEW' : 'PAPER',
                    style: pw.TextStyle(
                        color: PdfColors.white, fontSize: 7, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
              ]),
            ),
          ]),
        ),
        pw.Row(children: [
          infoCell('Time allowed', '${spec.minutes} min'),
          infoCell('Maximum marks', _num(maxMarks)),
          infoCell('Questions', '${qs.length}'),
          infoCell('Marking', penalty > 0 ? '+${_num(spec.marks)} / −${_num(penalty)}' : '+${_num(spec.marks)} / 0'),
        ]),
        if (!spec.showMyAnswers) ...[
          pw.SizedBox(height: 12),
          pw.Row(children: [
            blank('Name', flex: 3),
            blank('Roll no.', flex: 2),
            pw.Text(
                'Date: ${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}',
                style: const pw.TextStyle(fontSize: 9.5, color: _grey)),
          ]),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(12, 9, 12, 9),
            decoration: pw.BoxDecoration(color: _soft, border: pw.Border.all(color: _line, width: 0.6)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('INSTRUCTIONS',
                  style: pw.TextStyle(color: _navy, fontSize: 9, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
              pw.SizedBox(height: 4),
              for (var i = 0; i < instructions.length; i++)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 2),
                  child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.SizedBox(width: 14, child: pw.Text('${i + 1}.', style: const pw.TextStyle(fontSize: 9))),
                    pw.Expanded(
                        child: pw.Text(instructions[i], style: const pw.TextStyle(fontSize: 9, lineSpacing: 1.5))),
                  ]),
                ),
            ]),
          ),
        ],
        pw.SizedBox(height: 14),
      ]);

  pw.Widget sectionHeader(String letter, String name, List<int> idx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 6, bottom: 8),
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: const pw.BoxDecoration(
          color: _soft,
          border: pw.Border(left: pw.BorderSide(color: _navy, width: 3)),
        ),
        child: pw.Row(children: [
          pw.Text('SECTION $letter',
              style: pw.TextStyle(color: _navy, fontSize: 9.5, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
          pw.SizedBox(width: 8),
          pw.Expanded(child: t(name, pw.TextStyle(color: _ink, fontSize: 10.5, fontWeight: pw.FontWeight.bold))),
          pw.Text('Q${numberOf[idx.first]}–Q${numberOf[idx.last]}  ·  ${_num(idx.length * spec.marks)} marks',
              style: const pw.TextStyle(color: _grey, fontSize: 8.5)),
        ]),
      );

  pw.Widget option(int o, String text, PaperQuestion q) {
    final isCorrect = spec.showMyAnswers && o == q.correct;
    final isWrongPick = spec.showMyAnswers && q.choice == o && o != q.correct;
    final color = isCorrect ? _green : (isWrongPick ? _red : _ink);
    return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('(${_letter(o)}) ', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: color)),
      pw.Expanded(
        child: t(
            text,
            pw.TextStyle(
                fontSize: 10,
                color: color,
                fontWeight: (isCorrect || isWrongPick) ? pw.FontWeight.bold : pw.FontWeight.normal)),
      ),
    ]);
  }

  pw.Widget questionBlock(int i) {
    final q = qs[i];
    final short = q.options.every((o) => o.length <= 34);
    final opts = <pw.Widget>[];
    if (short) {
      for (var o = 0; o < q.options.length; o += 2) {
        opts.add(pw.Padding(
          padding: const pw.EdgeInsets.only(top: 3),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(child: option(o, q.options[o], q)),
            pw.SizedBox(width: 10),
            pw.Expanded(child: o + 1 < q.options.length ? option(o + 1, q.options[o + 1], q) : pw.SizedBox()),
          ]),
        ));
      }
    } else {
      for (var o = 0; o < q.options.length; o++) {
        opts.add(pw.Padding(padding: const pw.EdgeInsets.only(top: 3), child: option(o, q.options[o], q)));
      }
    }
    final review = <pw.Widget>[];
    if (spec.showMyAnswers) {
      final skipped = q.choice == null;
      final right = q.choice == q.correct;
      review.add(pw.Padding(
        padding: const pw.EdgeInsets.only(top: 5),
        child: pw.Text(
          skipped
              ? 'Not answered  ·  Correct answer: (${_letter(q.correct)})'
              : (right
                  ? 'Your answer (${_letter(q.choice!)}) is correct'
                  : 'Your answer: (${_letter(q.choice!)})  ·  Correct answer: (${_letter(q.correct)})'),
          style: pw.TextStyle(
              fontSize: 9, fontWeight: pw.FontWeight.bold, color: skipped ? _grey : (right ? _green : _red)),
        ),
      ));
      if (q.explanation.isNotEmpty) {
        review.add(pw.Padding(
          padding: const pw.EdgeInsets.only(top: 2),
          child: t(
              q.explanation, pw.TextStyle(fontSize: 9, color: _grey, fontStyle: pw.FontStyle.italic, lineSpacing: 1.4)),
        ));
      }
    }
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 11),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(
          width: 24,
          child: pw.Text('${numberOf[i]}.',
              style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: _navy)),
        ),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            t(q.question, pw.TextStyle(fontSize: 10.5, color: _ink, lineSpacing: 1.6, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 2),
            ...opts,
            ...review,
          ]),
        ),
      ]),
    );
  }

  // ---- Question paper ----
  doc.addPage(pw.MultiPage(
    pageTheme: pageTheme(),
    header: runningHeader,
    footer: footer,
    build: (ctx) {
      final out = <pw.Widget>[coverBlock()];
      if (spec.showMyAnswers) out.add(_scoreBox(spec, qs));
      if (useSections) {
        var s = 0;
        groups.forEach((name, idx) {
          out.add(sectionHeader(String.fromCharCode(65 + s++), name, idx));
          for (final i in idx) {
            out.add(questionBlock(i));
          }
        });
      } else {
        for (final i in order) {
          out.add(questionBlock(i));
        }
      }
      out.add(pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Center(
            child: pw.Text('— End of question paper —', style: const pw.TextStyle(color: _grey, fontSize: 9))),
      ));
      return out;
    },
  ));

  // ---- OMR answer sheet ----
  if (spec.omr && !spec.showMyAnswers) {
    doc.addPage(pw.Page(
      pageTheme: pageTheme(),
      build: (ctx) =>
          _omrSheet(spec, order.length, qs.map((q) => q.options.length).fold(4, (a, b) => b > a ? b : a), blank, t),
    ));
  }

  // ---- Answer key and solutions ----
  if (spec.answerKey && !spec.showMyAnswers) {
    doc.addPage(pw.MultiPage(
      pageTheme: pageTheme(),
      header: runningHeader,
      footer: footer,
      build: (ctx) => [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: _navy,
          child: pw.Text('ANSWER KEY',
              style: pw.TextStyle(
                  color: PdfColors.white, fontSize: 13, fontWeight: pw.FontWeight.bold, letterSpacing: 1.4)),
        ),
        pw.SizedBox(height: 10),
        _keyGrid([for (final i in order) qs[i].correct]),
        if (spec.explanations && qs.any((q) => q.explanation.isNotEmpty)) ...[
          pw.SizedBox(height: 16),
          pw.Text('SOLUTIONS',
              style: pw.TextStyle(color: _navy, fontSize: 11, fontWeight: pw.FontWeight.bold, letterSpacing: 1.2)),
          pw.Divider(color: _line, thickness: 0.6),
          for (final i in order)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 7),
              child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.SizedBox(
                  width: 44,
                  child: pw.Text('${numberOf[i]}. (${_letter(qs[i].correct)})',
                      style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _green)),
                ),
                pw.Expanded(
                  child: t(qs[i].explanation.isEmpty ? qs[i].options[qs[i].correct] : qs[i].explanation,
                      const pw.TextStyle(fontSize: 9.5, lineSpacing: 1.4)),
                ),
              ]),
            ),
        ],
      ],
    ));
  }

  return doc;
}

pw.Widget _scoreBox(PaperSpec spec, List<PaperQuestion> qs) {
  final correct = qs.where((q) => q.choice != null && q.choice == q.correct).length;
  final skipped = qs.where((q) => q.choice == null).length;
  final wrong = qs.length - correct - skipped;
  final score = correct * spec.marks - wrong * spec.marks * spec.negative;
  pw.Widget cell(String label, String value, PdfColor color) => pw.Expanded(
        child: pw.Column(children: [
          pw.Text(value, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: color)),
          pw.Text(label, style: const pw.TextStyle(fontSize: 8.5, color: _grey)),
        ]),
      );
  return pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 14),
    padding: const pw.EdgeInsets.symmetric(vertical: 10),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(6)),
    child: pw.Row(children: [
      cell('Score', '${_num(score)} / ${_num(qs.length * spec.marks)}', _navy),
      cell('Correct', '$correct', _green),
      cell('Wrong', '$wrong', _red),
      cell('Skipped', '$skipped', _grey),
    ]),
  );
}

/// Answer key as a compact grid: "1 b  2 d  3 a …", ten per row.
pw.Widget _keyGrid(List<int> answers) {
  const perRow = 10;
  final rows = <pw.TableRow>[];
  for (var r = 0; r < answers.length; r += perRow) {
    rows.add(pw.TableRow(children: [
      for (var c = 0; c < perRow; c++)
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 4),
          alignment: pw.Alignment.center,
          child: r + c < answers.length
              ? pw.RichText(
                  text: pw.TextSpan(children: [
                  pw.TextSpan(text: '${r + c + 1} ', style: const pw.TextStyle(fontSize: 8.5, color: _grey)),
                  pw.TextSpan(
                      text: _letter(answers[r + c]),
                      style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _navy)),
                ]))
              : pw.SizedBox(),
        ),
    ]));
  }
  return pw.Table(border: pw.TableBorder.all(color: _line, width: 0.5), children: rows);
}

/// OMR sheet: 25 rows per column, circles a–d (or more) to darken.
pw.Widget _omrSheet(PaperSpec spec, int count, int optionCount, pw.Widget Function(String, {int flex}) blank, _Txt t) {
  const perCol = 25;
  final cols = (count / perCol).ceil();
  pw.Widget bubble(String l) => pw.Container(
        width: 13,
        height: 13,
        margin: const pw.EdgeInsets.symmetric(horizontal: 1.5),
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: _navy, width: 0.7)),
        child: pw.Text(l, style: const pw.TextStyle(fontSize: 6.5, color: _navy)),
      );
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: _navy,
      child: pw.Row(children: [
        pw.Text('OMR ANSWER SHEET',
            style:
                pw.TextStyle(color: PdfColors.white, fontSize: 13, fontWeight: pw.FontWeight.bold, letterSpacing: 1.4)),
        pw.SizedBox(width: 12),
        pw.Expanded(
            child:
                t(spec.title, const pw.TextStyle(color: PdfColors.white, fontSize: 9), textAlign: pw.TextAlign.right)),
      ]),
    ),
    pw.SizedBox(height: 12),
    pw.Row(children: [blank('Name', flex: 3), blank('Roll no.', flex: 2), blank('Signature', flex: 2)]),
    pw.SizedBox(height: 8),
    pw.Text(
        'Use a black or blue ball-point pen. Darken one circle completely for each question. Do not make stray marks.',
        style: const pw.TextStyle(fontSize: 8.5, color: _grey)),
    pw.SizedBox(height: 12),
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      for (var c = 0; c < cols; c++)
        pw.Expanded(
          child: pw.Container(
            margin: const pw.EdgeInsets.symmetric(horizontal: 4),
            padding: const pw.EdgeInsets.all(6),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.6)),
            child: pw.Column(children: [
              for (var r = 0; r < perCol && c * perCol + r < count; r++)
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2.4),
                  color: r.isOdd ? _soft : null,
                  child: pw.Row(children: [
                    pw.SizedBox(
                      width: 20,
                      child: pw.Text('${c * perCol + r + 1}',
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                    ),
                    pw.SizedBox(width: 5),
                    for (var o = 0; o < optionCount.clamp(2, 6); o++) bubble(_letter(o)),
                  ]),
                ),
            ]),
          ),
        ),
      for (var c = cols; c < 4; c++) pw.Expanded(child: pw.SizedBox()),
    ]),
  ]);
}

/// Full-screen preview with share, save and print.
class PaperPreviewScreen extends StatelessWidget {
  final PaperSpec spec;
  final List<PaperQuestion> questions;
  const PaperPreviewScreen({super.key, required this.spec, required this.questions});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(spec.showMyAnswers ? 'Answers PDF' : 'Question paper')),
        body: PdfPreview(
          build: (_) => buildPaperPdf(spec, questions),
          pdfFileName: spec.fileName,
          canChangeOrientation: false,
          canChangePageFormat: false,
          canDebug: false,
          allowPrinting: true,
          allowSharing: true,
          loadingWidget: const Center(child: CircularProgressIndicator()),
        ),
      );
}

/// Pro: opens the PDF preview (print, share, save). Free users see the Pro sheet instead.
Future<void> openPaperPdf(BuildContext context, PaperSpec spec, List<PaperQuestion> questions) async {
  if (!isProUser) {
    await showProSheet(context, reason: 'Download question papers, mock tests and quizzes as PDF with Pro.');
    return;
  }
  if (questions.isEmpty) return;
  await Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => PaperPreviewScreen(spec: spec, questions: questions)));
}

/// The server stores 1/3 negative marking as 0.33; print it as an exact third.
double negativeFraction(num? n) => n == null ? 0 : ((n - 0.33).abs() < 0.001 ? 1 / 3 : n.toDouble());
