import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart' show DefaultCacheManager;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_theme.dart';
import '../models/group_message_model.dart';
import '../services/media_cache.dart';
import 'cached_image.dart';
import 'chat_widgets.dart' show formatDay, formatTime;
import 'tg_widgets.dart';

/// What a chat screen tells its photos: every photo in the chat (oldest first) and what the
/// viewer's buttons do. A photo bubble finds it with [ChatPhotoScope.maybeOf].
class ChatPhotoScope extends InheritedWidget {
  final List<GroupMessage> photos;
  final String myUid;
  final String Function(GroupMessage m) senderName;
  final void Function(GroupMessage m)? onReply;
  final void Function(GroupMessage m)? onDelete;
  final void Function(GroupMessage m)? onShowInChat;

  const ChatPhotoScope({
    super.key,
    required this.photos,
    required this.myUid,
    required this.senderName,
    this.onReply,
    this.onDelete,
    this.onShowInChat,
    required super.child,
  });

  /// The photos of [messages], oldest first (photo messages only; videos and files have their own player).
  static List<GroupMessage> photosOf(Iterable<GroupMessage> messages) => [
        for (final m in messages)
          if (m.media == null && (m.imageUrl != null || (m.localImagePath != null && !kIsWeb))) m,
      ];

  static ChatPhotoScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ChatPhotoScope>();

  @override
  bool updateShouldNotify(ChatPhotoScope old) => old.photos != photos || old.myUid != myUid;
}

/// Opens the full-screen viewer. With a [scope], the viewer swipes through all the chat's photos
/// and offers Reply / Show in chat / Delete; without one it shows just this photo.
Future<void> openChatPhoto(
  BuildContext context, {
  GroupMessage? message,
  String? imageUrl,
  String? localPath,
}) {
  final scope = ChatPhotoScope.maybeOf(context);
  var photos = <ChatPhoto>[];
  var index = 0;
  if (scope != null && message != null) {
    photos = [for (final m in scope.photos) ChatPhoto.fromMessage(m, scope)];
    index = scope.photos.indexWhere((m) => m.id == message.id);
  }
  if (index < 0 || photos.isEmpty) {
    photos = [
      message != null && scope != null
          ? ChatPhoto.fromMessage(message, scope)
          : ChatPhoto(imageUrl: imageUrl, localPath: localPath, title: 'Photo'),
    ];
    index = 0;
  }
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, __, ___) => ChatPhotoViewer(
      photos: photos,
      initialIndex: index,
      onReply: scope?.onReply,
      onDelete: scope?.onDelete,
      onShowInChat: scope?.onShowInChat,
    ),
    transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
  ));
}

class ChatPhoto {
  final GroupMessage? message;
  final String? imageUrl;
  final String? localPath;
  final String title;
  final String subtitle;
  final String caption;
  final bool mine;

  const ChatPhoto({
    this.message,
    this.imageUrl,
    this.localPath,
    required this.title,
    this.subtitle = '',
    this.caption = '',
    this.mine = false,
  });

  factory ChatPhoto.fromMessage(GroupMessage m, ChatPhotoScope scope) {
    final mine = m.userId == scope.myUid;
    final t = m.createdAt;
    return ChatPhoto(
      message: m,
      imageUrl: m.imageUrl,
      localPath: kIsWeb ? null : m.localImagePath,
      title: mine ? 'You' : scope.senderName(m),
      subtitle: '${formatDay(t)}, ${formatTime(t)}',
      caption: m.message.trim(),
      mine: mine,
    );
  }

  bool get canAct => message != null && !message!.pending && message!.id > 0;

  /// The photo as a file on this phone (downloaded once, then served from the image cache).
  Future<File> file() async {
    if (localPath != null) return File(localPath!);
    return DefaultCacheManager().getSingleFile(imageUrl!);
  }
}

/// WhatsApp-style photo viewer: sender and time on top, Reply / Share / Save / more, caption below,
/// pinch and double-tap zoom, swipe between the chat's photos, swipe down to close.
class ChatPhotoViewer extends StatefulWidget {
  final List<ChatPhoto> photos;
  final int initialIndex;
  final void Function(GroupMessage m)? onReply;
  final void Function(GroupMessage m)? onDelete;
  final void Function(GroupMessage m)? onShowInChat;

  const ChatPhotoViewer({
    super.key,
    required this.photos,
    this.initialIndex = 0,
    this.onReply,
    this.onDelete,
    this.onShowInChat,
  });

  @override
  State<ChatPhotoViewer> createState() => _ChatPhotoViewerState();
}

class _ChatPhotoViewerState extends State<ChatPhotoViewer> {
  late final PageController _pages = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;
  bool _chrome = true;
  bool _zoomed = false;
  int _pointers = 0;
  double _drag = 0; // swipe-down-to-close offset
  bool _busy = false;

  ChatPhoto get _photo => widget.photos[_index];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).maybePop();

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final f = await _photo.file();
      await MediaCache.instance.share(f, text: _photo.caption.isEmpty ? null : _photo.caption);
    } catch (_) {
      if (mounted) showTgSnack(context, 'Could not share this photo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    String? err;
    try {
      err = await MediaCache.instance.saveImageToGallery(await _photo.file());
    } catch (_) {
      err = 'Could not save the photo. Check your connection.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    showTgSnack(context, err ?? 'Saved to your gallery');
  }

  void _thenInChat(void Function(GroupMessage m)? action) {
    final m = _photo.message;
    if (action == null || m == null) return;
    Navigator.of(context).pop();
    action(m);
  }

  void _more() {
    final p = _photo;
    showTgActions(context, actions: [
      TgAction(Icons.download_rounded, 'Save to gallery', _save),
      TgAction(Icons.share_rounded, 'Share', _share),
      if (p.caption.isNotEmpty)
        TgAction(Icons.copy_outlined, 'Copy caption', () async {
          await Clipboard.setData(ClipboardData(text: p.caption));
          if (mounted) showTgSnack(context, 'Caption copied');
        }),
      if (p.canAct && widget.onShowInChat != null)
        TgAction(Icons.chat_bubble_outline_rounded, 'Show in chat', () => _thenInChat(widget.onShowInChat)),
      if (p.canAct && widget.onDelete != null)
        TgAction(Icons.delete_outline, 'Delete', () => _thenInChat(widget.onDelete), danger: true),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = _photo;
    final fade = (1 - (_drag.abs() / 400)).clamp(0.0, 1.0);
    final canSwipe = !_zoomed && _pointers < 2 && widget.photos.length > 1;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black.withValues(alpha: fade),
        body: Listener(
          // Two fingers on the screen = pinch, so stop the pages from sliding under it.
          onPointerDown: (_) => setState(() => _pointers++),
          onPointerUp: (_) => setState(() => _pointers = (_pointers - 1).clamp(0, 10)),
          onPointerCancel: (_) => setState(() => _pointers = (_pointers - 1).clamp(0, 10)),
          child: GestureDetector(
            onVerticalDragUpdate: _zoomed || _pointers > 1 ? null : (d) => setState(() => _drag += d.delta.dy),
            onVerticalDragEnd: _zoomed || _pointers > 1
                ? null
                : (d) {
                    if (_drag.abs() > 120 || d.velocity.pixelsPerSecond.dy.abs() > 900) {
                      _close();
                    } else {
                      setState(() => _drag = 0);
                    }
                  },
            child: Stack(
              children: [
                Transform.translate(
                  offset: Offset(0, _drag),
                  child: PageView.builder(
                    controller: _pages,
                    physics: canSwipe ? const PageScrollPhysics() : const NeverScrollableScrollPhysics(),
                    itemCount: widget.photos.length,
                    onPageChanged: (i) => setState(() {
                      _index = i;
                      _zoomed = false;
                    }),
                    itemBuilder: (_, i) => _ZoomablePhoto(
                      key: ValueKey('photo_$i'),
                      photo: widget.photos[i],
                      onTap: () => setState(() => _chrome = !_chrome),
                      onZoomChanged: (z) {
                        if (i == _index && z != _zoomed) setState(() => _zoomed = z);
                      },
                    ),
                  ),
                ),
                _chromeLayer(p, fade),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chromeLayer(ChatPhoto p, double fade) {
    final reply = p.canAct && widget.onReply != null;
    final count = widget.photos.length;
    return IgnorePointer(
      ignoring: !_chrome || _drag != 0,
      child: AnimatedOpacity(
        opacity: _chrome && _drag == 0 ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: Column(
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xCC000000), Color(0x00000000)],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 18),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: _close,
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(p.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tgStyle(16.5, w: FontWeight.w600, color: Colors.white)),
                            if (p.subtitle.isNotEmpty)
                              Text(
                                count > 1 ? '${p.subtitle}  ·  ${_index + 1} of $count' : p.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tgStyle(12.5, color: Colors.white70),
                              ),
                          ],
                        ),
                      ),
                      if (reply)
                        IconButton(
                          tooltip: 'Reply',
                          onPressed: () => _thenInChat(widget.onReply),
                          icon: const Icon(Icons.reply_rounded, color: Colors.white),
                        ),
                      IconButton(
                        tooltip: 'Share',
                        onPressed: _share,
                        icon: const Icon(Icons.share_outlined, color: Colors.white),
                      ),
                      IconButton(
                        tooltip: 'More options',
                        onPressed: _more,
                        icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_busy)
              const LinearProgressIndicator(minHeight: 2, color: kPrimary, backgroundColor: Colors.transparent),
            const Spacer(),
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0xCC000000), Color(0x00000000)],
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 28, 16, 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (p.caption.isNotEmpty)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 140),
                          child: SingleChildScrollView(
                            child: Text(p.caption,
                                textAlign: TextAlign.center, style: tgStyle(15, color: Colors.white, height: 1.35)),
                          ),
                        ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _BottomAction(icon: Icons.download_rounded, label: 'Save', onTap: _save),
                          _BottomAction(icon: Icons.share_rounded, label: 'Share', onTap: _share),
                          if (reply)
                            _BottomAction(
                                icon: Icons.reply_rounded, label: 'Reply', onTap: () => _thenInChat(widget.onReply)),
                          if (p.canAct && widget.onDelete != null)
                            _BottomAction(
                                icon: Icons.delete_outline_rounded,
                                label: 'Delete',
                                onTap: () => _thenInChat(widget.onDelete)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _BottomAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 24),
            const SizedBox(height: 3),
            Text(label, style: tgStyle(12, color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

/// One photo filling the screen. Pinch to zoom up to 5x, double-tap to zoom in at that spot (and
/// again to zoom out), drag to look around while zoomed.
class _ZoomablePhoto extends StatefulWidget {
  final ChatPhoto photo;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoomChanged;
  const _ZoomablePhoto({super.key, required this.photo, required this.onTap, required this.onZoomChanged});

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> with SingleTickerProviderStateMixin {
  final _t = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 230));
  Animation<Matrix4>? _tween;
  Offset _tapAt = Offset.zero;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      if (_tween != null) _t.value = _tween!.value;
    });
    _t.addListener(_onTransform);
  }

  @override
  void dispose() {
    _t.removeListener(_onTransform);
    _anim.dispose();
    _t.dispose();
    super.dispose();
  }

  void _onTransform() {
    final z = _t.value.getMaxScaleOnAxis() > 1.01;
    if (z != _zoomed) {
      setState(() => _zoomed = z);
      widget.onZoomChanged(z);
    }
  }

  void _animateTo(Matrix4 end) {
    _tween =
        Matrix4Tween(begin: _t.value, end: end).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0);
  }

  void _doubleTap() {
    if (_zoomed) {
      _animateTo(Matrix4.identity());
      return;
    }
    const scale = 2.6;
    // Keep the tapped point under the finger after zooming.
    final x = -_tapAt.dx * (scale - 1);
    final y = -_tapAt.dy * (scale - 1);
    _animateTo(Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photo;
    final Widget image = p.localPath != null
        ? Image.file(File(p.localPath!), fit: BoxFit.contain)
        : cachedImage(
            p.imageUrl!,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : const Center(child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.4)),
            errorBuilder: (_, __, ___) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 40),
                  const SizedBox(height: 8),
                  Text('Photo unavailable', style: tgStyle(14, color: Colors.white70)),
                ],
              ),
            ),
          );
    return GestureDetector(
      onTap: widget.onTap,
      onDoubleTapDown: (d) => _tapAt = d.localPosition,
      onDoubleTap: _doubleTap,
      child: InteractiveViewer(
        transformationController: _t,
        minScale: 1,
        maxScale: 5,
        // At normal size a one-finger drag belongs to the pages (sideways) or closes the viewer (down).
        panEnabled: _zoomed,
        clipBehavior: Clip.none,
        child: SizedBox.expand(child: image),
      ),
    );
  }
}
