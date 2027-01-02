import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart';
import 'voice.dart';

const String kAdminChatBucket = 'admin_chat_media';
const int _kMaxUploadBytes = 25 * 1024 * 1024;
const String _kSenderNameKey = 'admin_chat_sender_name';

class AdminChatNotifier {
  AdminChatNotifier._();

  static final ValueNotifier<int> unreadCount = ValueNotifier<int>(0);
  static bool _started = false;
  static bool isChatOpen = false;
  static RealtimeChannel? _channel;
  static int? _lastSeenId;
  static GlobalKey<ScaffoldMessengerState>? _messengerKey;

  static void startListening(GlobalKey<ScaffoldMessengerState>? messengerKey) {
    if (messengerKey != null) _messengerKey = messengerKey;
    if (_started) return;
    _started = true;

    _channel = db.channel('public:admin_chat_notify')
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'admin_chat',
        callback: (payload) {
          final row = payload.newRecord;
          final id = (row['id'] as num?)?.toInt();
          if (id != null && id == _lastSeenId) return;
          _lastSeenId = id;

          if (!isChatOpen) {
            unreadCount.value = unreadCount.value + 1;
            SystemSound.play(SystemSoundType.alert);
            HapticFeedback.mediumImpact();

            final sender = '${row['sender_name'] ?? 'مدير'}';
            final type = '${row['msg_type'] ?? 'text'}';
            final body = type == 'image'
                ? 'أرسل صورة'
                : type == 'file'
                    ? 'أرسل ملفاً: ${row['file_name'] ?? ''}'
                    : '${row['message'] ?? ''}'.startsWith('enc:')
                        ? 'رسالة جديدة'
                        : '${row['message'] ?? ''}';

            _messengerKey?.currentState?.showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                backgroundColor: kBrown,
                duration: const Duration(seconds: 4),
                content: Row(
                  children: [
                    const Icon(Icons.notifications_active,
                        color: Colors.amber, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'لديك رسالة من $sender: $body',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
        },
      )
      ..subscribe();
  }

  static void markAllRead() {
    unreadCount.value = 0;
  }

  static void dispose() {
    _channel?.unsubscribe();
    _channel = null;
    _started = false;
  }
}

class AdminChatBellButton extends StatelessWidget {
  final String adminName;
  const AdminChatBellButton({super.key, this.adminName = 'مدير'});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AdminChatNotifier.unreadCount,
      builder: (context, count, _) {
        return Stack(
          alignment: Alignment.center,
          children: [
            IconButton(
              tooltip: 'دردشة المدراء',
              icon: const Icon(Icons.notifications_outlined),
              onPressed: () {
                AdminChatNotifier.markAllRead();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AdminChatScreen(adminName: adminName),
                  ),
                );
              },
            ),
            if (count > 0)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.red,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    count > 9 ? '9+' : '$count',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class AdminChatScreen extends StatefulWidget {
  final String adminName;

  const AdminChatScreen({
    super.key,
    this.adminName = 'مدير',
  });

  @override
  State<AdminChatScreen> createState() => _AdminChatScreenState();
}

class _AdminChatScreenState extends State<AdminChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _imagePicker = ImagePicker();
  late final Stream<List<Map<String, dynamic>>> _stream;

  bool _sending = false;
  bool _uploading = false;
  late String _myName;
  int _lastCount = 0;

  @override
  void initState() {
    super.initState();
    AdminChatNotifier.isChatOpen = true;
    AdminChatNotifier.markAllRead();
    _myName = widget.adminName.trim().isEmpty ? 'مدير' : widget.adminName.trim();
    _loadSavedName();
    _stream = _poll();
  }

  /// قراءة الرسائل مفكوكة التشفير كل ثلاث ثوان
  Stream<List<Map<String, dynamic>>> _poll() async* {
    while (true) {
      try {
        final r = await db.rpc('admin_chat_list');
        yield List<Map<String, dynamic>>.from(r as List);
      } catch (e) {
        debugPrint('admin chat: $e');
      }
      await Future<void>.delayed(const Duration(seconds: 3));
    }
  }

  Future<void> _refreshOnline() async {
    await chatPresence(name: _myName);
    final names = await adminsOnline();
    if (mounted) setState(() => _onlineNames = names);
  }

  Future<void> _loadSavedName() async {
    Future<void>.delayed(const Duration(milliseconds: 500), _refreshOnline);
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_kSenderNameKey)?.trim();
      if (saved != null && saved.isNotEmpty && mounted) {
        setState(() => _myName = saved);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    AdminChatNotifier.isChatOpen = false;
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final pos = _scrollCtrl.position;
      if (!force && pos.pixels < pos.maxScrollExtent - 120) return;
      _scrollCtrl.animateTo(
        pos.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<String?> _myToken() async {
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  Future<void> _sendText() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      await db.from('admin_chat').insert({
        'sender_name': _myName,
        'sender_token': await _myToken(),
        'message': text,
        'msg_type': 'text',
      });
      _msgCtrl.clear();
      _scrollToBottom(force: true);
    } catch (_) {
      _showErr('تعذّر إرسال الرسالة. تحقق من اتصال الإنترنت أو جدول admin_chat.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 75,
        maxWidth: 1600,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.length > _kMaxUploadBytes) {
        _showErr('حجم الصورة كبير جداً (الحد الأقصى 25 ميجابايت).');
        return;
      }

      final rawExt = picked.name.contains('.')
          ? picked.name.split('.').last.toLowerCase()
          : 'jpg';
      final ext = rawExt == 'jpeg' ? 'jpg' : rawExt;
      final contentType = switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        'heic' => 'image/heic',
        _ => 'image/jpeg',
      };
      final path = 'images/${DateTime.now().millisecondsSinceEpoch}.$ext';

      await _uploadAndInsert(
        bytes: bytes,
        storagePath: path,
        fileName: picked.name,
        msgType: 'image',
        contentType: contentType,
      );
    } catch (_) {
      _showErr('تعذّر إرسال الصورة.');
    }
  }

  List<String> _onlineNames = [];

  Future<void> _sendVoice(Uint8List bytes, String name) => _uploadAndInsert(
        bytes: bytes,
        storagePath: 'files/$name',
        fileName: name,
        msgType: 'file',
        contentType: 'audio/mp4',
      );

  Future<void> _pickAndSendFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null) {
        _showErr('تعذّر قراءة الملف.');
        return;
      }
      if (bytes.length > _kMaxUploadBytes) {
        _showErr('حجم الملف كبير جداً (الحد الأقصى 25 ميجابايت).');
        return;
      }
      final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final path = 'files/${DateTime.now().millisecondsSinceEpoch}_$safeName';
      await _uploadAndInsert(
        bytes: bytes,
        storagePath: path,
        fileName: file.name,
        msgType: 'file',
      );
    } catch (_) {
      _showErr('تعذّر إرسال الملف.');
    }
  }

  Future<void> _uploadAndInsert({
    required Uint8List bytes,
    required String storagePath,
    required String fileName,
    required String msgType,
    String? contentType,
  }) async {
    setState(() => _uploading = true);
    try {
      await db.storage.from(kAdminChatBucket).uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(
              upsert: true,
              contentType: contentType,
            ),
          );
      final publicUrl =
          db.storage.from(kAdminChatBucket).getPublicUrl(storagePath);

      await db.from('admin_chat').insert({
        'sender_name': _myName,
        'sender_token': await _myToken(),
        'message': msgType == 'image' ? 'صورة' : fileName,
        'msg_type': msgType,
        'media_url': publicUrl,
        'file_name': fileName,
      });
      _scrollToBottom(force: true);
    } catch (_) {
      _showErr(
          'تعذّر رفع المرفق. تأكد من إنشاء bucket ($kAdminChatBucket) في Supabase Storage.');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _showErr(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _showAttachSheet() {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined, color: kPrimary),
              title: const Text('التقاط صورة بالكاميرا'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickAndSendImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.photo_library_outlined, color: kPrimary),
              title: const Text('اختيار صورة من المعرض'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickAndSendImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file, color: kPrimary),
              title: const Text('إرسال ملف (PDF / Excel / Word...)'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickAndSendFile();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteMessage(int id) async {
    try {
      await db.from('admin_chat').delete().eq('id', id);
    } catch (_) {
      _showErr('تعذّر حذف الرسالة');
    }
  }

  Future<void> _changeName() async {
    final ctrl = TextEditingController(text: _myName);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسمك في الدردشة'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: 'مثال: منير',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (res != null && res.isNotEmpty && mounted) {
      setState(() => _myName = res);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_kSenderNameKey, res);
      } catch (_) {}
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      _showErr('رابط غير صالح.');
      return;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _showErr('تعذّر فتح الرابط.');
    } catch (_) {
      _showErr('تعذّر فتح الرابط.');
    }
  }

  void _previewImage(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: MediaQuery.of(context).size.width,
          height: MediaQuery.of(context).size.height * 0.75,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: CachedNetworkImage(
                    imageUrl: url,
                    fit: BoxFit.contain,
                    placeholder: (_, __) =>
                        const Center(child: CircularProgressIndicator()),
                    errorWidget: (_, __, ___) => const Center(
                      child: Icon(Icons.broken_image,
                          color: Colors.white, size: 48),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: Material(
                  color: Colors.black54,
                  shape: const CircleBorder(),
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      if (dt.year == now.year &&
          dt.month == now.month &&
          dt.day == now.day) {
        return '$h:$m';
      }
      final d = dt.day.toString().padLeft(2, '0');
      final mo = dt.month.toString().padLeft(2, '0');
      return '$d/$mo $h:$m';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: StreamBuilder<List<String>>(
          stream: Stream.periodic(const Duration(seconds: 15)).asyncMap((_) async {
            await chatPresence(name: _myName);
            return _onlineNames = await adminsOnline();
          }),
          builder: (context, snap) => Text('دردشة المدراء (${_onlineNames.length} متصل)',
              style: const TextStyle(fontSize: 16)),
        ),
        actions: [
          TextButton.icon(
            onPressed: _changeName,
            icon: const Icon(Icons.person_outline, size: 18),
            label: Text(_myName, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_uploading) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _stream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'تعذّر تحميل الرسائل. تأكد من إنشاء جدول admin_chat وتفعيل Realtime في Supabase.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: kMuted),
                      ),
                    ),
                  );
                }

                final msgs = snapshot.data ?? [];
                if (msgs.isEmpty) {
                  return const Center(
                    child: Text(
                      'لا توجد رسائل بعد. ابدأ المحادثة أو أرسل صورة/ملفاً!',
                      style: TextStyle(color: kMuted),
                    ),
                  );
                }

                if (msgs.length != _lastCount) {
                  _lastCount = msgs.length;
                  _scrollToBottom();
                }

                return ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(12),
                  itemCount: msgs.length,
                  itemBuilder: (context, i) {
                    final m = msgs[i];
                    final id = (m['id'] as num?)?.toInt();
                    final sender = '${m['sender_name'] ?? 'مدير'}';
                    final text = '${m['message'] ?? ''}';
                    final msgType = '${m['msg_type'] ?? 'text'}';
                    final mediaUrl = '${m['media_url'] ?? ''}';
                    final fileName = '${m['file_name'] ?? 'ملف'}';
                    final time = _formatTime('${m['created_at'] ?? ''}');
                    final isMe = sender == _myName;

                    return Align(
                      alignment:
                          isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: id == null
                            ? null
                            : () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('حذف الرسالة؟'),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(false),
                                        child: const Text('إلغاء'),
                                      ),
                                      FilledButton(
                                        style: FilledButton.styleFrom(
                                            backgroundColor: Colors.red),
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(true),
                                        child: const Text('حذف'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) _deleteMessage(id);
                              },
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          constraints: BoxConstraints(
                            maxWidth:
                                MediaQuery.of(context).size.width * 0.78,
                          ),
                          decoration: BoxDecoration(
                            color: isMe ? kPrimarySoft : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isMe
                                  ? kPrimary.withAlpha(64)
                                  : Colors.black12,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  onlineDot(_onlineNames.contains(sender)),
                                  const SizedBox(width: 4),
                                  Text(
                                    sender,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isMe ? kPrimary : kBrown,
                                    ),
                                  ),
                                  if (time.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    Text(time,
                                        style: const TextStyle(
                                            fontSize: 10, color: kMuted)),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              if (msgType == 'image' && mediaUrl.isNotEmpty)
                                GestureDetector(
                                  onTap: () => _previewImage(mediaUrl),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: CachedNetworkImage(
                                      imageUrl: mediaUrl,
                                      width: 220,
                                      fit: BoxFit.cover,
                                      placeholder: (_, __) => const SizedBox(
                                        width: 220,
                                        height: 140,
                                        child: Center(
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2),
                                        ),
                                      ),
                                      errorWidget: (_, __, ___) =>
                                          const SizedBox(
                                        width: 220,
                                        height: 100,
                                        child: Center(
                                            child:
                                                Text('تعذّر تحميل الصورة')),
                                      ),
                                    ),
                                  ),
                                )
                              else if (isAudioName(fileName) && mediaUrl.isNotEmpty)
                                AudioBubble(url: mediaUrl)
                              else if (msgType == 'file' &&
                                  mediaUrl.isNotEmpty)
                                InkWell(
                                  onTap: () => _openUrl(mediaUrl),
                                  child: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: kCream,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                            Icons.insert_drive_file_outlined,
                                            color: kPrimary),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            fileName,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: kBrown,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              else
                                Text(text,
                                    style: const TextStyle(
                                        fontSize: 14, color: kBrown)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              color: Colors.white,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'إرفاق صورة أو ملف',
                    onPressed: _uploading ? null : _showAttachSheet,
                    icon: const Icon(Icons.attach_file, color: kBrown),
                  ),
                  VoiceButton(onRecorded: _sendVoice),
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendText(),
                      decoration: InputDecoration(
                        hintText: 'اكتب رسالة للمدراء...',
                        isDense: true,
                        filled: true,
                        fillColor: kCream,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  CircleAvatar(
                    backgroundColor: kPrimary,
                    child: IconButton(
                      onPressed: _sending ? null : _sendText,
                      icon: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.send,
                              color: Colors.white, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
