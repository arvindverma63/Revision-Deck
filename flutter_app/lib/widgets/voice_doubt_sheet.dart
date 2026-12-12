import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import '../app_theme.dart';
import '../services/api_service.dart';
import 'pro_widgets.dart';
import 'tg_widgets.dart';

const _maxSeconds = 120;

/// Pro: record a doubt in Hindi or English and get it back as text (Groq Whisper on the server).
/// Returns the transcribed text, or null if cancelled.
Future<String?> showVoiceDoubtSheet(BuildContext context) async {
  if (!isProUser) {
    await showProSheet(context, reason: 'Voice doubts (Hindi or English) are part of RevisionDeck Pro.');
    return null;
  }
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => const _VoiceSheet(),
  );
}

class _VoiceSheet extends StatefulWidget {
  const _VoiceSheet();

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> with SingleTickerProviderStateMixin {
  final _rec = AudioRecorder();
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  String _lang = 'auto';
  bool _recording = false;
  bool _uploading = false;
  String? _error;
  int _secs = 0;
  Timer? _timer;
  String? _path;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      if (!await _rec.hasPermission()) {
        setState(() => _error = 'Microphone permission is needed to record your doubt.');
        return;
      }
      final dir = await getTemporaryDirectory();
      _path = '${dir.path}/doubt_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _rec.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, sampleRate: 16000, bitRate: 48000, numChannels: 1),
        path: _path!,
      );
      if (!mounted) return;
      setState(() {
        _recording = true;
        _error = null;
        _secs = 0;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _secs++);
        if (_secs >= _maxSeconds) _stopAndSend();
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start recording.');
    }
  }

  Future<void> _stopAndSend() async {
    _timer?.cancel();
    final path = await _rec.stop() ?? _path;
    if (!mounted) return;
    setState(() {
      _recording = false;
      _uploading = true;
    });
    if (path == null || _secs < 1) {
      setState(() {
        _uploading = false;
        _error = 'That was too short. Tap the mic and try again.';
      });
      return;
    }
    try {
      final res = await context.read<ApiService>().postMultipart(
            '/ai/transcribe',
            FormData.fromMap({
              'audio': await MultipartFile.fromFile(path, filename: 'voice.m4a'),
              'language': _lang,
            }),
          );
      final text = (res.data['data']['text'] ?? '').toString().trim();
      if (mounted) Navigator.pop(context, text.isEmpty ? null : text);
    } catch (e) {
      if (mounted) {
        setState(() {
        _uploading = false;
        _error = apiErrorMessage(e);
      });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    _rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const TgSheetHandle(),
          Text('Ask by voice', style: tgStyle(18, w: FontWeight.w700, color: c.text)),
          const SizedBox(height: 4),
          Text('Speak your doubt in Hindi or English', style: tgStyle(13, color: c.sub)),
          const SizedBox(height: 14),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'auto', label: Text('Auto')),
              ButtonSegment(value: 'hi', label: Text('हिंदी')),
              ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {_lang},
            onSelectionChanged: _uploading ? null : (s) => setState(() => _lang = s.first),
          ),
          const SizedBox(height: 22),
          AnimatedBuilder(
            animation: _pulse,
            builder: (_, child) => Container(
              width: 96 + (_recording ? _pulse.value * 18 : 0),
              height: 96 + (_recording ? _pulse.value * 18 : 0),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: (_recording ? kDanger : kPrimary).withValues(alpha: 0.12),
              ),
              alignment: Alignment.center,
              child: child,
            ),
            child: _uploading
                ? const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3))
                : Material(
                    color: _recording ? kDanger : kPrimary,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _recording ? _stopAndSend : _start,
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded, color: Colors.white, size: 36),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          Text(
            _uploading
                ? 'Understanding your question…'
                : _recording
                    ? 'Listening… ${_secs ~/ 60}:${(_secs % 60).toString().padLeft(2, '0')}  ·  tap to send'
                    : (_error ?? 'Tap the mic to record'),
            textAlign: TextAlign.center,
            style: tgStyle(14, color: _error != null && !_recording ? kDanger : c.sub),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _uploading
                ? null
                : () async {
                    _timer?.cancel();
                    if (_recording) await _rec.cancel();
                    if (context.mounted) Navigator.pop(context);
                  },
            child: const Text('Cancel'),
          ),
        ]),
      ),
    );
  }
}
