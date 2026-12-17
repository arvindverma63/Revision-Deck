import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../app_theme.dart';
import '../models/group_message_model.dart';
import '../services/media_cache.dart';
import 'chat_widgets.dart' show ChatBubbleImage;
import 'tg_widgets.dart';

/// "PDF · 2.3 MB" (or "Expired" when the server copy is gone and this phone has none).
String fileSubtitle(ChatMedia m, {bool expired = false}) {
  final ext = m.extension.toUpperCase();
  final size = m.size > 0 ? formatBytes(m.size) : '';
  final parts = [if (ext.isNotEmpty) ext, if (size.isNotEmpty) size, if (expired) 'expired'];
  return parts.isEmpty ? 'File' : parts.join(' · ');
}

(IconData, Color) _fileStyle(String ext) {
  switch (ext) {
    case 'pdf':
      return (Icons.picture_as_pdf_rounded, const Color(0xFFE5484D));
    case 'doc':
    case 'docx':
    case 'odt':
    case 'rtf':
    case 'txt':
    case 'md':
      return (Icons.description_rounded, const Color(0xFF3B82F6));
    case 'xls':
    case 'xlsx':
    case 'csv':
    case 'ods':
      return (Icons.table_chart_rounded, const Color(0xFF16A34A));
    case 'ppt':
    case 'pptx':
    case 'odp':
      return (Icons.slideshow_rounded, const Color(0xFFF97316));
    case 'zip':
    case 'rar':
    case '7z':
    case 'tar':
    case 'gz':
      return (Icons.folder_zip_rounded, const Color(0xFF8B5CF6));
    case 'mp3':
    case 'm4a':
    case 'aac':
    case 'wav':
    case 'ogg':
      return (Icons.audiotrack_rounded, const Color(0xFFEC4899));
    case 'jpg':
    case 'jpeg':
    case 'png':
    case 'webp':
    case 'heic':
    case 'gif':
      return (Icons.image_rounded, const Color(0xFF14B8A6));
    case 'mp4':
    case 'mov':
    case 'mkv':
    case 'webm':
      return (Icons.movie_rounded, const Color(0xFF0EA5E9));
    default:
      return (Icons.insert_drive_file_rounded, const Color(0xFF64748B));
  }
}

/// Coloured round icon for a file type.
class FileTypeBadge extends StatelessWidget {
  final ChatMedia media;
  final double size;
  final Widget? overlay;
  const FileTypeBadge({super.key, required this.media, this.size = 44, this.overlay});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _fileStyle(media.extension);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: overlay ?? Icon(icon, color: Colors.white, size: size * 0.5),
    );
  }
}

/// Where a bubble's attachment is right now.
enum _Phase { checking, local, remote, downloading, uploading, expired }

/// Shared state for video and file bubbles: finds the phone's copy, auto-downloads small files,
/// downloads on tap, and follows upload progress for the sender's pending message.
mixin _MediaBubbleState<T extends StatefulWidget> on State<T> {
  ChatMedia get media;
  String? get localPath; // sender's pending file
  String? get uploadKey;

  _Phase phase = _Phase.checking;
  File? file;
  ValueNotifier<double?>? _progress;

  void initMedia() {
    final key = uploadKey;
    if (key != null && localPath != null) {
      file = File(localPath!);
      phase = _Phase.uploading;
      _listen(MediaCache.instance.progress(key));
      return;
    }
    final known = MediaCache.instance.knownPath(media);
    if (known != null) {
      file = File(known);
      phase = _Phase.local;
      return;
    }
    _resolve();
  }

  void _listen(ValueNotifier<double?> p) {
    _progress?.removeListener(_onProgress);
    _progress = p..addListener(_onProgress);
  }

  void _onProgress() {
    if (mounted) setState(() {});
  }

  double? get progressValue => _progress?.value;

  Future<void> _resolve() async {
    final f = await MediaCache.instance.localFile(media);
    if (!mounted) return;
    if (f != null) {
      setState(() {
        file = f;
        phase = _Phase.local;
      });
      return;
    }
    if (MediaCache.instance.isDownloading(media)) {
      setState(() => phase = _Phase.downloading);
      _listen(MediaCache.instance.progress('down:${media.id}'));
      _await(MediaCache.instance.download(media));
      return;
    }
    setState(() => phase = media.available ? _Phase.remote : _Phase.expired);
    if (media.available && media.size > 0 && media.size <= MediaCache.autoDownloadBytes) {
      startDownload(silent: true);
    }
  }

  void startDownload({bool silent = false, VoidCallback? then}) {
    if (!media.available) {
      if (!silent) showTgSnack(context, 'This file has expired. Ask the sender to send it again.');
      return;
    }
    setState(() => phase = _Phase.downloading);
    _listen(MediaCache.instance.progress('down:${media.id}'));
    _await(MediaCache.instance.download(media), silent: silent, then: then);
  }

  Future<void> _await(Future<File?> f, {bool silent = false, VoidCallback? then}) async {
    try {
      final got = await f;
      if (!mounted) return;
      setState(() {
        file = got;
        phase = got != null ? _Phase.local : (media.available ? _Phase.remote : _Phase.expired);
      });
      if (got != null) then?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => phase = media.available ? _Phase.remote : _Phase.expired);
      if (!silent) showTgSnack(context, e is StateError ? e.message : 'Download failed.');
    }
  }

  void cancelTransfer() {
    final key = uploadKey;
    if (phase == _Phase.uploading && key != null) {
      MediaCache.instance.cancelUpload(key);
    } else if (phase == _Phase.downloading) {
      MediaCache.instance.cancelDownload(media);
    }
  }

  void disposeMedia() {
    _progress?.removeListener(_onProgress);
  }
}

/// Round progress button: shows %, tap cancels.
class _TransferRing extends StatelessWidget {
  final double? value;
  final double size;
  final VoidCallback onCancel;
  static const color = Colors.white;
  static const track = Colors.white24;
  const _TransferRing({
    required this.value,
    required this.onCancel,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Cancel',
      child: GestureDetector(
        onTap: onCancel,
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: size - 6,
                height: size - 6,
                child: CircularProgressIndicator(
                  value: (value ?? 0) > 0.01 ? value : null,
                  strokeWidth: 2.6,
                  color: color,
                  backgroundColor: track,
                ),
              ),
              Icon(Icons.close_rounded, color: color, size: size * 0.42),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------

/// Video inside a chat bubble: preview, duration and size; tap to download (once) and play.
class ChatVideoBubble extends StatefulWidget {
  final ChatMedia media;
  final String? localPath;
  final String? uploadKey;
  final String caption;
  const ChatVideoBubble({super.key, required this.media, this.localPath, this.uploadKey, this.caption = ''});

  @override
  State<ChatVideoBubble> createState() => _ChatVideoBubbleState();
}

class _ChatVideoBubbleState extends State<ChatVideoBubble> with _MediaBubbleState {
  @override
  ChatMedia get media => widget.media;
  @override
  String? get localPath => widget.localPath;
  @override
  String? get uploadKey => widget.uploadKey;

  @override
  void initState() {
    super.initState();
    initMedia();
  }

  @override
  void dispose() {
    disposeMedia();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ChatVideoBubble old) {
    super.didUpdateWidget(old);
    // A pending bubble becomes the sent message (real id) in place: start over for the new one.
    if (old.media.id != widget.media.id || old.uploadKey != widget.uploadKey) {
      disposeMedia();
      file = null;
      phase = _Phase.checking;
      initMedia();
    }
  }

  void _open() {
    final f = file;
    if (phase == _Phase.local && f != null) {
      openChatVideo(context, f, media: media, caption: widget.caption);
    } else if (phase == _Phase.remote) {
      startDownload(then: () {
        final got = file;
        if (got != null && mounted) openChatVideo(context, got, media: media, caption: widget.caption);
      });
    } else if (phase == _Phase.expired) {
      showTgSnack(context, 'This video has expired. Ask the sender to send it again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final w = screenW * 0.62;
    final ratio = (media.aspectRatio ?? 16 / 9).clamp(0.56, 1.9);
    final h = (w / ratio).clamp(130.0, 300.0);
    final thumb = media.thumbBytes;
    final d = media.durationMs != null ? formatMediaDuration(Duration(milliseconds: media.durationMs!)) : '';

    Widget center;
    switch (phase) {
      case _Phase.uploading:
      case _Phase.downloading:
        center = _TransferRing(value: progressValue, onCancel: cancelTransfer);
      case _Phase.remote:
        center = Container(
          padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.download_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 4),
            Text(formatBytes(media.size), style: tgStyle(13, w: FontWeight.w600, color: Colors.white)),
          ]),
        );
      case _Phase.expired:
        center = Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
          child: Text('Expired', style: tgStyle(13, w: FontWeight.w600, color: Colors.white)),
        );
      case _Phase.local:
      case _Phase.checking:
        center = Container(
          width: 50,
          height: 50,
          decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
          child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34),
        );
    }

    return Semantics(
      button: true,
      label: 'Video ${d.isEmpty ? '' : d}',
      child: GestureDetector(
        onTap: _open,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: w,
            height: h,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (thumb != null)
                  Image.memory(thumb, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium)
                else
                  Container(
                    color: const Color(0xFF1F2937),
                    child: const Icon(Icons.movie_rounded, color: Colors.white24, size: 48),
                  ),
                Center(child: center),
                Positioned(
                  left: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.videocam_rounded, color: Colors.white, size: 13),
                      if (d.isNotEmpty) ...[
                        const SizedBox(width: 3),
                        Text(d, style: tgStyle(11.5, w: FontWeight.w600, color: Colors.white)),
                      ],
                      if (phase == _Phase.uploading || phase == _Phase.downloading) ...[
                        const SizedBox(width: 5),
                        Text(
                          '${formatBytes(((progressValue ?? 0) * media.size).round())} / ${formatBytes(media.size)}',
                          style: tgStyle(11, color: Colors.white70),
                        ),
                      ],
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------

/// Document inside a chat bubble: type icon, name and size; tap to download (once) and open.
class ChatFileBubble extends StatefulWidget {
  final ChatMedia media;
  final bool isMe;
  final String? localPath;
  final String? uploadKey;
  const ChatFileBubble({super.key, required this.media, required this.isMe, this.localPath, this.uploadKey});

  @override
  State<ChatFileBubble> createState() => _ChatFileBubbleState();
}

class _ChatFileBubbleState extends State<ChatFileBubble> with _MediaBubbleState {
  @override
  ChatMedia get media => widget.media;
  @override
  String? get localPath => widget.localPath;
  @override
  String? get uploadKey => widget.uploadKey;

  @override
  void initState() {
    super.initState();
    initMedia();
  }

  @override
  void dispose() {
    disposeMedia();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ChatFileBubble old) {
    super.didUpdateWidget(old);
    // A pending bubble becomes the sent message (real id) in place: start over for the new one.
    if (old.media.id != widget.media.id || old.uploadKey != widget.uploadKey) {
      disposeMedia();
      file = null;
      phase = _Phase.checking;
      initMedia();
    }
  }

  Future<void> _openFile(File f) async {
    final err = await MediaCache.instance.open(f);
    if (err != null && mounted) {
      showTgSnack(context, err);
    }
  }

  void _tap() {
    final f = file;
    switch (phase) {
      case _Phase.local:
        if (f != null) _openFile(f);
      case _Phase.remote:
        startDownload(then: () {
          final got = file;
          if (got != null) _openFile(got);
        });
      case _Phase.expired:
        showTgSnack(context, 'This file has expired. Ask the sender to send it again.');
      case _Phase.uploading:
      case _Phase.downloading:
      case _Phase.checking:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final (_, color) = _fileStyle(media.extension);
    final busy = phase == _Phase.uploading || phase == _Phase.downloading;
    final Widget? overlay = switch (phase) {
      _Phase.uploading || _Phase.downloading => _TransferRing(value: progressValue, size: 44, onCancel: cancelTransfer),
      _Phase.remote => const Icon(Icons.download_rounded, color: Colors.white, size: 22),
      _ => null,
    };
    final sub = busy
        ? '${formatBytes(((progressValue ?? 0) * media.size).round())} of ${formatBytes(media.size)}'
        : fileSubtitle(media, expired: phase == _Phase.expired);
    return Semantics(
      button: true,
      label: 'File ${media.name}',
      child: InkWell(
        onTap: _tap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.62, minWidth: 180),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FileTypeBadge(media: media, size: 44, overlay: overlay),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(media.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tgStyle(14.5, w: FontWeight.w500, color: c.text)),
                      const SizedBox(height: 2),
                      Text(sub,
                          style: tgStyle(12.5,
                              color: phase == _Phase.expired ? c.hint : (widget.isMe ? c.bubbleOutMeta : color))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------

/// Full-screen player for a saved chat video.
Future<void> openChatVideo(BuildContext context, File file, {required ChatMedia media, String caption = ''}) {
  return Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
    builder: (_) => ChatVideoPlayerScreen(file: file, media: media, caption: caption),
  ));
}

class ChatVideoPlayerScreen extends StatefulWidget {
  final File file;
  final ChatMedia media;
  final String caption;
  const ChatVideoPlayerScreen({super.key, required this.file, required this.media, this.caption = ''});

  @override
  State<ChatVideoPlayerScreen> createState() => _ChatVideoPlayerScreenState();
}

class _ChatVideoPlayerScreenState extends State<ChatVideoPlayerScreen> {
  late final VideoPlayerController _c;
  bool _ready = false;
  bool _failed = false;
  bool _chrome = true;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _c = VideoPlayerController.file(widget.file);
    _c.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _c.play();
      _scheduleHide();
    }).catchError((Object _) {
      if (mounted) setState(() => _failed = true);
    });
    _c.addListener(_tick);
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _hide?.cancel();
    _c.removeListener(_tick);
    _c.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && _c.value.isPlaying) setState(() => _chrome = false);
    });
  }

  void _toggleChrome() {
    setState(() => _chrome = !_chrome);
    if (_chrome) _scheduleHide();
  }

  void _playPause() {
    if (_c.value.isPlaying) {
      _c.pause();
      setState(() => _chrome = true);
    } else {
      if (_c.value.position >= _c.value.duration) _c.seekTo(Duration.zero);
      _c.play();
      _scheduleHide();
    }
  }

  Future<void> _save() async {
    final err = await MediaCache.instance.saveVideoToGallery(widget.file);
    if (mounted) showTgSnack(context, err ?? 'Saved to your gallery');
  }

  @override
  Widget build(BuildContext context) {
    final v = _c.value;
    final pos = v.position > v.duration ? v.duration : v.position;
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleChrome,
        onDoubleTapDown: (d) {
          final forward = d.localPosition.dx > MediaQuery.sizeOf(context).width / 2;
          final target = pos + Duration(seconds: forward ? 10 : -10);
          _c.seekTo(target < Duration.zero ? Duration.zero : (target > v.duration ? v.duration : target));
        },
        onDoubleTap: () {},
        child: Stack(
          children: [
            Center(
              child: _failed
                  ? Text('This video can\'t be played.', style: tgStyle(14, color: Colors.white70))
                  : !_ready
                      ? const CircularProgressIndicator(color: Colors.white)
                      : AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_c)),
            ),
            if (_ready && _chrome)
              Center(
                child: IconButton(
                  iconSize: 64,
                  onPressed: _playPause,
                  tooltip: v.isPlaying ? 'Pause' : 'Play',
                  icon: Icon(v.isPlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                      color: Colors.white.withValues(alpha: 0.9)),
                ),
              ),
            AnimatedOpacity(
              opacity: _chrome ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: !_chrome,
                child: Column(
                  children: [
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black54, Colors.transparent],
                        ),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: Row(
                          children: [
                            const BackButton(color: Colors.white),
                            Expanded(
                              child: Text(
                                widget.caption.isNotEmpty ? widget.caption : 'Video',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tgStyle(15, w: FontWeight.w500, color: Colors.white),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Save to gallery',
                              onPressed: _save,
                              icon: const Icon(Icons.download_rounded, color: Colors.white),
                            ),
                            IconButton(
                              tooltip: 'Share',
                              onPressed: () => MediaCache.instance.share(widget.file),
                              icon: const Icon(Icons.share_rounded, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (_ready)
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Colors.black54, Colors.transparent],
                          ),
                        ),
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                            child: Row(
                              children: [
                                Text(formatMediaDuration(pos), style: tgStyle(12.5, color: Colors.white)),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: VideoProgressIndicator(
                                    _c,
                                    allowScrubbing: true,
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    colors: const VideoProgressColors(
                                      playedColor: kPrimary,
                                      bufferedColor: Colors.white38,
                                      backgroundColor: Colors.white24,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(formatMediaDuration(v.duration), style: tgStyle(12.5, color: Colors.white)),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------

/// Attachment menu for 1-on-1 chats (groups use GroupShareSheet, which adds polls and quizzes).
class ChatAttachSheet extends StatelessWidget {
  final VoidCallback onGallery;
  final VoidCallback onCamera;
  final VoidCallback onVideo;
  final VoidCallback onFile;
  const ChatAttachSheet({
    super.key,
    required this.onGallery,
    required this.onCamera,
    required this.onVideo,
    required this.onFile,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    Widget item(IconData icon, String label, List<Color> colors, VoidCallback onTap) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Navigator.pop(context);
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
                  ),
                  child: Icon(icon, color: Colors.white, size: 25),
                ),
                const SizedBox(height: 7),
                Text(label, style: tgStyle(13, color: c.sub)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TgSheetHandle(),
              Row(
                children: [
                  item(Icons.photo_library_rounded, 'Photo', const [Color(0xFF6AD074), Color(0xFF42A84C)], onGallery),
                  item(Icons.photo_camera_rounded, 'Camera', const [Color(0xFF4DDAC8), Color(0xFF20B2A1)], onCamera),
                  item(Icons.videocam_rounded, 'Video', const [Color(0xFFFF8A65), Color(0xFFF4511E)], onVideo),
                  item(Icons.insert_drive_file_rounded, 'File', const [Color(0xFF4CA5FF), Color(0xFF2B7CE9)], onFile),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The attachment shown inside a message bubble: video, file or photo (null for plain text).
Widget? chatMessageMedia(GroupMessage m, {required bool isMe}) {
  final media = m.media;
  if (media != null) {
    final key = m.pending ? 'up:${m.id}' : null;
    final local = m.pending ? m.localImagePath : null;
    return media.isVideo
        ? ChatVideoBubble(media: media, localPath: local, uploadKey: key, caption: m.message)
        : ChatFileBubble(media: media, isMe: isMe, localPath: local, uploadKey: key);
  }
  if (m.imageUrl != null || m.localImagePath != null) {
    return ChatBubbleImage(imageUrl: m.imageUrl, localPath: m.localImagePath, message: m);
  }
  return null;
}
