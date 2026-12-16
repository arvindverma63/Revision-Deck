import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// One saved server answer.
class CachedBody {
  final Object? data;
  final DateTime savedAt;
  const CachedBody(this.data, this.savedAt);
}

/// Saves the app's server answers (GET requests) on the phone, per signed-in user, so screens can
/// show the last data instantly and keep working without internet.
///
/// Kept in memory (most recent [_memoryLimit] answers) and as small JSON files in the app's
/// private support folder. Files are written in the background and only when the answer changed.
class ApiCache {
  ApiCache._();

  static const _memoryLimit = 150;
  static const _maxBytes = 1500000; // skip unusually large answers
  static const _maxFiles = 600; // oldest files are trimmed past this

  /// Requests that only fetch "what's new since X" are not worth saving: the full answer is.
  static const _skipParams = {'after_id', 'since', 'after'};

  /// Answers that change every time or are not useful offline.
  static const _skipEndpoints = {'/ai/usage', '/groups/message-info'};

  static final Map<String, CachedBody> _memory = {}; // insertion order = recency
  static final Map<String, String> _lastJson = {};
  static Directory? _dir;
  static Future<Directory?>? _dirFuture;
  static int _writes = 0;

  /// Overrides the folder (tests).
  @visibleForTesting
  static void useDirectory(Directory? dir) {
    _dir = dir;
    _dirFuture = dir == null ? null : Future.value(dir);
    _memory.clear();
    _lastJson.clear();
  }

  static Future<Directory?> _folder() {
    if (_dir != null) return Future.value(_dir);
    return _dirFuture ??= () async {
      try {
        final base = await getApplicationSupportDirectory();
        final d = Directory('${base.path}${Platform.pathSeparator}api_cache');
        await d.create(recursive: true);
        _dir = d;
        return d;
      } catch (_) {
        return null; // no disk cache (e.g. tests without plugins); memory still works
      }
    }();
  }

  /// The cache key for a request, or null when it shouldn't be cached.
  static String? keyFor(String? uid, String endpoint, Map<String, dynamic>? params) {
    if (uid == null || uid.isEmpty) return null;
    if (_skipEndpoints.contains(endpoint)) return null;
    final p = params ?? const {};
    if (p.keys.any(_skipParams.contains)) return null;
    final sorted = p.keys.toList()..sort();
    final query = sorted.map((k) => '$k=${p[k]}').join('&');
    return '$uid|$endpoint?$query';
  }

  static String _fileName(String key) {
    // FNV-1a, 64-bit: short, stable file names without a crypto package.
    var h = 0xcbf29ce484222325;
    for (final c in utf8.encode(key)) {
      h ^= c;
      h *= 0x100000001b3; // wraps at 64 bits
    }
    return '${h.toUnsigned(64).toRadixString(16)}.json';
  }

  static void _remember(String key, CachedBody body) {
    _memory.remove(key);
    _memory[key] = body;
    while (_memory.length > _memoryLimit) {
      _memory.remove(_memory.keys.first);
    }
  }

  /// The saved answer for [key], from memory or disk.
  static Future<CachedBody?> read(String key) async {
    final hit = _memory[key];
    if (hit != null) {
      _remember(key, hit);
      return hit;
    }
    final dir = await _folder();
    if (dir == null) return null;
    try {
      final f = File('${dir.path}${Platform.pathSeparator}${_fileName(key)}');
      if (!await f.exists()) return null;
      final raw = jsonDecode(await f.readAsString());
      if (raw is! Map || raw['k'] != key) return null; // hash clash or old format
      final body = CachedBody(raw['d'], DateTime.fromMillisecondsSinceEpoch((raw['t'] as num).toInt()));
      _remember(key, body);
      return body;
    } catch (_) {
      return null;
    }
  }

  /// Saves a successful answer. Returns once it is in memory; the disk write happens after.
  static void write(String key, Object? data) {
    if (data is! Map || data['success'] == false) return;
    final String json;
    try {
      json = jsonEncode(data);
    } catch (_) {
      return;
    }
    if (json.length > _maxBytes) return;
    final now = DateTime.now();
    _remember(key, CachedBody(data, now));
    if (_lastJson[key] == json) return; // unchanged: nothing to write
    _lastJson[key] = json;
    if (_lastJson.length > _memoryLimit * 2) _lastJson.remove(_lastJson.keys.first);
    unawaited(_writeFile(key, json, now));
  }

  static Future<void> _writeFile(String key, String json, DateTime at) async {
    final dir = await _folder();
    if (dir == null) return;
    try {
      final name = _fileName(key);
      final tmp = File('${dir.path}${Platform.pathSeparator}$name.tmp');
      await tmp.writeAsString('{"k":${jsonEncode(key)},"t":${at.millisecondsSinceEpoch},"d":$json}', flush: true);
      await tmp.rename('${dir.path}${Platform.pathSeparator}$name');
      if (++_writes % 50 == 0) unawaited(_trim(dir));
    } catch (_) {}
  }

  static Future<void> _trim(Directory dir) async {
    try {
      final files = await dir.list().where((e) => e is File && e.path.endsWith('.json')).cast<File>().toList();
      if (files.length <= _maxFiles) return;
      final stamped = <(File, DateTime)>[];
      for (final f in files) {
        stamped.add((f, await f.lastModified()));
      }
      stamped.sort((a, b) => a.$2.compareTo(b.$2));
      for (final (f, _) in stamped.take(files.length - _maxFiles)) {
        await f.delete();
      }
    } catch (_) {}
  }

  /// Forgets everything (sign-out, account switch).
  static Future<void> clear() async {
    _memory.clear();
    _lastJson.clear();
    final dir = await _folder();
    if (dir == null) return;
    try {
      await for (final e in dir.list()) {
        if (e is File) await e.delete();
      }
    } catch (_) {}
  }
}
