import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:revision_deck/services/paper_pdf.dart';
import 'package:revision_deck/services/pdf_indic.dart';

/// Builds sample papers with local fonts (no network). Set PAPER_OUT to a folder to keep the PDFs.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fontDir = Platform.isWindows ? r'C:\Windows\Fonts' : '/usr/share/fonts/truetype/dejavu';
  final regular = File(Platform.isWindows ? '$fontDir\\arial.ttf' : '$fontDir/DejaVuSans.ttf');
  final bold = File(Platform.isWindows ? '$fontDir\\arialbd.ttf' : '$fontDir/DejaVuSans-Bold.ttf');

  final qs = [
    for (var i = 0; i < 40; i++)
      PaperQuestion(
        question: i % 3 == 0
            ? 'Which scheduling algorithm can cause starvation of low-priority processes when new high-priority processes keep arriving? (Q$i)'
            : 'What is the time complexity of building a binary heap of n elements? (Q$i)',
        options: i % 3 == 0
            ? [
                'First-come first-served',
                'Round robin with a fixed time quantum',
                'Non-preemptive priority scheduling',
                'Shortest remaining time first with ageing'
              ]
            : ['O(n)', 'O(n log n)', 'O(log n)', 'O(n²)'],
        correct: i % 4,
        explanation: 'Because of the reason explained here in one or two lines for the answer key.',
        topic: i < 15 ? 'Operating Systems' : (i < 30 ? 'Algorithms' : 'DBMS'),
        choice: i % 5 == 0 ? null : (i % 2 == 0 ? i % 4 : (i + 1) % 4),
      ),
  ];

  test('builds a paper with OMR and key, and a mock review', () async {
    if (!regular.existsSync() || !bold.existsSync()) {
      markTestSkipped('no local fonts');
      return;
    }
    final theme = pw.ThemeData.withFont(
      base: pw.Font.ttf(regular.readAsBytesSync().buffer.asByteData()),
      bold: pw.Font.ttf(bold.readAsBytesSync().buffer.asByteData()),
    );
    const spec = PaperSpec(
      title: 'GATE CSE Practice Paper 1',
      exam: 'GATE CSE',
      subtitle: 'Operating Systems, Algorithms, DBMS · Mixed difficulty',
      minutes: 48,
      marks: 2,
      negative: 1 / 3,
      omr: true,
    );
    final paper = await buildPaperPdf(spec, qs, theme: theme);
    final review = await buildPaperPdf(
      const PaperSpec(
          title: 'Mock test review', exam: 'GATE CSE', minutes: 48, marks: 1, negative: 0.25, showMyAnswers: true),
      qs,
      theme: theme,
    );
    expect(String.fromCharCodes(paper.take(5)), '%PDF-');
    expect(paper.length, greaterThan(20000));
    expect(review.length, greaterThan(10000));
    final out = Platform.environment['PAPER_OUT'];
    if (out != null) {
      File('$out/sample_paper.pdf').writeAsBytesSync(paper);
      File('$out/sample_review.pdf').writeAsBytesSync(review);
      // Optional: a real /papers/generate response saved as paper_live.json.
      final live = File('$out/paper_live.json');
      if (live.existsSync()) {
        final d = (jsonDecode(live.readAsStringSync()) as Map)['data'] as Map;
        final real =
            (d['questions'] as List).map((e) => PaperQuestion.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        final bytes = await buildPaperPdf(
          PaperSpec(
              title: '${d['title']}',
              exam: '${d['exam']}',
              subtitle: 'Indian Polity, Modern History · Hard level',
              minutes: 30,
              marks: 2,
              negative: 1 / 3,
              omr: true),
          real,
          theme: theme,
        );
        File('$out/live_paper.pdf').writeAsBytesSync(bytes);
      }
    }
  });

  test('Hindi paper: words are shaped by Flutter, not drawn letter by letter', () async {
    final hindiFont = File('$fontDir\\Nirmala.ttf');
    final hindiBold = File('$fontDir\\NirmalaB.ttf');
    if (!Platform.isWindows || !hindiFont.existsSync() || !regular.existsSync()) {
      markTestSkipped('no local Hindi font');
      return;
    }
    final theme = pw.ThemeData.withFont(
      base: pw.Font.ttf(regular.readAsBytesSync().buffer.asByteData()),
      bold: pw.Font.ttf(bold.readAsBytesSync().buffer.asByteData()),
    );
    var fontLoads = 0;
    final shaper = PdfShaper(fonts: () async {
      fontLoads++;
      return (
        latin: [regular.readAsBytesSync(), bold.readAsBytesSync()],
        indic: [hindiFont.readAsBytesSync(), hindiBold.readAsBytesSync()],
      );
    });
    final hindi = [
      const PaperQuestion(
          question: "कौन सा शब्द 'समीक्षा' का सही पर्याय है?",
          options: ['आलोचना', 'परीक्षण', 'प्रशंसा', 'विवरण'],
          correct: 0,
          explanation: 'समीक्षा का अर्थ किसी विषय की आलोचनात्मक जाँच है।',
          topic: 'हिंदी शब्दार्थ',
          choice: 1),
      const PaperQuestion(
          question: "शब्द 'प्रेम' का अर्थ क्या है?",
          options: ['स्नेह', 'द्वेष', 'क्रोध', 'घृणा'],
          correct: 0,
          explanation: 'प्रेम का अर्थ स्नेह है।',
          topic: 'हिंदी शब्दार्थ'),
      const PaperQuestion(
          question: 'हिंदी वर्णमाला में कितने स्वर हैं? (Mixed English text works too)',
          options: ['11', '13', '33', '52'],
          correct: 0,
          topic: 'हिंदी वर्णमाला'),
    ];
    final bytes = await buildPaperPdf(
      const PaperSpec(title: 'हिंदी प्रश्न पत्र', exam: 'GATE · 12 Exam', minutes: 10, marks: 1, omr: true),
      hindi,
      theme: theme,
      shaper: shaper,
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(fontLoads, 1);
    final out = Platform.environment['PAPER_OUT'];
    if (out != null) File('$out/hindi_paper.pdf').writeAsBytesSync(bytes);
  });

  test('English-only papers never load the Hindi fonts', () async {
    if (!regular.existsSync()) return;
    var loads = 0;
    final shaper = PdfShaper(fonts: () async {
      loads++;
      return (latin: <Uint8List>[], indic: <Uint8List>[]);
    });
    await buildPaperPdf(
      const PaperSpec(title: 'English', exam: 'GATE', minutes: 10, marks: 1),
      qs.take(3).toList(),
      theme: pw.ThemeData.withFont(base: pw.Font.ttf(regular.readAsBytesSync().buffer.asByteData())),
      shaper: shaper,
    );
    expect(loads, 0);
  });
}
