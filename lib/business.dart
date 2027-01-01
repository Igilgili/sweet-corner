import 'package:flutter/material.dart';

import 'main.dart';

// المواد الأولية والوصفات، والأرباح الحقيقية

double _d(Object? v) => double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0;

void _toast(BuildContext c, String t) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

Future<Map<String, String>?> _form(BuildContext context, String title, Map<String, String> fields) {
  final values = {for (final k in fields.keys) k: fields[k]!};
  return showDialog<Map<String, String>>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final k in fields.keys)
            TextFormField(
              initialValue: fields[k],
              decoration: InputDecoration(labelText: k),
              onChanged: (v) => values[k] = v,
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(values), child: const Text('حفظ')),
      ],
    ),
  );
}

/// عدد المواد التي وصلت إلى حد التنبيه
Future<int> lowMaterialsCount() async {
  final r = await db.from('raw_materials').select('stock_qty,min_qty');
  return r.where((m) => _d(m['min_qty']) > 0 && _d(m['stock_qty']) <= _d(m['min_qty'])).length;
}

class MaterialsScreen extends StatefulWidget {
  const MaterialsScreen({super.key});

  @override
  State<MaterialsScreen> createState() => _MaterialsState();
}

class _MaterialsState extends State<MaterialsScreen> {
  List<Map<String, dynamic>> _materials = [], _products = [], _links = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await db.from('raw_materials').select().order('name');
      final p = await db.from('products').select().order('name');
      final l = await db.from('product_materials').select();
      _materials = List<Map<String, dynamic>>.from(m);
      _products = List<Map<String, dynamic>>.from(p);
      _links = List<Map<String, dynamic>>.from(l);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر التحميل');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _run(Future<dynamic> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ');
    }
    await _load();
  }

  Future<void> _editMaterial(Map<String, dynamic> m) async {
    final v = await _form(context, '${m['name']}', {
      'الكمية في المخزون': '${m['stock_qty'] ?? 0}',
      'حد التنبيه': '${m['min_qty'] ?? 0}',
    });
    if (v == null) return;
    await _run(() => db.from('raw_materials').update({
          'stock_qty': _d(v['الكمية في المخزون']),
          'min_qty': _d(v['حد التنبيه']),
        }).eq('id', m['id']));
  }

  Future<void> _addLink(Object productId) async {
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('اختر المادة'),
        children: [
          for (final m in _materials)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop('${m['id']}'),
              child: Text('${m['name']} (${m['unit']})'),
            ),
        ],
      ),
    );
    if (id == null || !mounted) return;
    final v = await _form(context, 'الكمية لكل قطعة مباعة', {'الكمية': ''});
    final qty = _d(v?['الكمية']);
    if (qty <= 0) return;
    await _run(() => db
        .from('product_materials')
        .upsert({'product_id': productId, 'material_id': id, 'qty': qty}));
  }

  @override
  Widget build(BuildContext context) {
    final byId = {for (final m in _materials) '${m['id']}': m};
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('المواد والوصفات'),
          bottom: const TabBar(tabs: [Tab(text: 'مخزون المواد'), Tab(text: 'مكونات المنتجات')]),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  ListView(
                    children: [
                      if (_materials.isEmpty)
                        const ListTile(title: Text('أضف فاتورة شراء لتظهر المواد')),
                      for (final m in _materials)
                        ListTile(
                          leading: Icon(
                              _d(m['min_qty']) > 0 && _d(m['stock_qty']) <= _d(m['min_qty'])
                                  ? Icons.warning_amber
                                  : Icons.inventory_2_outlined,
                              color: _d(m['min_qty']) > 0 && _d(m['stock_qty']) <= _d(m['min_qty'])
                                  ? Colors.red
                                  : kPrimary),
                          title: Text('${m['name']}'),
                          subtitle: Text(
                              'المخزون: ${m['stock_qty'] ?? 0} ${m['unit']} · السعر: ${m['current_price']} دج'),
                          onTap: () => _editMaterial(m),
                        ),
                    ],
                  ),
                  ListView(
                    children: [
                      for (final p in _products)
                        Builder(builder: (context) {
                          final mine =
                              _links.where((l) => '${l['product_id']}' == '${p['id']}').toList();
                          final cost = mine.fold<double>(
                              0,
                              (a, l) =>
                                  a +
                                  _d(l['qty']) * _d(byId['${l['material_id']}']?['current_price']));
                          final price = _d(p['price']);
                          return ExpansionTile(
                            title: Text('${p['name']}'),
                            subtitle: Text(mine.isEmpty
                                ? 'بدون مكونات'
                                : 'التكلفة: ${cost.round()} دج · الربح: ${(price - cost).round()} دج'),
                            children: [
                              for (final l in mine)
                                ListTile(
                                  dense: true,
                                  title: Text('${byId['${l['material_id']}']?['name']} × ${l['qty']}'),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.close, color: Colors.red),
                                    onPressed: () => _run(() => db
                                        .from('product_materials')
                                        .delete()
                                        .eq('product_id', p['id'])
                                        .eq('material_id', l['material_id'])),
                                  ),
                                ),
                              TextButton.icon(
                                onPressed: () => _addLink(p['id'] as Object),
                                icon: const Icon(Icons.add),
                                label: const Text('إضافة مكوّن'),
                              ),
                            ],
                          );
                        }),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class ProfitScreen extends StatefulWidget {
  const ProfitScreen({super.key});

  @override
  State<ProfitScreen> createState() => _ProfitState();
}

class _ProfitState extends State<ProfitScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  double _sales = 0, _purchases = 0;
  List<Map<String, dynamic>> _expenses = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final from = _month.toUtc().toIso8601String();
    final to = DateTime(_month.year, _month.month + 1).toUtc().toIso8601String();
    setState(() => _loading = true);
    try {
      final o = await db
          .from('orders')
          .select('total,status')
          .eq('status', 'delivered')
          .gte('created_at', from)
          .lt('created_at', to);
      final p = await db
          .from('purchase_invoices')
          .select('total_amount')
          .gte('created_at', from)
          .lt('created_at', to);
      final e = await db
          .from('expenses')
          .select()
          .gte('created_at', from)
          .lt('created_at', to)
          .order('created_at');
      _sales = o.fold<double>(0, (a, r) => a + _d(r['total']));
      _purchases = p.fold<double>(0, (a, r) => a + _d(r['total_amount']));
      _expenses = List<Map<String, dynamic>>.from(e);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر التحميل');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _addExpense() async {
    final v = await _form(context, 'مصروف جديد', {'البيان': '', 'المبلغ': ''});
    if (v == null || v['البيان']!.trim().isEmpty || _d(v['المبلغ']) <= 0) return;
    try {
      await db.from('expenses').insert({'label': v['البيان'], 'amount': _d(v['المبلغ'])});
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ');
    }
    await _load();
  }

  void _move(int delta) {
    _month = DateTime(_month.year, _month.month + delta);
    _load();
  }

  Widget _line(String label, double v, [Color? color]) => ListTile(
        title: Text(label),
        trailing: Text('${v.round()} دج',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: color)),
      );

  @override
  Widget build(BuildContext context) {
    final other = _expenses.fold<double>(0, (a, r) => a + _d(r['amount']));
    final profit = _sales - _purchases - other;
    return Scaffold(
      appBar: AppBar(title: const Text('الأرباح الحقيقية')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _addExpense, icon: const Icon(Icons.add), label: const Text('مصروف')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 90),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(onPressed: () => _move(-1), icon: const Icon(Icons.arrow_back)),
              Text('${_month.month}/${_month.year}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              IconButton(onPressed: () => _move(1), icon: const Icon(Icons.arrow_forward)),
            ],
          ),
          if (_loading) const LinearProgressIndicator(),
          _line('مبيعات الطلبات المسلّمة', _sales),
          _line('المشتريات', -_purchases),
          _line('المصاريف الأخرى', -other),
          const Divider(),
          _line('صافي الربح', profit, profit >= 0 ? Colors.green : Colors.red),
          for (final e in _expenses)
            ListTile(
              dense: true,
              title: Text('${e['label']}'),
              subtitle: Text('${_d(e['amount']).round()} دج'),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  try {
                    await db.from('expenses').delete().eq('id', e['id']);
                  } catch (_) {}
                  await _load();
                },
              ),
            ),
        ],
      ),
    );
  }
}
