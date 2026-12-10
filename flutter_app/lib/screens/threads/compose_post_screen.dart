import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/post_model.dart';
import '../../services/api_service.dart';
import '../../services/post_service.dart';
import '../../utils/image_presets.dart';
import '../../widgets/chat_widgets.dart' show pickExam;
import '../../widgets/tg_widgets.dart';

/// Full-screen editor for a new Threads post. Pops with the created [PostModel].
class ComposePostScreen extends StatefulWidget {
  final String defaultExam;
  final String initialCategory;
  final String initialText;
  const ComposePostScreen({
    super.key,
    this.defaultExam = '',
    this.initialCategory = 'general',
    this.initialText = '',
  });

  @override
  State<ComposePostScreen> createState() => _ComposePostScreenState();
}

class _ComposePostScreenState extends State<ComposePostScreen> {
  static const _maxChars = 3000;
  late final _text = TextEditingController(text: widget.initialText);
  final _picker = ImagePicker();
  late String _category = widget.initialCategory;
  late String _exam = widget.defaultExam;
  String? _imagePath;
  bool _posting = false;
  String _myName = '';
  String? _myAvatar;

  bool get _hasContent => _text.text.trim().isNotEmpty || _imagePath != null;
  // Only ask before discarding if the user changed something (a prefilled #tag alone doesn't count).
  bool get _dirty => _text.text.trim() != widget.initialText.trim() || _imagePath != null;
  bool get _canPost => _hasContent && !_posting && _text.text.length <= _maxChars;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    context.read<ApiService>().me().then((me) {
      if (!mounted) return;
      final av = (me['avatar_url'] ?? '').toString().trim();
      setState(() {
        _myName = (me['name'] ?? '').toString();
        _myAvatar = av.isEmpty ? null : av;
        if (_exam.isEmpty) _exam = (me['exam'] ?? '').toString();
      });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final f = await pickOptimizedImage(_picker, source, ImageUploadUse.chat);
      if (f != null && mounted) setState(() => _imagePath = f.path);
    } catch (_) {
      if (mounted) showTgSnack(context, 'Could not open the image picker.');
    }
  }

  Future<void> _post() async {
    if (!_canPost) return;
    FocusScope.of(context).unfocus();
    setState(() => _posting = true);
    final svc = PostService(context.read<ApiService>());
    try {
      String? url;
      if (_imagePath != null) url = await svc.uploadImage(_imagePath!);
      final post = await svc.create(body: _text.text.trim(), category: _category, exam: _exam, imageUrl: url);
      if (!mounted) return;
      Navigator.pop(context, post);
    } catch (e) {
      if (!mounted) return;
      setState(() => _posting = false);
      showTgSnack(context, apiErrorMessage(e, "Couldn't post. Check your connection and try again."));
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty || _posting) return !_posting;
    return confirmTg(context,
        title: 'Discard post?', message: "What you've written will be lost.", confirmLabel: 'Discard', danger: true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final len = _text.text.length;
    return PopScope(
      canPop: !_dirty && !_posting,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: c.surface,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Close',
            onPressed: () => Navigator.maybePop(context),
          ),
          title: const Text('New post'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Center(
                child: FilledButton(
                  onPressed: _canPost ? _post : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: kHeader,
                    disabledBackgroundColor: Colors.white.withValues(alpha: 0.35),
                    disabledForegroundColor: Colors.white.withValues(alpha: 0.8),
                    minimumSize: const Size(72, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: const StadiumBorder(),
                    textStyle: tgStyle(15, w: FontWeight.w600),
                  ),
                  child: _posting
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: kHeader))
                      : const Text('Post'),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  children: [
                    Row(
                      children: [
                        TgAvatar(name: _myName.isEmpty ? 'Me' : _myName, imageUrl: _myAvatar, size: 42),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_myName.isEmpty ? 'You' : _myName,
                                  style: tgStyle(15.5, w: FontWeight.w600, color: c.text)),
                              const SizedBox(height: 3),
                              _AudienceChip(
                                exam: _exam,
                                onTap: _posting
                                    ? null
                                    : () async {
                                        final v = await pickExam(context, _exam.isEmpty ? 'GATE' : _exam);
                                        if (v != null && mounted) setState(() => _exam = v);
                                      },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text('Topic', style: tgStyle(13, w: FontWeight.w600, color: c.sub)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final cat in kPostCategories)
                          ChoiceChip(
                            selected: _category == cat.id,
                            showCheckmark: false,
                            avatar: Icon(cat.icon, size: 16, color: _category == cat.id ? Colors.white : cat.color),
                            label: Text(cat.label),
                            labelStyle: tgStyle(13.5,
                                w: FontWeight.w500, color: _category == cat.id ? Colors.white : c.text),
                            selectedColor: cat.color,
                            backgroundColor: c.surface,
                            side: BorderSide(color: _category == cat.id ? Colors.transparent : c.divider),
                            shape: const StadiumBorder(),
                            visualDensity: VisualDensity.compact,
                            onSelected: _posting ? null : (_) => setState(() => _category = cat.id),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _text,
                      autofocus: true,
                      enabled: !_posting,
                      minLines: 5,
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      style: tgStyle(17, color: c.text, height: 1.4),
                      decoration: InputDecoration(
                        hintText: _hintFor(_category),
                        hintStyle: tgStyle(17, color: c.hint, height: 1.4),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                    if (_imagePath != null) ...[
                      const SizedBox(height: 8),
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: kIsWeb
                                ? Image.network(_imagePath!, fit: BoxFit.cover, width: double.infinity, height: 260)
                                : Image.file(File(_imagePath!), fit: BoxFit.cover, width: double.infinity, height: 260),
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Material(
                              color: Colors.black54,
                              shape: const CircleBorder(),
                              child: IconButton(
                                icon: const Icon(Icons.close, color: Colors.white, size: 20),
                                tooltip: 'Remove photo',
                                onPressed: _posting ? null : () => setState(() => _imagePath = null),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: c.divider))),
                padding: const EdgeInsets.fromLTRB(6, 2, 16, 2),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.photo_library_outlined, color: kPrimary),
                      tooltip: 'Add photo',
                      onPressed: _posting ? null : () => _pickImage(ImageSource.gallery),
                    ),
                    IconButton(
                      icon: const Icon(Icons.photo_camera_outlined, color: kPrimary),
                      tooltip: 'Take photo',
                      onPressed: _posting ? null : () => _pickImage(ImageSource.camera),
                    ),
                    const Spacer(),
                    if (len > _maxChars - 300)
                      Text('${_maxChars - len}',
                          style: tgStyle(13, w: FontWeight.w600, color: len > _maxChars ? kDanger : c.sub)),
                    const SizedBox(width: 10),
                    Text('Public · anyone can see', style: tgStyle(12.5, color: c.hint)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _hintFor(String cat) => switch (cat) {
        'exam' => 'Share exam news: dates, admit cards, syllabus changes…',
        'result' => 'How did it go? Share your result or rank…',
        'doubt' => 'Ask your doubt. Add a photo of the question if it helps…',
        'resource' => 'Share a useful book, video, notes or link…',
        'motivation' => 'Share what keeps you going…',
        _ => 'What do you want to share? Add #tags so others can find it.',
      };
}

class _AudienceChip extends StatelessWidget {
  final String exam;
  final VoidCallback? onTap;
  const _AudienceChip({required this.exam, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 3, 4, 3),
        decoration: BoxDecoration(
          border: Border.all(color: kPrimary.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.school_outlined, size: 14, color: kPrimary),
            const SizedBox(width: 4),
            Text(exam.isEmpty ? 'Choose exam' : exam, style: tgStyle(12.5, w: FontWeight.w600, color: kPrimary)),
            Icon(Icons.arrow_drop_down, size: 18, color: c.sub),
          ],
        ),
      ),
    );
  }
}
