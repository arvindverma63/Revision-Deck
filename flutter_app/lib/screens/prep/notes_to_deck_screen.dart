import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdfx/pdfx.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../widgets/pro_widgets.dart';
import '../../widgets/tg_widgets.dart';
import 'prep_widgets.dart';

const _freePages = 1;
const _proPages = 8;

class _Page {
  final Uint8List bytes;
  final String name;
  const _Page(this.bytes, this.name);
}

/// Photos of notes (or PDF pages rendered on the phone) → an AI flashcard deck.
class NotesToDeckScreen extends StatefulWidget {
  const NotesToDeckScreen({super.key});

  @override
  State<NotesToDeckScreen> createState() => _NotesToDeckScreenState();
}

class _NotesToDeckScreenState extends State<NotesToDeckScreen> {
  @override
  void initState() {
    super.initState();
    explorePrepTool('notes');
  }

  final _picker = ImagePicker();
  final _title = TextEditingController();
  final List<_Page> _pages = [];
  String _source = 'photo';
  double _count = 15;
  String _level = 'medium';
  bool _busy = false;
  String? _busyText;

  int get _maxPages => isProUser ? _proPages : _freePages;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  bool _roomOrUpsell() {
    if (_pages.length < _maxPages) return true;
    if (!isProUser) {
      showProSheet(context,
          reason: 'Free reads 1 photo per deck (1 deck a day). Pro reads up to $_proPages photos or PDF pages, 10 decks a day.');
    } else {
      showTgSnack(context, 'Up to $_proPages pages per deck');
    }
    return false;
  }

  Future<void> _addPhoto(ImageSource src) async {
    if (_source == 'pdf') {
      setState(() {
      _pages.clear();
      _source = 'photo';
    });
    }
    if (!_roomOrUpsell()) return;
    try {
      if (src == ImageSource.gallery && isProUser) {
        final files = await _picker.pickMultiImage(maxWidth: 1800, maxHeight: 1800, imageQuality: 82);
        for (final f in files.take(_maxPages - _pages.length)) {
          _pages.add(_Page(await f.readAsBytes(), f.name));
        }
      } else {
        final f = await _picker.pickImage(source: src, maxWidth: 1800, maxHeight: 1800, imageQuality: 82);
        if (f != null) _pages.add(_Page(await f.readAsBytes(), f.name));
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showTgSnack(context, 'Could not open the photo');
    }
  }

  Future<void> _addPdf() async {
    if (!isProUser) {
      showProSheet(context, reason: 'PDF notes to flashcards is a Pro feature.');
      return;
    }
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (file == null) return;
    setState(() {
      _busy = true;
      _busyText = 'Reading PDF pages…';
    });
    try {
      final doc = file.path != null
          ? await PdfDocument.openFile(file.path!)
          : await PdfDocument.openData(await file.readAsBytes());
      final pages = <_Page>[];
      final n = doc.pagesCount.clamp(0, _proPages);
      for (var i = 1; i <= n; i++) {
        final page = await doc.getPage(i);
        // ~1400px on the long side keeps text sharp for the vision model and the upload small.
        final scale = 1400 / (page.width > page.height ? page.width : page.height);
        final img = await page.render(
          width: page.width * scale,
          height: page.height * scale,
          format: PdfPageImageFormat.jpeg,
          quality: 80,
          backgroundColor: '#FFFFFF',
        );
        await page.close();
        if (img != null) pages.add(_Page(img.bytes, 'page$i.jpg'));
      }
      await doc.close();
      if (!mounted) return;
      setState(() {
        _source = 'pdf';
        _pages
          ..clear()
          ..addAll(pages);
        if (_title.text.isEmpty) _title.text = file.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      });
      if (doc.pagesCount > _proPages) {
        showTgSnack(context, 'Using the first $_proPages of ${doc.pagesCount} pages');
      }
    } catch (e) {
      if (mounted) showTgSnack(context, 'Could not read this PDF');
    } finally {
      if (mounted) {
        setState(() {
        _busy = false;
        _busyText = null;
      });
      }
    }
  }

  Future<void> _create() async {
    if (_pages.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _busyText = 'Reading your notes and writing ${_count.round()} cards…';
    });
    try {
      final form = FormData.fromMap({
        'source': _source,
        'quantity': _count.round(),
        'level': _level,
        if (_title.text.trim().isNotEmpty) 'title': _title.text.trim(),
        'images[]': [
          for (final p in _pages) MultipartFile.fromBytes(p.bytes, filename: p.name),
        ],
      });
      final res = await context.read<ApiService>().postMultipart('/ai/notes-to-deck', form);
      final d = Map<String, dynamic>.from(res.data['data'] as Map);
      ApiService.decksChanged.value++;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded, color: kSuccess, size: 44),
          title: Text('${d['card_count']} cards ready'),
          content: Text('"${d['title']}" was added to My decks. Practise it from the Decks tab.',
              textAlign: TextAlign.center),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      if (!await handleProError(context, e) && mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) {
        setState(() {
        _busy = false;
        _busyText = null;
      });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final q = ApiService.aiQuota.value;
    final left = q?.remainingFor('notes');
    return Scaffold(
      appBar: AppBar(title: const Text('Notes → flashcards')),
      body: Stack(children: [
        ListView(
          padding: EdgeInsets.fromLTRB(0, 12, 0, 100 + MediaQuery.paddingOf(context).bottom),
          children: [
            PrepCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Snap your notes, get a deck', style: tgStyle(17, w: FontWeight.w700, color: c.text)),
                const SizedBox(height: 4),
                Text(
                  'Handwritten or printed, English or Hindi. AI reads the page and writes question–answer cards.'
                  '${left != null ? '  ($left left today)' : ''}',
                  style: tgStyle(13, color: c.sub, height: 1.4),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _addPhoto(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Camera'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _addPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Gallery'),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _addPdf,
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Upload a PDF'),
                      const SizedBox(width: 8),
                      if (!isProUser) const ProBadge(size: 9.5),
                    ]),
                  ),
                ),
              ]),
            ),
            if (_pages.isNotEmpty)
              PrepCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    '${_pages.length} ${_source == 'pdf' ? 'PDF page' : 'photo'}${_pages.length == 1 ? '' : 's'}',
                    style: tgStyle(14, w: FontWeight.w700, color: c.text),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 120,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _pages.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => Stack(children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(_pages[i].bytes, width: 90, height: 120, fit: BoxFit.cover),
                        ),
                        Positioned(
                          right: 2,
                          top: 2,
                          child: GestureDetector(
                            onTap: () => setState(() => _pages.removeAt(i)),
                            child: Container(
                              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                              padding: const EdgeInsets.all(3),
                              child: const Icon(Icons.close, color: Colors.white, size: 15),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ]),
              ),
            PrepCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Deck name (optional)'),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Text('Cards', style: tgStyle(14, w: FontWeight.w600, color: c.text)),
                  const Spacer(),
                  Text('${_count.round()}', style: tgStyle(15, w: FontWeight.w800, color: kPrimary)),
                ]),
                Slider(
                  value: _count,
                  min: 5,
                  max: 30,
                  divisions: 5,
                  label: '${_count.round()}',
                  onChanged: (v) => setState(() => _count = v),
                ),
                Wrap(spacing: 8, children: [
                  for (final l in const [('easy', 'Easy'), ('medium', 'Medium'), ('hard', 'Hard'), ('mixed', 'Mixed')])
                    ChoiceChip(
                      label: Text(l.$2),
                      selected: _level == l.$1,
                      onSelected: (_) => setState(() => _level = l.$1),
                    ),
                ]),
              ]),
            ),
            if (!isProUser)
              const ProUpsellCard(
                title: 'Whole chapters & PDFs with Pro',
                body: 'Up to 8 pages per deck, PDFs, and 10 decks a day.',
                margin: EdgeInsets.fromLTRB(12, 0, 12, 12),
              ),
          ],
        ),
        if (_busy && _busyText != null)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black26,
              child: Center(
                child: PrepCard(
                  margin: const EdgeInsets.symmetric(horizontal: 40),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 14),
                    Text(_busyText!, textAlign: TextAlign.center, style: tgStyle(14.5, color: c.text)),
                  ]),
                ),
              ),
            ),
          ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _pages.isEmpty || _busy ? null : _create,
            icon: const Icon(Icons.auto_awesome),
            label: Text(_pages.isEmpty ? 'Add a photo or PDF first' : 'Make ${_count.round()} flashcards'),
          ),
        ),
      ),
    );
  }
}
