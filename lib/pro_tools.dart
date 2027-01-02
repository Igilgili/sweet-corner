import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart';

// أدوات الإدارة الاحترافية وبطاقة الولاء

const int kLoyaltyGoal = 10;

/// وسام الزبون حسب عدد طلباته المسلّمة
String customerBadge(int delivered) => delivered >= 20
    ? '💎 زبون ماسي'
    : delivered >= 10
        ? '🥇 زبون ذهبي'
        : delivered >= 5
            ? '🥈 زبون فضي'
            : delivered >= 1
                ? '🥉 زبون برونزي'
                : '🌱 زبون جديد';

int _num(Object? v) => num.tryParse('${v ?? 0}')?.toInt() ?? 0;

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}')?.toLocal();

void _msg(BuildContext c, String t) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

Future<List<Map<String, dynamic>>> _orders() async {
  final r = await db.from('orders').select().order('created_at', ascending: false).limit(1000);
  return List<Map<String, dynamic>>.from(r);
}

/// هيكل موحد: تحميل وخطأ وسحب للتحديث
class _Loader<T> extends StatefulWidget {
  final String title;
  final Future<T> Function() load;
  final List<Widget> Function(BuildContext, T, VoidCallback reload) build;
  const _Loader({required this.title, required this.load, required this.build});

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<T> _future = widget.load();

  Future<void> _reload() async {
    final next = widget.load();
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: FutureBuilder<T>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: FilledButton(onPressed: _reload, child: const Text('تعذّر التحميل، أعد المحاولة')),
            );
          }
          final data = snap.data;
          if (data == null) return const Center(child: CircularProgressIndicator());
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: widget.build(context, data, _reload),
            ),
          );
        },
      ),
    );
  }
}

Widget _section(String title, List<Widget> children) => Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );

Widget _bar(String label, int value, int max, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(width: 70, child: Text(label, style: const TextStyle(fontSize: 12))),
          Expanded(
            child: LinearProgressIndicator(
                value: max == 0 ? 0 : value / max, minHeight: 10, color: kPrimary),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 84, child: Text(text, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );

/// مركز التحليلات
class AdminAnalyticsScreen extends StatelessWidget {
  const AdminAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _Loader<List<Map<String, dynamic>>>(
      title: 'مركز التحليلات',
      load: _orders,
      build: (context, all, _) {
        final rows = all.where((r) => r['status'] != 'cancelled').toList();
        final now = DateTime.now();
        final days = <DateTime>[for (var i = 13; i >= 0; i--) DateTime(now.year, now.month, now.day - i)];
        final daily = <int>[
          for (final d in days)
            rows.where((r) {
              final c = _date(r['created_at']);
              return c != null && c.year == d.year && c.month == d.month && c.day == d.day;
            }).fold<int>(0, (a, r) => a + _num(r['total'])),
        ];
        final maxDay = daily.fold<int>(0, (a, b) => b > a ? b : a);

        int sumMonth(DateTime m) => rows.where((r) {
              final c = _date(r['created_at']);
              return c != null && c.year == m.year && c.month == m.month;
            }).fold<int>(0, (a, r) => a + _num(r['total']));
        final month = sumMonth(now);
        final previous = sumMonth(DateTime(now.year, now.month - 1));

        const slots = ['صباحًا', 'ظهرًا', 'مساءً', 'ليلًا'];
        final peak = List<int>.filled(4, 0);
        for (final r in rows) {
          final h = _date(r['created_at'])?.hour;
          if (h == null) continue;
          peak[h >= 6 && h < 12 ? 0 : h >= 12 && h < 17 ? 1 : h >= 17 && h < 22 ? 2 : 3]++;
        }
        final maxPeak = peak.fold<int>(0, (a, b) => b > a ? b : a);
        final cancelled = all.length - rows.length;

        return [
          _section('هذا الشهر', [
            Text(dzd(month),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: kPrimary)),
            Text('الشهر الماضي: ${dzd(previous)}'),
            if (previous > 0)
              Text('الفرق: ${((month - previous) * 100 / previous).round()}%'),
          ]),
          _section('المبيعات خلال 14 يومًا', [
            for (var i = 0; i < days.length; i++)
              _bar('${days[i].day}/${days[i].month}', daily[i], maxDay, dzd(daily[i])),
          ]),
          _section('أوقات الذروة', [
            for (var i = 0; i < 4; i++) _bar(slots[i], peak[i], maxPeak, '${peak[i]} طلب'),
          ]),
          _section('نسبة الإلغاء', [
            Text(all.isEmpty
                ? 'لا توجد طلبات'
                : '${(cancelled * 100 / all.length).round()}% ($cancelled من ${all.length})'),
          ]),
        ];
      },
    );
  }
}

/// سجل الزبائن
class AdminCustomersScreen extends StatefulWidget {
  const AdminCustomersScreen({super.key});

  @override
  State<AdminCustomersScreen> createState() => _CustomersState();
}

class _CustomersState extends State<AdminCustomersScreen> {
  String _query = '';

  Future<void> _open(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) _msg(context, 'تعذّر الفتح');
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Loader<List<Map<String, dynamic>>>(
      title: 'الزبائن',
      load: _orders,
      build: (context, rows, _) {
        final groups = <String, List<Map<String, dynamic>>>{};
        for (final r in rows.where((r) => r['status'] != 'cancelled')) {
          groups.putIfAbsent('${r['phone']}', () => []).add(r);
        }
        int spent(List<Map<String, dynamic>> l) => l.fold<int>(0, (a, r) => a + _num(r['total']));
        final list = groups.entries
            .where((e) => '${e.key} ${e.value.first['customer_name']}'.contains(_query))
            .toList()
          ..sort((a, b) => spent(b.value).compareTo(spent(a.value)));

        return [
          TextField(
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search), hintText: 'اسم أو رقم هاتف'),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text('${list.length} زبون'),
          ),
          for (final e in list.take(200))
            Card(
              child: ExpansionTile(
                leading: Icon(e.value.length >= 5 ? Icons.workspace_premium : Icons.person,
                    color: kPrimary),
                title: Text('${e.value.first['customer_name']}'),
                subtitle: Text('${customerBadge(e.value.where((r) => r['status'] == 'delivered').length)}\n'
                    '${e.value.length} طلب · ${dzd(spent(e.value))}'),
                children: [
                  Text(e.key, textDirection: TextDirection.ltr),
                  Text('طوابع الولاء: ${e.value.where((r) => r['status'] == 'delivered').length}'),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton.icon(
                        icon: const Icon(Icons.call),
                        label: const Text('اتصال'),
                        onPressed: () => _open('tel:${e.key.replaceAll(RegExp(r'[^0-9+]'), '')}'),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.chat),
                        label: const Text('واتساب'),
                        onPressed: () {
                          var p = e.key.replaceAll(RegExp(r'[^0-9]'), '');
                          if (p.startsWith('0')) p = '213${p.substring(1)}';
                          _open('https://wa.me/$p');
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ];
      },
    );
  }
}

/// إدارة المخزون السريعة
class AdminStockScreen extends StatelessWidget {
  const AdminStockScreen({super.key});

  Future<void> _setQty(
      BuildContext context, Map<String, dynamic> p, VoidCallback reload) async {
    var value = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('كمية ${p['name']}'),
        content: TextField(
            autofocus: true,
            keyboardType: TextInputType.number,
            onChanged: (v) => value = v.trim()),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('حفظ')),
        ],
      ),
    );
    final q = int.tryParse(value);
    if (ok != true || q == null || q < 0 || !context.mounted) return;
    await _update(context, p['id'], {'stock_quantity': q, 'in_stock': q > 0}, reload);
  }

  Future<void> _update(BuildContext context, Object id, Map<String, dynamic> v,
      VoidCallback reload) async {
    try {
      await db.from('products').update(v).eq('id', id);
    } catch (_) {
      if (context.mounted) _msg(context, 'تعذّر الحفظ');
    }
    reload();
  }

  @override
  Widget build(BuildContext context) {
    return _Loader<List<Map<String, dynamic>>>(
      title: 'المخزون',
      load: () async => List<Map<String, dynamic>>.from(
          await db.from('products').select().order('stock_quantity', ascending: true)),
      build: (context, rows, reload) => [
        for (final p in rows)
          Card(
            child: ListTile(
              title: Text('${p['name']}'),
              onTap: () => _setQty(context, p, reload),
              subtitle: Row(
                children: [
                  if (p['stock_quantity'] != null) ...[
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: _num(p['stock_quantity']) <= 0
                          ? null
                          : () => _update(context, p['id'],
                              {'stock_quantity': _num(p['stock_quantity']) - 1}, reload),
                    ),
                    Text('${p['stock_quantity']}',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _num(p['stock_quantity']) <= 3 ? Colors.red : null)),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () => _update(context, p['id'],
                          {'stock_quantity': _num(p['stock_quantity']) + 1}, reload),
                    ),
                  ] else
                    TextButton(
                      onPressed: () => _setQty(context, p, reload),
                      child: const Text('تحديد الكمية'),
                    ),
                ],
              ),
              trailing: Switch(
                value: p['in_stock'] != false,
                onChanged: (v) => _update(context, p['id'], {'in_stock': v}, reload),
              ),
            ),
          ),
      ],
    );
  }
}

/// أجندة الإنتاج: المواعيد والعربون والملاحظات
class AdminAgendaScreen extends StatelessWidget {
  const AdminAgendaScreen({super.key});

  Future<void> _edit(BuildContext context, Map<String, dynamic> r, VoidCallback reload) async {
    var deposit = '${r['deposit_paid'] ?? ''}';
    var note = '${r['admin_notes'] ?? ''}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${r['customer_name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: deposit,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'العربون المدفوع (دج)'),
              onChanged: (v) => deposit = v,
            ),
            TextFormField(
              initialValue: note,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'ملاحظة داخلية'),
              onChanged: (v) => note = v,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db.from('orders').update({
        'deposit_paid': num.tryParse(deposit) ?? 0,
        'admin_notes': note,
      }).eq('id', r['id']);
    } catch (_) {
      if (context.mounted) _msg(context, 'تعذّر الحفظ');
    }
    reload();
  }

  @override
  Widget build(BuildContext context) {
    return _Loader<List<Map<String, dynamic>>>(
      title: 'أجندة الإنتاج',
      load: _orders,
      build: (context, rows, reload) {
        final open = rows
            .where((r) =>
                r['needed_date'] != null &&
                r['status'] != 'delivered' &&
                r['status'] != 'cancelled')
            .toList()
          ..sort((a, b) => '${a['needed_date']}'.compareTo('${b['needed_date']}'));
        final byDay = <String, List<Map<String, dynamic>>>{};
        for (final r in open) {
          byDay.putIfAbsent('${r['needed_date']}', () => []).add(r);
        }
        if (byDay.isEmpty) return [const Center(child: Text('لا توجد مواعيد قادمة'))];
        return [
          for (final day in byDay.entries)
            _section('📅 ${day.key}  (${day.value.length})', [
              for (final r in day.value)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${r['customer_name']} · ${dzd(_num(r['total']))}'),
                  subtitle: Text([
                    ((r['items'] as List?) ?? const [])
                        .map((i) => '${(i as Map)['name']} × ${i['qty']}')
                        .join('، '),
                    'الباقي: ${dzd(_num(r['total']) - _num(r['deposit_paid']))}',
                    if ('${r['admin_notes'] ?? ''}'.isNotEmpty) '📝 ${r['admin_notes']}',
                  ].join('\n')),
                  trailing: const Icon(Icons.edit_note),
                  onTap: () => _edit(context, r, reload),
                ),
            ]),
        ];
      },
    );
  }
}

/// بطاقة ولاء الزبون
class LoyaltyScreen extends StatefulWidget {
  const LoyaltyScreen({super.key});

  @override
  State<LoyaltyScreen> createState() => _LoyaltyState();
}

class _LoyaltyState extends State<LoyaltyScreen> {
  final _code = TextEditingController();
  final _phone = TextEditingController();
  int? _count;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      final r = await db.rpc('loyalty_status',
          params: {'p_code': _code.text.trim(), 'p_phone': _phone.text.trim()});
      if (!mounted) return;
      if (r == null) _msg(context, 'لم نجد طلبًا بهذا الرمز والرقم');
      setState(() => _count = r == null ? null : _num(r));
    } catch (_) {
      if (mounted) _msg(context, 'تعذّر الاتصال');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final count = _count;
    final stamps = count == null ? 0 : (count > 0 && count % kLoyaltyGoal == 0 ? kLoyaltyGoal : count % kLoyaltyGoal);
    return Scaffold(
      appBar: AppBar(title: const Text('بطاقة الولاء')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('أدخل رمز أحد طلباتك ورقم هاتفك'),
          const SizedBox(height: 10),
          TextField(controller: _code, decoration: const InputDecoration(labelText: 'رمز الطلب')),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'رقم الهاتف'),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _check, child: const Text('عرض بطاقتي')),
          if (count != null) ...[
            const SizedBox(height: 20),
            Text(customerBadge(count),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < kLoyaltyGoal; i++)
                  CircleAvatar(
                    backgroundColor: i < stamps ? kPrimary : kPrimarySoft,
                    child: Icon(Icons.cake, color: i < stamps ? Colors.white : kPrimary),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              stamps == kLoyaltyGoal
                  ? '🎉 مبروك! اطلب هديتك من المحل'
                  : 'بقي ${kLoyaltyGoal - stamps} طلبات للحصول على هدية',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ],
      ),
    );
  }
}
