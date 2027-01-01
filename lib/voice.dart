import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';

// التسجيل الصوتي وتشغيله، ونقطة الاتصال

bool isAudioName(String? name) =>
    RegExp(r'\.(m4a|mp3|aac|wav|ogg|opus|amr)$', caseSensitive: false).hasMatch(name ?? '');

/// نقطة خضراء للمتصل وحمراء لغير المتصل
Widget onlineDot(bool online) =>
    Icon(Icons.circle, size: 11, color: online ? Colors.green : Colors.red);

Future<void> chatPresence({String? thread, String? name}) async {
  try {
    final p = await SharedPreferences.getInstance();
    final device = p.getString('device_id');
    if (device == null) return;
    await db.rpc('chat_presence',
        params: {'p_device': device, 'p_thread': thread, 'p_chat_name': name});
  } catch (_) {}
}

Future<List<String>> adminsOnline() async {
  try {
    final r = await db.rpc('admins_online');
    return [for (final x in r as List) '$x'];
  } catch (_) {
    return [];
  }
}

Future<bool> threadOnline(String thread) async {
  try {
    return await db.rpc('thread_online', params: {'p_thread': thread}) == true;
  } catch (_) {
    return false;
  }
}

/// ضغطة لبدء التسجيل، ثم إرسال أو إلغاء
class VoiceButton extends StatefulWidget {
  final Future<void> Function(Uint8List bytes, String name) onRecorded;
  const VoiceButton({super.key, required this.onRecorded});

  @override
  State<VoiceButton> createState() => _VoiceButtonState();
}

class _VoiceButtonState extends State<VoiceButton> {
  final _recorder = AudioRecorder();
  Timer? _timer;
  int _seconds = 0;
  bool _recording = false;

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      if (!await _recorder.hasPermission()) return;
      final path =
          '${Directory.systemTemp.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(), path: path);
      if (!mounted) return;
      setState(() {
        _recording = true;
        _seconds = 0;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => _seconds++);
        if (_seconds >= 180) _stop(true); // أقصى مدة ثلاث دقائق
      });
    } catch (e) {
      debugPrint('voice: $e');
    }
  }

  Future<void> _stop(bool send) async {
    _timer?.cancel();
    try {
      final path = await _recorder.stop();
      if (mounted) setState(() => _recording = false);
      if (path == null) return;
      final file = File(path);
      if (send) {
        await widget.onRecorded(await file.readAsBytes(), path.split('/').last);
      }
      await file.delete();
    } catch (e) {
      debugPrint('voice: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_recording) {
      return IconButton(
          tooltip: 'تسجيل صوتي', icon: const Icon(Icons.mic, color: kPrimary), onPressed: _start);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.red),
            onPressed: () => _stop(false)),
        Text('${_seconds ~/ 60}:${(_seconds % 60).toString().padLeft(2, '0')}',
            style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        IconButton(
            icon: const Icon(Icons.send, color: Colors.green), onPressed: () => _stop(true)),
      ],
    );
  }
}

/// مشغل الرسالة الصوتية
class AudioBubble extends StatefulWidget {
  final String url;
  const AudioBubble({super.key, required this.url});

  @override
  State<AudioBubble> createState() => _AudioBubbleState();
}

class _AudioBubbleState extends State<AudioBubble> {
  final _player = AudioPlayer();
  final _subs = <StreamSubscription<dynamic>>[];
  Duration _position = Duration.zero, _total = Duration.zero;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _subs.add(_player.onPositionChanged.listen((d) => setState(() => _position = d)));
    _subs.add(_player.onDurationChanged.listen((d) => setState(() => _total = d)));
    _subs.add(_player.onPlayerStateChanged
        .listen((s) => setState(() => _playing = s == PlayerState.playing)));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      _playing ? await _player.pause() : await _player.play(UrlSource(widget.url));
    } catch (e) {
      debugPrint('audio: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _total.inMilliseconds;
    final shown = _position == Duration.zero ? _total : _position;
    return SizedBox(
      width: 220,
      child: Row(
        children: [
          IconButton(
              icon: Icon(_playing ? Icons.pause_circle : Icons.play_circle,
                  size: 34, color: kPrimary),
              onPressed: _toggle),
          Expanded(
            child: LinearProgressIndicator(
                value: total == 0 ? 0 : (_position.inMilliseconds / total).clamp(0.0, 1.0),
                color: kPrimary),
          ),
          const SizedBox(width: 6),
          Text('${shown.inMinutes}:${(shown.inSeconds % 60).toString().padLeft(2, '0')}',
              style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
  }
}
