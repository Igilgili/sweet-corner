import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';

// المتصلون الآن وحظر تأكيد الطلب

Future<String> _device() async {
  final p = await SharedPreferences.getInstance();
  var id = p.getString('device_id');
  if (id == null) {
    final r = Random.secure();
    final h = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
    id = '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
    await p.setString('device_id', id);
  }
  return id;
}

/// يسجل الحضور ويعيد true إذا كان الجهاز أو الرقم محظورًا
Future<bool> heartbeat([String? phone]) async {
  try {
    final p = await SharedPreferences.getInstance();
    final r = await db.rpc('heartbeat', params: {
      'p_device': await _device(),
      'p_name': p.getString('customer_name') ?? '',
      'p_phone': phone ?? p.getString('customer_phone') ?? '',
    });
    return r == true;
  } catch (_) {
    return false; // الخادم يرفض المحظور أيضًا عند إنشاء الطلب
  }
}

void startPresence() {
  heartbeat();
  Timer.periodic(const Duration(seconds: 60), (_) {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) heartbeat();
  });
}

bool _online(Map<String, dynamic> r) {
  final seen = DateTime.tryParse('${r['last_seen']}');
  return seen != null && DateTime.now().toUtc().difference(seen.toUtc()).inSeconds < 150;
}

Future<int> onlineCount() async {
  final since = DateTime.now().toUtc().subtract(const Duration(seconds: 150));
  final r = await db.from('presence').select('device').gte('last_seen', since.toIso8601String());
  return r.length;
}

class AdminPresenceScreen extends StatefulWidget {
  const AdminPresenceScreen({super.key});

  @override
  State<AdminPresenceScreen> createState() => _PresenceState();
}

class _PresenceState extends State<AdminPresenceScreen> {
  List<Map<String, dynamic>> _rows = [];
  Set<String> _blocked = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _run();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _run());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _run([Future<dynamic> Function()? action]) async {
    try {
      if (action != null) await action();
      final r = await db.from('presence').select().order('last_seen', ascending: false).limit(200);
      final b = await db.from('blocked').select('value');
      if (!mounted) return;
      setState(() {
        _rows = List<Map<String, dynamic>>.from(r);
        _blocked = {for (final x in b) '${x['value']}'};
      });
    } catch (_) {
      if (mounted && action != null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّرت العملية')));
      }
    }
  }

  /// آخر 9 أرقام من الهاتف
  String _key(Object? phone) {
    final d = '${phone ?? ''}'.replaceAll(RegExp(r'\D'), '');
    return d.length > 9 ? d.substring(d.length - 9) : d;
  }

  Future<void> _addPhone() async {
    var value = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حظر رقم هاتف'),
        content: TextField(keyboardType: TextInputType.phone, onChanged: (v) => value = v),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('حظر')),
        ],
      ),
    );
    if (ok != true || _key(value).length < 9) return;
    await _run(() => db.from('blocked').upsert({'value': _key(value)}));
  }

  @override
  Widget build(BuildContext context) {
    final online = _rows.where(_online).length;
    final listed = {for (final r in _rows) ...['${r['device']}', _key(r['phone'])]};
    return Scaffold(
      appBar: AppBar(title: Text('المتصلون الآن: $online')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _addPhone, icon: const Icon(Icons.block), label: const Text('حظر رقم')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 90),
        children: [
          for (final r in _rows)
            Builder(builder: (context) {
              final keys = ['${r['device']}', if (_key(r['phone']).length == 9) _key(r['phone'])];
              final blocked = keys.any(_blocked.contains);
              final name = '${r['name'] ?? ''}';
              return ListTile(
                leading: Icon(Icons.circle, size: 14, color: _online(r) ? Colors.green : Colors.grey),
                title: Text(name.isEmpty ? 'زائر' : name),
                subtitle: Text('${r['phone'] ?? ''}'),
                trailing: TextButton(
                  onPressed: () => _run(() => blocked
                      ? db.from('blocked').delete().inFilter('value', keys)
                      : db.from('blocked').upsert([
                          for (final k in keys) {'value': k, 'note': name}
                        ])),
                  child: Text(blocked ? 'رفع الحظر' : 'حظر',
                      style: TextStyle(color: blocked ? Colors.green : Colors.red)),
                ),
              );
            }),
          // أرقام محظورة يدويًا
          for (final v in _blocked.where((v) => !listed.contains(v) && v.length == 9))
            ListTile(
              leading: const Icon(Icons.block, color: Colors.red),
              title: Text('0$v'),
              trailing: TextButton(
                onPressed: () => _run(() => db.from('blocked').delete().eq('value', v)),
                child: const Text('رفع الحظر'),
              ),
            ),
        ],
      ),
    );
  }
}
