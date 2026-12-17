import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:gal/gal.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/group_message_model.dart';

/// WhatsApp-style local store for chat videos and files.
///
/// The server only relays an attachment for 2 days. Each phone saves its own copy here the first
/// time it is opened (or right away when small), and from then on plays/opens it from storage
/// without touching the network. The sender's copy is saved at upload time, so they never download.
class MediaCache {
  MediaCache._();
  static final MediaCache instance = MediaCache._();

  /// Attachments up to this size download on their own when they scroll into view.
  static const autoDownloadBytes = 3 * 1024 * 1024;

  /// Biggest attachment the server accepts (videos are compressed first).
  static const maxUploadBytes = 50 * 1024 * 1024;

  Directory? _dir;
  final Map<int, String> _known = {};
  final Map<int, Future<File?>> _downloads = {};
  final Map<int, CancelToken> _cancels = {};
  final Map<String, ValueNotifier<double?>> _progress = {};
  final Map<String, CancelToken> _uploads = {};
  final Dio _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 20)));

  /// Download (key 'down:<mediaId>') or upload (key 'up:<pendingMessageId>') progress, 0..1;
  /// null when nothing is running.
  ValueNotifier<double?> progress(String key) => _progress.putIfAbsent(key, () => ValueNotifier<double?>(null));

  Future<Directory> _root() async {
    final cached = _dir;
    if (cached != null) return cached;
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}chat_media');
    if (!await dir.exists()) await dir.create(recursive: true);
    return _dir = dir;
  }

  static String _safeName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
    if (cleaned.isEmpty) return 'file';
    return cleaned.length > 80 ? cleaned.substring(cleaned.length - 80) : cleaned;
  }

  Future<String> _pathFor(ChatMedia m) async {
    final dir = await _root();
    return '${dir.path}${Platform.pathSeparator}${m.id}_${_safeName(m.name)}';
  }

  /// Path already known synchronously (after [localFile] or [adopt] ran once), for instant rebuilds.
  String? knownPath(ChatMedia m) => _known[m.id];

  /// The saved copy on this phone, if any.
  Future<File?> localFile(ChatMedia m) async {
    if (kIsWeb) return null;
    final known = _known[m.id];
    if (known != null && await File(known).exists()) return File(known);
    final f = File(await _pathFor(m));
    if (await f.exists() && await f.length() > 0) {
      _known[m.id] = f.path;
      return f;
    }
    _known.remove(m.id);
    return null;
  }

  /// Keeps the sender's own file as the local copy, so it never needs downloading.
  Future<void> adopt(ChatMedia m, String sourcePath) async {
    if (kIsWeb) return;
    try {
      final dest = await _pathFor(m);
      final src = File(sourcePath);
      if (!await src.exists()) return;
      await src.copy(dest);
      _known[m.id] = dest;
    } catch (_) {
      // Not fatal: the file can still be downloaded from the server for 2 days.
    }
  }

  bool isDownloading(ChatMedia m) => _downloads.containsKey(m.id);

  /// Downloads the attachment once (concurrent calls share one download). Returns null if cancelled.
  Future<File?> download(ChatMedia m) {
    final running = _downloads[m.id];
    if (running != null) return running;
    final future = _download(m).whenComplete(() {
      _downloads.remove(m.id);
      _cancels.remove(m.id);
      progress('down:${m.id}').value = null;
    });
    _downloads[m.id] = future;
    return future;
  }

  Future<File?> _download(ChatMedia m) async {
    final existing = await localFile(m);
    if (existing != null) return existing;
    final url = m.url;
    if (url == null || !m.available) {
      throw StateError('This file has expired on the server. Ask the sender to send it again.');
    }
    final dest = await _pathFor(m);
    final part = '$dest.part';
    final cancel = CancelToken();
    _cancels[m.id] = cancel;
    final p = progress('down:${m.id}')..value = 0;
    try {
      await _dio.download(
        url,
        part,
        cancelToken: cancel,
        onReceiveProgress: (got, total) {
          final t = total > 0 ? total : m.size;
          if (t > 0) p.value = (got / t).clamp(0.0, 1.0);
        },
      );
      await File(part).rename(dest);
      _known[m.id] = dest;
      return File(dest);
    } on DioException catch (e) {
      try {
        await File(part).delete();
      } catch (_) {}
      if (CancelToken.isCancel(e)) return null;
      if (e.response?.statusCode == 404) {
        throw StateError('This file has expired on the server. Ask the sender to send it again.');
      }
      throw StateError('Download failed. Check your connection and try again.');
    }
  }

  void cancelDownload(ChatMedia m) => _cancels[m.id]?.cancel();

  /// Token for an upload shown under progress key [key] ('up:<pendingId>'); [cancelUpload] stops it.
  CancelToken uploadToken(String key) => _uploads[key] = CancelToken();

  void endUpload(String key) {
    _uploads.remove(key);
    progress(key).value = null;
  }

  void cancelUpload(String key) => _uploads[key]?.cancel();

  /// Opens a file in another app (PDF viewer, Docs, ...). Returns an error message or null.
  Future<String?> open(File file) async {
    final res = await OpenFilex.open(file.path);
    if (res.type == ResultType.done) return null;
    if (res.type == ResultType.noAppToOpen) return 'No app on this phone can open this file.';
    return 'Could not open the file.';
  }

  Future<void> share(File file, {String? text}) async {
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: text));
  }

  /// Saves a photo to the phone's gallery (album "RevisionDeck"). Returns an error message or null.
  Future<String?> saveImageToGallery(File file) async {
    try {
      if (!await Gal.hasPermission(toAlbum: true) && !await Gal.requestPermission(toAlbum: true)) {
        return 'Allow photo access to save photos.';
      }
      await Gal.putImage(file.path, album: 'RevisionDeck');
      return null;
    } on GalException catch (e) {
      return e.type == GalExceptionType.notEnoughSpace ? 'Not enough storage space.' : 'Could not save the photo.';
    } catch (_) {
      return 'Could not save the photo.';
    }
  }

  /// Saves a video to the phone's gallery (album "RevisionDeck"). Returns an error message or null.
  Future<String?> saveVideoToGallery(File file) async {
    try {
      if (!await Gal.hasPermission(toAlbum: true) && !await Gal.requestPermission(toAlbum: true)) {
        return 'Allow photo access to save videos.';
      }
      await Gal.putVideo(file.path, album: 'RevisionDeck');
      return null;
    } on GalException catch (e) {
      return e.type == GalExceptionType.notEnoughSpace ? 'Not enough storage space.' : 'Could not save the video.';
    } catch (_) {
      return 'Could not save the video.';
    }
  }

  /// Space used by saved chat attachments on this phone.
  Future<int> usedBytes() async {
    if (kIsWeb) return 0;
    var total = 0;
    try {
      await for (final e in (await _root()).list()) {
        if (e is File) total += await e.length();
      }
    } catch (_) {}
    return total;
  }

  /// Deletes every saved attachment (Settings → Storage). Files still on the server can be downloaded again.
  Future<void> clear() async {
    if (kIsWeb) return;
    try {
      final dir = await _root();
      await for (final e in dir.list()) {
        try {
          await e.delete(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
    _known.clear();
  }
}
