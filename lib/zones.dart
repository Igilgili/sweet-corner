import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart';

// أحياء التوصيل في جيجل وموقع المحل

const int kJijel = 18;

Future<void> openShopLocation(BuildContext context) async {
  try {
    final r = await db.from('settings').select('value').eq('key', 'shop_map_url').maybeSingle();
    final url = '${r?['value'] ?? ''}'.replaceAll('"', '').trim();
    final target = url.isNotEmpty
        ? url
        : 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('$kStoreName جيجل')}';
    await launchUrl(Uri.parse(target), mode: LaunchMode.externalApplication);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر فتح الموقع')));
    }
  }
}

class AdminZonesScreen extends StatefulWidget {
  const AdminZonesScreen({super.key});

  @override
  State<AdminZonesScreen> createState() => _ZonesState();
}

class _ZonesState extends State<AdminZonesScreen> {
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    _run(() async {});
  }

  Future<void> _run(Future<dynamic> Function() action) async {
    try {
      await action();
      final r = await db.from('delivery_communes').select().eq('wilaya_code', kJijel).order('id');
      if (mounted) setState(() => _rows = List<Map<String, dynamic>>.from(r));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّرت العملية')));
      }
    }
  }

  Future<String?> _ask(String title, String initial) {
    var value = initial;
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextFormField(initialValue: initial, onChanged: (v) => value = v),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(value.trim()), child: const Text('حفظ')),
        ],
      ),
    );
  }

  Future<void> _edit(Map<String, dynamic>? row) async {
    final name = await _ask('اسم الحي', '${row?['name'] ?? ''}');
    if (name == null || name.isEmpty || !mounted) return;
    final fee = await _ask('سعر التوصيل (فارغ = السعر العام)', '${row?['fee'] ?? ''}');
    if (fee == null) return;
    final data = {'wilaya_code': kJijel, 'name': name, 'fee': int.tryParse(fee)};
    await _run(() => row == null
        ? db.from('delivery_communes').insert(data)
        : db.from('delivery_communes').update(data).eq('id', row['id']));
  }

  Future<void> _location() async {
    final url = await _ask('رابط موقع المحل (خرائط Google)', '');
    if (url == null || !url.startsWith('http')) return;
    await _run(() => db.from('settings').upsert({'key': 'shop_map_url', 'value': url}));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('أحياء التوصيل'),
        actions: [
          IconButton(
              tooltip: 'موقع المحل', icon: const Icon(Icons.add_location_alt), onPressed: _location),
        ],
      ),
      floatingActionButton: FloatingActionButton(
          onPressed: () => _edit(null), child: const Icon(Icons.add)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 90),
        children: [
          for (final r in _rows)
            ListTile(
              title: Text('${r['name']}'),
              subtitle: Text(r['fee'] == null ? 'السعر العام' : '${r['fee']} دج'),
              onTap: () => _edit(r),
              trailing: Switch(
                value: r['is_active'] == true,
                onChanged: (v) => _run(
                    () => db.from('delivery_communes').update({'is_active': v}).eq('id', r['id'])),
              ),
            ),
        ],
      ),
    );
  }
}
