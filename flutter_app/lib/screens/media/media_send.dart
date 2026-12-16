import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:video_compress/video_compress.dart';
import 'package:video_player/video_player.dart';

import '../../app_theme.dart';
import '../../models/group_message_model.dart';
import '../../services/api_service.dart';
import '../../services/chat_service.dart';
import '../../services/media_cache.dart';
import '../../widgets/chat_media_widgets.dart';
import '../../widgets/tg_widgets.dart';

/// A video or file ready to upload: already compressed/trimmed, with its caption and preview.
class PreparedMedia {
  final String path;
  final String kind; // 'video' | 'file'
  final String name;
  final int size;
  final int? durationMs;
  final int? width;
  final int? height;
  final String? thumbBase64;
  final String caption;

  const PreparedMedia({
    required this.path,
    required this.kind,
    required this.name,
    required this.size,
    this.durationMs,
    this.width,
    this.height,
    this.thumbBase64,
    this.caption = '',
  });

  /// What the pending bubble shows while uploading (id 0 = not on the server yet).
  ChatMedia toPendingMedia() => ChatMedia(
        id: 0,
        kind: kind,
        name: name,
        size: size,
        durationMs: durationMs,
        width: width,
        height: height,
        thumb: thumbBase64,
      );
}

/// Uploads [p] while publishing progress under [key] ('up:<pendingMessageId>', which the pending
/// bubble shows and can cancel), then keeps the file as this phone's copy.
Future<ChatMedia> uploadPreparedMedia(ChatService chat, ApiService api, PreparedMedia p, String key) async {
  final cache = MediaCache.instance;
  final progress = cache.progress(key)..value = 0;
  final token = cache.uploadToken(key);
  try {
    final media = await chat.uploadChatMedia(
      api,
      filePath: p.path,
      kind: p.kind,
      name: p.name,
      durationMs: p.durationMs,
      width: p.width,
      height: p.height,
      thumbBase64: p.thumbBase64,
      cancelToken: token,
      onProgress: (sent, total) {
        if (total > 0) progress.value = (sent / total).clamp(0.0, 1.0);
      },
    );
    await cache.adopt(media, p.path);
    return media;
  } finally {
    cache.endUpload(key);
  }
}

/// True when the user cancelled an upload from the pending bubble.
bool isUploadCancelled(Object e) => e is DioException && CancelToken.isCancel(e);

// ---------------------------------------------------------------------------------------------
// Photo editor (crop, rotate, draw, text, emoji, filters, blur), Telegram style.

/// Opens the photo editor on [path]. Returns the edited JPEG's path, or null if cancelled.
Future<String?> editPhoto(BuildContext context, String path) async {
  Uint8List? edited;
  await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (ctx) => ProImageEditor.file(
      File(path),
      configs: const ProImageEditorConfigs(
        imageGeneration: ImageGenerationConfigs(
          outputFormat: OutputFormat.jpg,
          jpegQuality: 88,
          maxOutputSize: Size(2048, 2048),
        ),
      ),
      callbacks: ProImageEditorCallbacks(
        onImageEditingComplete: (bytes) async => edited = bytes,
        onCloseEditor: (_) {
          if (Navigator.of(ctx).canPop()) Navigator.of(ctx).pop();
        },
      ),
    ),
  ));
  final bytes = edited;
  if (bytes == null || bytes.isEmpty) return null;
  final dir = await getTemporaryDirectory();
  final out = File('${dir.path}${Platform.pathSeparator}edited_${DateTime.now().millisecondsSinceEpoch}.jpg');
  await out.writeAsBytes(bytes, flush: true);
  return out.path;
}

// ---------------------------------------------------------------------------------------------
// Picking.

/// Picks a video from the gallery (or records one) and opens the send screen.
Future<PreparedMedia?> pickAndPrepareVideo(BuildContext context, {bool camera = false}) async {
  final XFile? picked;
  try {
    picked = await ImagePicker().pickVideo(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxDuration: const Duration(minutes: 10),
    );
  } catch (_) {
    if (context.mounted) showTgSnack(context, 'Could not open videos.');
    return null;
  }
  if (picked == null || !context.mounted) return null;
  return Navigator.of(context, rootNavigator: true).push<PreparedMedia>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => VideoSendScreen(path: picked!.path, name: picked.name),
  ));
}

/// Picks any document (PDF, notes, slides, zip...) and asks for an optional caption.
Future<PreparedMedia?> pickAndPrepareFile(BuildContext context) async {
  PlatformFile? f;
  try {
    f = await FilePicker.pickFile();
  } catch (_) {
    if (context.mounted) showTgSnack(context, 'Could not open files.');
    return null;
  }
  if (f == null || !context.mounted) return null;
  final picked = f;
  String? path = picked.path;
  int size;
  try {
    if (path == null) {
      // Content from a provider (Drive, Downloads...): copy it into the app's temp folder first.
      final dir = await getTemporaryDirectory();
      final out = File('${dir.path}${Platform.pathSeparator}pick_${DateTime.now().millisecondsSinceEpoch}_${picked.name}');
      await picked.xFile.saveTo(out.path);
      path = out.path;
    }
    size = await File(path).length();
  } catch (_) {
    if (context.mounted) showTgSnack(context, 'Could not read that file.');
    return null;
  }
  if (!context.mounted) return null;
  if (size > MediaCache.maxUploadBytes) {
    showTgSnack(context, 'Files can be up to ${MediaCache.maxUploadBytes >> 20} MB.');
    return null;
  }
  final filePath = path;
  return showModalBottomSheet<PreparedMedia>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => _FileSendSheet(path: filePath, name: picked.name, size: size),
  );
}

class _FileSendSheet extends StatefulWidget {
  final String path;
  final String name;
  final int size;
  const _FileSendSheet({required this.path, required this.name, required this.size});

  @override
  State<_FileSendSheet> createState() => _FileSendSheetState();
}

class _FileSendSheetState extends State<_FileSendSheet> {
  final _caption = TextEditingController();

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  void _send() {
    Navigator.pop(
      context,
      PreparedMedia(
        path: widget.path,
        kind: 'file',
        name: widget.name,
        size: widget.size,
        caption: _caption.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final media = ChatMedia(id: 0, kind: 'file', name: widget.name, size: widget.size);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TgSheetHandle(),
              Text('Send file', style: tgStyle(17, w: FontWeight.w600)),
              const SizedBox(height: 14),
              Row(
                children: [
                  FileTypeBadge(media: media, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.name,
                            maxLines: 2, overflow: TextOverflow.ellipsis, style: tgStyle(15, w: FontWeight.w500)),
                        const SizedBox(height: 2),
                        Text(fileSubtitle(media), style: tgStyle(13, color: c.sub)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _caption,
                      autofocus: false,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Add a caption...', counterText: ''),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _send,
                    style: IconButton.styleFrom(backgroundColor: kPrimary, foregroundColor: Colors.white),
                    icon: const Icon(Icons.send_rounded),
                    tooltip: 'Send',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('Kept on the server for 2 days; it stays on phones that open it.',
                  style: tgStyle(12, color: c.hint)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Video send screen: preview, trim, SD/HD, mute, caption. Compresses on the phone before upload.

class VideoSendScreen extends StatefulWidget {
  final String path;
  final String name;
  const VideoSendScreen({super.key, required this.path, required this.name});

  @override
  State<VideoSendScreen> createState() => _VideoSendScreenState();
}

class _VideoSendScreenState extends State<VideoSendScreen> {
  late final VideoPlayerController _player;
  final _caption = TextEditingController();
  bool _ready = false;
  bool _failed = false;
  bool _hd = false;
  bool _muted = false;
  RangeValues _trim = const RangeValues(0, 1);
  double? _compressing;
  Subscription? _progressSub;
  int _originalSize = 0;

  Duration get _duration => _player.value.duration;
  Duration get _start => _duration * _trim.start;
  Duration get _end => _duration * _trim.end;
  Duration get _length => _end - _start;
  bool get _trimmed => _trim.start > 0.001 || _trim.end < 0.999;

  /// Rough size after compression: about 1.2 Mbit/s for SD, 3 Mbit/s for HD (audio included).
  int get _estimatedBytes => (_length.inMilliseconds / 1000 * (_hd ? 3.0 : 1.2) * 1024 * 1024 / 8).round();

  @override
  void initState() {
    super.initState();
    _player = VideoPlayerController.file(File(widget.path));
    _init();
  }

  Future<void> _init() async {
    try {
      _originalSize = await File(widget.path).length();
      await _player.initialize();
      await _player.setLooping(false);
      _player.addListener(_onTick);
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onTick() {
    if (!_ready) return;
    final pos = _player.value.position;
    // Keep playback inside the trimmed range.
    if (_player.value.isPlaying && pos >= _end) {
      _player.pause();
      _player.seekTo(_start);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _progressSub?.unsubscribe();
    _player.removeListener(_onTick);
    _player.dispose();
    _caption.dispose();
    if (_compressing != null) VideoCompress.cancelCompression();
    super.dispose();
  }

  void _togglePlay() {
    if (_player.value.isPlaying) {
      _player.pause();
    } else {
      final pos = _player.value.position;
      if (pos < _start || pos >= _end) _player.seekTo(_start);
      _player.play();
    }
  }

  Future<void> _send() async {
    if (!_ready || _compressing != null) return;
    if (_length.inMilliseconds < 500) {
      showTgSnack(context, 'The video is too short.');
      return;
    }
    await _player.pause();
    setState(() => _compressing = 0);
    try {
      String outPath = widget.path;
      int outSize = _originalSize;
      // Already small, untouched HD clips go as they are; everything else is re-encoded.
      final sendOriginal = _hd && !_trimmed && !_muted && _originalSize <= 16 * 1024 * 1024;
      if (!sendOriginal) {
        _progressSub = VideoCompress.compressProgress$.subscribe((p) {
          if (mounted) setState(() => _compressing = (p / 100).clamp(0.0, 1.0));
        });
        final info = await VideoCompress.compressVideo(
          widget.path,
          quality: _hd ? VideoQuality.Res1280x720Quality : VideoQuality.Res640x480Quality,
          startTime: _trimmed ? _start.inSeconds : null,
          duration: _trimmed ? (_length.inMilliseconds / 1000).ceil() : null,
          includeAudio: !_muted,
          deleteOrigin: false,
        );
        _progressSub?.unsubscribe();
        _progressSub = null;
        final p = info?.path;
        if (p == null) throw StateError('compress');
        outPath = p;
        outSize = info?.filesize ?? await File(p).length();
      }
      if (outSize > MediaCache.maxUploadBytes) {
        if (mounted) {
          setState(() => _compressing = null);
          showTgSnack(context, 'Still over ${MediaCache.maxUploadBytes >> 20} MB. Trim it shorter or choose SD.');
        }
        return;
      }
      final thumb = await makeVideoThumb(outPath);
      final durationMs = sendOriginal ? _duration.inMilliseconds : _length.inMilliseconds;
      final base = widget.name.contains('.') ? widget.name.substring(0, widget.name.lastIndexOf('.')) : widget.name;
      if (!mounted) return;
      Navigator.pop(
        context,
        PreparedMedia(
          path: outPath,
          kind: 'video',
          name: '${base.isEmpty ? 'video' : base}.mp4',
          size: outSize,
          durationMs: durationMs,
          width: thumb?.width,
          height: thumb?.height,
          thumbBase64: thumb?.base64,
          caption: _caption.text.trim(),
        ),
      );
    } catch (_) {
      _progressSub?.unsubscribe();
      _progressSub = null;
      if (mounted) {
        setState(() => _compressing = null);
        showTgSnack(context, 'Could not prepare this video.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _player.value;
    return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text('Send video', style: tgStyle(17, w: FontWeight.w600, color: Colors.white)),
          actions: [
            IconButton(
              tooltip: _muted ? 'Sound off' : 'Sound on',
              onPressed: _compressing != null ? null : () => setState(() => _muted = !_muted),
              icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: Colors.white),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: _QualityToggle(
                hd: _hd,
                onChanged: _compressing != null ? null : (hd) => setState(() => _hd = hd),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: _failed
                      ? Text('This video can\'t be played on this phone.', style: tgStyle(14, color: Colors.white70))
                      : !_ready
                          ? const CircularProgressIndicator(color: Colors.white)
                          : GestureDetector(
                              onTap: _togglePlay,
                              child: AspectRatio(
                                aspectRatio: v.aspectRatio,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    VideoPlayer(_player),
                                    if (!v.isPlaying)
                                      Container(
                                        width: 60,
                                        height: 60,
                                        decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                                        child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 38),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                ),
              ),
              if (_ready) _buildTrimmer(),
              _buildComposer(),
            ],
          ),
        ),
    );
  }

  Widget _buildTrimmer() {
    final over = _estimatedBytes > MediaCache.maxUploadBytes;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Column(
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: kPrimary,
              inactiveTrackColor: Colors.white24,
              thumbColor: Colors.white,
              overlayColor: kPrimary.withValues(alpha: 0.2),
              trackHeight: 6,
            ),
            child: RangeSlider(
              values: _trim,
              min: 0,
              max: 1,
              onChanged: _compressing != null
                  ? null
                  : (r) {
                      final minGap = _duration.inMilliseconds > 0 ? 1000 / _duration.inMilliseconds : 0.05;
                      if (r.end - r.start < minGap) return;
                      final movedStart = r.start != _trim.start;
                      setState(() => _trim = r);
                      _player.seekTo(movedStart ? _start : _end - const Duration(milliseconds: 300));
                    },
            ),
          ),
          Row(
            children: [
              Text(formatMediaDuration(_start), style: tgStyle(12.5, color: Colors.white70)),
              const Spacer(),
              Text(
                '${formatMediaDuration(_length)} · ~${formatBytes(_estimatedBytes)}',
                style: tgStyle(12.5, w: FontWeight.w500, color: over ? const Color(0xFFFF8A80) : Colors.white),
              ),
              const Spacer(),
              Text(formatMediaDuration(_end), style: tgStyle(12.5, color: Colors.white70)),
            ],
          ),
          if (over)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Too long for ${MediaCache.maxUploadBytes >> 20} MB: trim it${_hd ? ' or switch to SD' : ''}.',
                style: tgStyle(12, color: const Color(0xFFFF8A80)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    final busy = _compressing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _caption,
              enabled: busy == null,
              minLines: 1,
              maxLines: 4,
              maxLength: 2000,
              style: tgStyle(15, color: Colors.white),
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Add a caption...',
                counterText: '',
                hintStyle: tgStyle(15, color: Colors.white54),
                filled: true,
                fillColor: Colors.white12,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                enabledBorder:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                focusedBorder:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 50,
            height: 50,
            child: busy != null
                ? Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: busy > 0 ? busy : null,
                        color: kPrimary,
                        backgroundColor: Colors.white12,
                        strokeWidth: 3,
                      ),
                      Text('${(busy * 100).round()}%', style: tgStyle(11, color: Colors.white)),
                    ],
                  )
                : IconButton.filled(
                    onPressed: _ready ? _send : null,
                    style: IconButton.styleFrom(backgroundColor: kPrimary, foregroundColor: Colors.white),
                    icon: const Icon(Icons.send_rounded),
                    tooltip: 'Send',
                  ),
          ),
        ],
      ),
    );
  }
}

class _QualityToggle extends StatelessWidget {
  final bool hd;
  final ValueChanged<bool>? onChanged;
  const _QualityToggle({required this.hd, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget seg(String label, bool value) {
      final on = hd == value;
      return GestureDetector(
        onTap: onChanged == null ? null : () => onChanged!(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: on ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(label, style: tgStyle(12.5, w: FontWeight.w700, color: on ? Colors.black : Colors.white70)),
        ),
      );
    }

    return Semantics(
      label: hd ? 'Quality HD' : 'Quality SD',
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(16)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [seg('SD', false), seg('HD', true)]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Tiny preview kept in the database (a few KB), so the bubble has a picture even after expiry.

typedef VideoThumb = ({String base64, int width, int height});

Future<VideoThumb?> makeVideoThumb(String videoPath) async {
  try {
    final frame = await VideoCompress.getByteThumbnail(videoPath, quality: 80, position: -1);
    if (frame == null || frame.isEmpty) return null;
    return await compute(shrinkThumb, frame);
  } catch (_) {
    return null;
  }
}

/// Downscales a frame to a ~160px JPEG and returns it base64-encoded with the frame's size.
VideoThumb? shrinkThumb(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final small = decoded.width >= decoded.height
      ? img.copyResize(decoded, width: 160)
      : img.copyResize(decoded, height: 160);
  var quality = 60;
  var jpg = img.encodeJpg(small, quality: quality);
  while (jpg.length > 12 * 1024 && quality > 25) {
    quality -= 15;
    jpg = img.encodeJpg(small, quality: quality);
  }
  return (base64: base64Encode(jpg), width: decoded.width, height: decoded.height);
}
