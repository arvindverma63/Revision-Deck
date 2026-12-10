import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';

/// Max characters sent to the AI Tutor from one scan.
const kScanMaxChars = 2000;

/// What the scan screen returns: either edited OCR text, or the photo to send to the vision tutor.
class ScanResult {
  final String? text;
  final String? photoPath;
  const ScanResult.text(String this.text) : photoPath = null;
  const ScanResult.photo(String this.photoPath) : text = null;
}

/// Photo → on-device text (Google ML Kit, free and offline) → editable question.
/// Pops with a [ScanResult], or null if the user backs out. Normally only the text is sent to the AI;
/// for handwriting or diagrams the student can choose to send the photo itself.
class ScanQuestionScreen extends StatefulWidget {
  final ImageSource source;
  const ScanQuestionScreen({super.key, required this.source});

  @override
  State<ScanQuestionScreen> createState() => _ScanQuestionScreenState();
}

class _ScanQuestionScreenState extends State<ScanQuestionScreen> {
  final _picker = ImagePicker();
  final _text = TextEditingController();
  String? _path;
  Size? _imageSize;
  List<TextBlock> _blocks = [];
  final Set<int> _selected = {};
  bool _hindi = false;
  bool _reading = false;
  bool _edited = false;
  bool _settingText = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      if (!_settingText) _edited = true;
      setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _pick(widget.source, closeIfCancelled: true));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source, {bool closeIfCancelled = false}) async {
    XFile? f;
    try {
      // Higher resolution than chat photos: small print needs it for good OCR.
      f = await _picker.pickImage(source: source, maxWidth: 2000, maxHeight: 2000, imageQuality: 92);
    } catch (_) {
      if (mounted) showTgSnack(context, 'Could not open the camera or gallery.');
    }
    if (!mounted) return;
    if (f == null) {
      if (closeIfCancelled && _path == null) Navigator.pop(context);
      return;
    }
    final bytes = await File(f.path).readAsBytes();
    final decoded = await decodeImageFromList(bytes);
    if (!mounted) return;
    setState(() {
      _path = f!.path;
      _imageSize = Size(decoded.width.toDouble(), decoded.height.toDouble());
      _blocks = [];
      _selected.clear();
    });
    decoded.dispose();
    await _recognize();
  }

  Future<void> _recognize() async {
    final path = _path;
    if (path == null) return;
    setState(() => _reading = true);
    final recognizer =
        TextRecognizer(script: _hindi ? TextRecognitionScript.devanagiri : TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(InputImage.fromFilePath(path));
      if (!mounted) return;
      final blocks = [...result.blocks]..sort(_readingOrder);
      setState(() {
        _blocks = blocks;
        _selected
          ..clear()
          ..addAll(List.generate(blocks.length, (i) => i));
        _edited = false;
      });
      _rebuildText();
    } catch (_) {
      if (mounted) showTgSnack(context, "Couldn't read text from this photo. Try another one.");
    } finally {
      await recognizer.close();
      if (mounted) setState(() => _reading = false);
    }
  }

  /// Top-to-bottom, then left-to-right for blocks on roughly the same line.
  static int _readingOrder(TextBlock a, TextBlock b) {
    final dy = a.boundingBox.top - b.boundingBox.top;
    final lineHeight = (a.boundingBox.height < b.boundingBox.height ? a.boundingBox.height : b.boundingBox.height);
    if (dy.abs() < lineHeight * 0.5) return a.boundingBox.left.compareTo(b.boundingBox.left);
    return dy.sign.toInt();
  }

  void _rebuildText() {
    final parts = [for (var i = 0; i < _blocks.length; i++) if (_selected.contains(i)) _blocks[i].text.trim()];
    _settingText = true;
    _text.text = parts.where((p) => p.isNotEmpty).join('\n');
    _settingText = false;
    _edited = false;
  }

  Future<void> _toggle(int i) async {
    if (_edited) {
      final ok = await confirmTg(context,
          title: 'Replace your edits?',
          message: 'Changing the selected boxes rebuilds the text from the photo.',
          confirmLabel: 'Replace');
      if (!ok || !mounted) return;
    }
    setState(() => _selected.contains(i) ? _selected.remove(i) : _selected.add(i));
    _rebuildText();
  }

  void _setScript(bool hindi) {
    if (_hindi == hindi || _reading) return;
    setState(() => _hindi = hindi);
    _recognize();
  }

  void _solve() {
    final q = _text.text.trim();
    if (q.isEmpty) return;
    Navigator.pop(context, ScanResult.text(q.length > kScanMaxChars ? q.substring(0, kScanMaxChars) : q));
  }

  void _sendPhoto() {
    final path = _path;
    if (path == null) return;
    Navigator.pop(context, ScanResult.photo(path));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        title: const Text('Scan a question'),
        actions: [
          IconButton(
            icon: const Icon(Icons.photo_camera_outlined),
            tooltip: 'Retake photo',
            onPressed: _reading ? null : () => _pick(ImageSource.camera),
          ),
          IconButton(
            icon: const Icon(Icons.photo_library_outlined),
            tooltip: 'Choose another photo',
            onPressed: _reading ? null : () => _pick(ImageSource.gallery),
          ),
        ],
      ),
      body: _path == null
          ? const Center(child: CircularProgressIndicator(color: kPrimary))
          : SafeArea(
              child: Column(
                children: [
                  Expanded(child: _photo()),
                  _panel(),
                ],
              ),
            ),
    );
  }

  Widget _photo() {
    final size = _imageSize!;
    return Container(
      color: Colors.black,
      alignment: Alignment.center,
      child: LayoutBuilder(builder: (context, box) {
        final scale = [box.maxWidth / size.width, box.maxHeight / size.height].reduce((a, b) => a < b ? a : b);
        final w = size.width * scale, h = size.height * scale;
        return SizedBox(
          width: w,
          height: h,
          child: Stack(
            children: [
              Positioned.fill(child: Image.file(File(_path!), fit: BoxFit.fill)),
              for (var i = 0; i < _blocks.length; i++) _blockBox(i, _blocks[i].boundingBox, scale),
              if (_reading)
                Positioned.fill(
                  child: Container(
                    color: Colors.black45,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(color: Colors.white),
                        const SizedBox(height: 12),
                        Text('Reading text…', style: tgStyle(14, color: Colors.white)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      }),
    );
  }

  Widget _blockBox(int i, ui.Rect r, double scale) {
    final on = _selected.contains(i);
    return Positioned(
      left: r.left * scale - 2,
      top: r.top * scale - 2,
      width: r.width * scale + 4,
      height: r.height * scale + 4,
      child: GestureDetector(
        onTap: () => _toggle(i),
        child: Container(
          decoration: BoxDecoration(
            color: on ? kPrimary.withValues(alpha: 0.18) : Colors.black.withValues(alpha: 0.35),
            border: Border.all(color: on ? kPrimary : Colors.white54, width: on ? 2 : 1),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }

  Widget _panel() {
    final c = context.tg;
    final empty = !_reading && _blocks.isEmpty;
    return Container(
      decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.divider))),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  empty
                      ? 'No printed text found. Handwritten? Send the photo instead.'
                      : 'Tap boxes to include or skip text. Fix any wrong symbols below.',
                  style: tgStyle(12.5, color: empty ? kDanger : c.sub),
                ),
              ),
              const SizedBox(width: 8),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('English')),
                  ButtonSegment(value: true, label: Text('हिंदी')),
                ],
                selected: {_hindi},
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                onSelectionChanged: (s) => _setScript(s.first),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 170),
            child: TextField(
              controller: _text,
              minLines: 3,
              maxLines: null,
              style: tgStyle(15, color: c.text, height: 1.35),
              decoration: InputDecoration(
                hintText: 'The question text appears here. You can type or fix it too.',
                hintStyle: tgStyle(14, color: c.hint),
                isDense: true,
                filled: true,
                fillColor: c.bg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c.divider)),
                enabledBorder:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c.divider)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kPrimary, width: 1.5)),
                counterText: '',
              ),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _text.text.trim().isEmpty || _reading ? null : _solve,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Solve with AI Tutor'),
            style: FilledButton.styleFrom(
              backgroundColor: kPrimary,
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: _reading ? null : _sendPhoto,
            icon: const Icon(Icons.image_outlined, size: 20),
            label: Text(empty ? 'Send photo to AI Tutor (2 credits)' : 'Handwritten or a diagram? Send photo (2 credits)'),
            style: TextButton.styleFrom(foregroundColor: kPrimary, minimumSize: const Size.fromHeight(38)),
          ),
        ],
      ),
    );
  }
}
