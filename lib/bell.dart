import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';
import 'push.dart';
import 'tracking.dart';

const Map<String, String> _statusText = {
  'preparing': 'قيد التحضير',
  'ready': 'جاهزة',
  'delivered': 'تم تسليمها',
  'cancelled': 'ملغاة',
};

class _Note {
  final String key;
  final String title;
  final String body;
  const _Note(this.key, this.title, this.body);
}

Future<List<_Note>> _loadNotes() async {
  final notes = <_Note>[];
  if (!cloudReady) return notes;
  try {
    for (final o in (await MyOrders.load()).take(10)) {
      final r = await trackOrder(o.code, o.phone);
      final s = r?['status'];
      if (r?['ok'] == true && _statusText[s] != null) {
        notes.add(_Note('o:${o.code}:$s', 'طلبيتك \u200E${o.code}\u200E', _statusText[s]!));
      }
    }
    final rows = await db
        .from('announcements')
        .select()
        .order('created_at', ascending: false)
        .limit(20);
    for (final a in rows) {
      notes.add(_Note('a:${a['id']}', '${a['title']}', '${a['body']}'));
    }
  } catch (_) {}
  return notes;
}

Future<Set<String>> _seen() async {
  final p = await SharedPreferences.getInstance();
  return (jsonDecode(p.getString('seen_notes') ?? '[]') as List).cast<String>().toSet();
}

class BellButton extends StatefulWidget {
  const BellButton({super.key});
  @override
  State<BellButton> createState() => _BellButtonState();
}

class _BellButtonState extends State<BellButton> {
  List<_Note> _notes = [];
  int _unread = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    pushTick.addListener(_refresh);
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _refresh());
    Future<void>.delayed(const Duration(seconds: 3), () async {
      await initCustomerPush();
      await _refresh();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    pushTick.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    final notes = await _loadNotes();
    final seen = await _seen();
    if (!mounted) return;
    setState(() {
      _notes = notes;
      _unread = notes.where((n) => !seen.contains(n.key)).length;
    });
  }

  Future<void> _open() async {
    await _refresh();
    if (!mounted) return;
    final p = await SharedPreferences.getInstance();
    await p.setString('seen_notes', jsonEncode(_notes.map((n) => n.key).toList()));
    if (!mounted) return;
    setState(() => _unread = 0);
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('التنبيهات')),
        body: _notes.isEmpty
            ? const Center(child: Text('لا توجد تنبيهات'))
            : ListView(
                children: [
                  for (final n in _notes)
                    ListTile(
                      leading: Icon(n.key.startsWith('o:')
                          ? Icons.receipt_long_outlined
                          : Icons.campaign_outlined),
                      title: Text(n.title),
                      subtitle: Text(n.body),
                    ),
                ],
              ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'التنبيهات',
        onPressed: _open,
        icon: Badge(
          isLabelVisible: _unread > 0,
          label: Text('$_unread'),
          child: const Icon(Icons.notifications_outlined),
        ),
      );
}

// ---------- المدير: إرسال إعلان لكل الزبائن ----------
class AdminAnnounceScreen extends StatefulWidget {
  const AdminAnnounceScreen({super.key});
  @override
  State<AdminAnnounceScreen> createState() => _AdminAnnounceScreenState();
}

class _AdminAnnounceScreenState extends State<AdminAnnounceScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _title.text.trim();
    final b = _body.text.trim();
    if (t.isEmpty || b.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await db.from('announcements').insert({'title': t, 'body': b});
      _title.clear();
      _body.clear();
      messenger.showSnackBar(const SnackBar(content: Text('تم إرسال الإعلان')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر الإرسال')));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('إرسال إعلان')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(controller: _title, decoration: const InputDecoration(labelText: 'العنوان')),
            TextField(
                controller: _body,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'النص')),
            const SizedBox(height: 16),
            FilledButton(
                onPressed: _busy ? null : _send, child: const Text('إرسال للجميع')),
          ],
        ),
      );
}
