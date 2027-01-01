import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart';
import 'push.dart';
import 'voice.dart';

// دردشة الزبون مع الإدارة

String _uuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// معرّف سري خاص بهذا الهاتف، لا يقرأ المحادثة إلا صاحبه
Future<String> _myThread() async {
  final p = await SharedPreferences.getInstance();
  var id = p.getString('support_thread');
  if (id == null) {
    id = _uuid();
    await p.setString('support_thread', id);
  }
  return id;
}

/// عدد رسائل الزبائن غير المقروءة (للمدير)
Future<int> supportUnread() async {
  final r = await db.from('support_messages').select('id').eq('from_admin', false).eq('read', false);
  return r.length;
}

/// صندوق الوارد عند المدير
class SupportInboxScreen extends StatefulWidget {
  const SupportInboxScreen({super.key});

  @override
  State<SupportInboxScreen> createState() => _SupportInboxState();
}

class _SupportInboxState extends State<SupportInboxScreen> {
  List<Map<String, dynamic>>? _rows;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await db.from('support_messages').select().order('id', ascending: false).limit(500);
      if (mounted) setState(() => _rows = List<Map<String, dynamic>>.from(r));
    } catch (_) {
      if (mounted) setState(() => _rows ??= []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final threads = <String, List<Map<String, dynamic>>>{};
    for (final m in _rows ?? const <Map<String, dynamic>>[]) {
      threads.putIfAbsent('${m['thread']}', () => []).add(m);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('رسائل الزبائن')),
      body: _rows == null
          ? const Center(child: CircularProgressIndicator())
          : threads.isEmpty
              ? const Center(child: Text('لا توجد رسائل'))
              : ListView(
                  children: [
                    for (final e in threads.entries) _tile(e.key, e.value),
                  ],
                ),
    );
  }

  Widget _tile(String thread, List<Map<String, dynamic>> list) {
    final name = list.firstWhere((m) => m['from_admin'] != true, orElse: () => list.first)['name'];
    final unread = list.where((m) => m['from_admin'] != true && m['read'] != true).length;
    final last = list.first;
    return ListTile(
      leading: const CircleAvatar(child: Icon(Icons.person)),
      title: Text('$name', style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(last['media_url'] != null ? '📎 مرفق' : '${last['body']}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: unread > 0 ? Badge(label: Text('$unread')) : null,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => SupportChatScreen(adminThread: thread, title: '$name'))),
    );
  }
}

/// شاشة المحادثة. بدون adminThread تكون للزبون
class SupportChatScreen extends StatefulWidget {
  final String? adminThread;
  final String title;
  const SupportChatScreen({super.key, this.adminThread, this.title = 'الدردشة مع الإدارة'});

  @override
  State<SupportChatScreen> createState() => _SupportChatState();
}

class _SupportChatState extends State<SupportChatScreen> {
  final _text = TextEditingController();
  List<Map<String, dynamic>> _msgs = []; // الأحدث أولًا
  String? _thread;
  String _name = 'زبون';
  Timer? _timer;
  bool _busy = false;
  bool _first = true;
  bool _online = false;

  bool get _admin => widget.adminThread != null;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    _thread = widget.adminThread ?? await _myThread();
    final p = await SharedPreferences.getInstance();
    _name = p.getString('support_name') ?? 'زبون';
    if (!_admin) linkSupport(_thread!);
    await _load();
    if (!mounted) return;
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _load());
    if (!_admin && p.getString('support_name') == null) _askName();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _askName() async {
    var value = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ما اسمك؟'),
        content: TextField(maxLength: 40, onChanged: (v) => value = v.trim()),
        actions: [
          FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('حفظ')),
        ],
      ),
    );
    if (value.isEmpty) return;
    _name = value;
    final p = await SharedPreferences.getInstance();
    await p.setString('support_name', value);
  }

  Future<void> _status() async {
    await chatPresence(thread: _admin ? null : _thread, name: _admin ? null : _name);
    final on = _admin ? await threadOnline(_thread!) : (await adminsOnline()).isNotEmpty;
    if (mounted) setState(() => _online = on);
  }

  Future<void> _load() async {
    _status();
    try {
      final r = _admin
          ? await db.from('support_messages').select().eq('thread', _thread!).order('id', ascending: false).limit(200)
          : await db.rpc('support_fetch', params: {'p_thread': _thread});
      final list = List<Map<String, dynamic>>.from(r as List);
      final incoming = list.isNotEmpty &&
          (list.first['from_admin'] == true) != _admin &&
          (_msgs.isEmpty || list.first['id'] != _msgs.first['id']);
      if (incoming && !_first) {
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.heavyImpact();
      }
      _first = false;
      if (!_admin && list.any((m) => m['from_admin'] == true && m['read'] != true)) {
        await db.rpc('support_read', params: {'p_thread': _thread});
      }
      if (_admin && list.any((m) => m['from_admin'] != true && m['read'] != true)) {
        await db.from('support_messages').update({'read': true}).eq('thread', _thread!).eq('from_admin', false);
      }
      if (mounted) setState(() => _msgs = list);
    } catch (e) {
      debugPrint('support: $e');
    }
  }

  void _error(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _send({String body = '', String? url, String? file, bool image = false}) async {
    if (_admin) {
      await db.from('support_messages').insert({
        'thread': _thread,
        'from_admin': true,
        'name': 'الإدارة',
        'body': body,
        'media_url': url,
        'file_name': file,
        'is_image': image,
      });
    } else {
      await db.rpc('support_send', params: {
        'p_thread': _thread,
        'p_name': _name,
        'p_body': body,
        'p_media': url,
        'p_file': file,
        'p_image': image,
      });
    }
    await _load();
  }

  Future<void> _sendText() async {
    final t = _text.text.trim();
    if (t.isEmpty || _busy || _thread == null) return;
    setState(() => _busy = true);
    try {
      await _send(body: t);
      _text.clear();
    } catch (_) {
      _error('تعذّر الإرسال');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _attach(String kind) async {
    if (_busy || _thread == null) return;
    try {
      Uint8List? bytes;
      var name = '';
      if (kind == 'file') {
        final r = await FilePicker.platform.pickFiles(withData: true);
        bytes = r?.files.first.bytes;
        name = r?.files.first.name ?? '';
      } else {
        final x = await ImagePicker().pickImage(
          source: kind == 'camera' ? ImageSource.camera : ImageSource.gallery,
          imageQuality: 75,
          maxWidth: 1600,
        );
        bytes = await x?.readAsBytes();
        name = x?.name ?? '';
      }
      if (bytes == null) return;
      if (bytes.length > 10 * 1024 * 1024) return _error('الحد الأقصى 10 ميجابايت');
      setState(() => _busy = true);
      final ext = name.contains('.') ? name.split('.').last.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '') : 'bin';
      final path = '${_uuid()}.$ext';
      final bucket = db.storage.from('support_media');
      await bucket.uploadBinary(path, bytes);
      await _send(url: bucket.getPublicUrl(path), file: name, image: kind != 'file');
    } catch (_) {
      _error('تعذّر إرسال المرفق');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _sendVoice(Uint8List bytes, String name) async {
    try {
      final bucket = db.storage.from('support_media');
      final path = '${_uuid()}.m4a';
      await bucket.uploadBinary(path, bytes,
          fileOptions: const FileOptions(contentType: 'audio/mp4'));
      await _send(url: bucket.getPublicUrl(path), file: name);
    } catch (_) {
      _error('تعذّر إرسال المرفق');
    }
  }

  void _viewImage(String url) => showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.all(8),
          child: Stack(
            children: [
              InteractiveViewer(child: Image.network(url, fit: BoxFit.contain)),
              IconButton.filledTonal(
                  onPressed: () => Navigator.of(ctx).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
      );

  void _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  Widget _bubble(Map<String, dynamic> m) {
    final mine = (m['from_admin'] == true) == _admin;
    final url = m['media_url'] as String?;
    final d = DateTime.tryParse('${m['created_at']}')?.toLocal();
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        decoration: BoxDecoration(
          color: mine ? const Color(0xFFFCE4EC) : Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (url != null && m['is_image'] == true)
              GestureDetector(onTap: () => _viewImage(url), child: Image.network(url, width: 220)),
            if (url != null && isAudioName(m['file_name'] as String?))
              AudioBubble(url: url),
            if (url != null && m['is_image'] != true && !isAudioName(m['file_name'] as String?))
              TextButton.icon(
                onPressed: () => _open(url),
                icon: const Icon(Icons.insert_drive_file_outlined),
                label: Text('${m['file_name'] ?? 'ملف'}'),
              ),
            if ('${m['body']}'.isNotEmpty) Text('${m['body']}', style: const TextStyle(color: kBrown)),
            if (d != null)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${d.hour}:${d.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(fontSize: 10, color: Colors.grey)),
                  if (mine) ...[
                    const SizedBox(width: 4),
                    Icon(m['read'] == true ? Icons.done_all : Icons.done,
                        size: 14, color: m['read'] == true ? Colors.blue : Colors.grey),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            onlineDot(_online),
            const SizedBox(width: 6),
            Flexible(child: Text(widget.title, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(),
          Expanded(
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.all(12),
              itemCount: _msgs.length,
              itemBuilder: (_, i) => _bubble(_msgs[i]),
            ),
          ),
          if (_admin)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  for (final q in const [
                    'أهلًا بك، كيف نساعدك؟',
                    'طلبك قيد التحضير',
                    'طلبك جاهز',
                    'من فضلك أرسل رقم هاتفك',
                    'شكرًا لك',
                  ])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ActionChip(label: Text(q), onPressed: () => _text.text = q),
                    ),
                ],
              ),
            ),
          SafeArea(
            child: Row(
              children: [
                IconButton(icon: const Icon(Icons.photo_camera_outlined), onPressed: () => _attach('camera')),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.attach_file),
                  onSelected: _attach,
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'gallery', child: Text('صورة من المعرض')),
                    PopupMenuItem(value: 'file', child: Text('ملف')),
                  ],
                ),
                VoiceButton(onRecorded: _sendVoice),
                Expanded(
                  child: TextField(
                    controller: _text,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(hintText: 'اكتب رسالة...'),
                  ),
                ),
                IconButton(icon: const Icon(Icons.send, color: kPrimary), onPressed: _sendText),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
