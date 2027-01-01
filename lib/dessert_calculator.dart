import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';

// حاسبة الحلويات: تكلفة الوصفة وسعر البيع بالحبة والكيلوغرام

const _key = 'dessertCalcV1';
const _units = {'kg': 'كغ', 'L': 'لتر', 'pc': 'قطعة'};
const _qtyUnits = {'g': 'غ', 'kg': 'كغ', 'ml': 'مل', 'L': 'لتر', 'pc': 'قطعة'};
const _kind = {'g': 'm', 'kg': 'm', 'ml': 'v', 'L': 'v', 'pc': 'p'};

// التحويل عبر JSON يجعل القوائم قابلة لإضافة أي عنصر
Map<String, dynamic> _defaults() => jsonDecode(jsonEncode(_initial)) as Map<String, dynamic>;

final Map<String, dynamic> _initial = {
      'ings': [
        for (final e in const [
          ['فرينة', 100, 'kg'], ['سكر', 120, 'kg'], ['زبدة', 900, 'kg'], ['بيض', 20, 'pc'],
          ['حليب', 110, 'L'], ['لوز', 1800, 'kg'], ['عسل', 1500, 'kg'],
        ])
          {'n': e[0], 'p': '${e[1]}', 'u': e[2]}
      ],
      'fixed': ['الماء', 'الكهرباء والغاز', 'الهدر', 'التغليف'],
      'rows': [
        {'i': 'فرينة', 'p': '100', 'pu': 'kg', 'q': '500', 'qu': 'g'}
      ],
      'fv': <String, dynamic>{},
      'name': '',
      'pieces': '',
      'weight': '',
      'margin': '30',
      'mode': 'cost',
    };

double _n(Object? v) => double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0;

String _money(double v) => '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2)} دج';

/// تكلفة سطر، أو null إذا كانت الوحدتان غير متوافقتين
double? _cost(Map row) {
  final p = _n(row['p']), q = _n(row['q']);
  if (p == 0 || q == 0) return 0;
  final priceKind = row['pu'] == 'kg' ? 'm' : row['pu'] == 'L' ? 'v' : 'p';
  if (_kind[row['qu']] != priceKind) return null;
  return p * (row['qu'] == 'g' || row['qu'] == 'ml' ? q / 1000 : q);
}

Widget _field(String label, Object? value, ValueChanged<String> onChanged,
        {bool number = true}) =>
    TextFormField(
      initialValue: '${value ?? ''}',
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: onChanged,
    );

Widget _pick(String? value, Map<String, String> items, ValueChanged<String?> onChanged) =>
    DropdownButton<String>(
      value: items.containsKey(value) ? value : null,
      items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
      onChanged: onChanged,
    );

class DessertCalculatorScreen extends StatefulWidget {
  const DessertCalculatorScreen({super.key});

  @override
  State<DessertCalculatorScreen> createState() => _DessertCalculatorState();
}

class _DessertCalculatorState extends State<DessertCalculatorScreen> {
  Map<String, dynamic>? _s;
  int _version = 0; // لإعادة بناء الحقول بعد تغيير القيم برمجيًا

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var s = _defaults();
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw != null) s = {...s, ...jsonDecode(raw) as Map<String, dynamic>};
    } catch (_) {}
    if (mounted) setState(() => _s = s);
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(_s));
    } catch (_) {}
  }

  void _change(VoidCallback f, {bool rebuildFields = false}) {
    setState(() {
      f();
      if (rebuildFields) _version++;
    });
    _save();
  }

  /// تحديث أسعار المكونات من فواتير الشراء
  Future<void> _sync() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final data = await db.from('raw_materials').select();
      if (!mounted) return;
      final s = _s!;
      final ings = s['ings'] as List;
      _change(() {
        for (final m in data) {
          final name = '${m['name']}'.trim();
          final unit = m['unit'] == 'pcs' ? 'pc' : '${m['unit']}';
          if (!_units.containsKey(unit)) continue;
          final value = {'n': name, 'p': '${m['current_price']}', 'u': unit};
          final i = ings.indexWhere((g) => (g as Map)['n'] == name);
          if (i < 0) {
            ings.add(value);
          } else {
            ings[i] = value;
          }
          for (final r in s['rows'] as List) {
            if ((r as Map)['i'] == name) {
              r['p'] = value['p'];
              r['pu'] = unit;
            }
          }
        }
      }, rebuildFields: true);
      messenger.showSnackBar(SnackBar(content: Text('تم تحديث ${data.length} سعرًا من الفواتير')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّرت المزامنة')));
    }
  }

  /// رفع الحاسبة إلى السحابة أو تنزيلها منها
  Future<void> _cloud(bool upload) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (upload) {
        await db.from('calc_state').upsert(
            {'id': 1, 'data': _s, 'updated_at': DateTime.now().toUtc().toIso8601String()});
      } else {
        final r = await db.from('calc_state').select().eq('id', 1).maybeSingle();
        if (r == null) {
          messenger.showSnackBar(const SnackBar(content: Text('لا توجد نسخة محفوظة')));
          return;
        }
        if (!mounted) return;
        _change(() => _s = Map<String, dynamic>.from(r['data'] as Map), rebuildFields: true);
      }
      messenger.showSnackBar(const SnackBar(content: Text('تمت المزامنة')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّرت المزامنة')));
    }
  }

  Widget _table(Map<String, dynamic> s) {
    final rows = s['rows'] as List;
    final ings = s['ings'] as List;
    final names = {for (final g in ings) '${(g as Map)['n']}': '${g['n']}'};
    Widget cell(Widget child) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: child);
    TableRow line(int i) {
      final r = rows[i] as Map;
      final cost = _cost(r);
      return TableRow(
        key: ValueKey('r$_version-${identityHashCode(r)}'),
        children: [
          cell(_pick(r['i'] as String?, names, (v) {
            final g = ings.firstWhere((x) => (x as Map)['n'] == v) as Map;
            _change(() {
              r['i'] = v;
              r['p'] = g['p'];
              r['pu'] = g['u'];
            }, rebuildFields: true);
          })),
          cell(_field('', r['p'], (v) => _change(() => r['p'] = v))),
          cell(_pick(r['pu'] as String?, _units, (v) => _change(() => r['pu'] = v))),
          cell(_field('', r['q'], (v) => _change(() => r['q'] = v))),
          cell(_pick(r['qu'] as String?, _qtyUnits, (v) => _change(() => r['qu'] = v))),
          cell(Text(cost == null ? '؟' : cost.toStringAsFixed(1),
              style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary))),
          IconButton(
            icon: const Icon(Icons.close, color: Colors.red, size: 18),
            onPressed: () => _change(() => rows.removeAt(i)),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: 620,
        child: Table(
          border: TableBorder.all(color: kPrimarySoft),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: const {
            0: FixedColumnWidth(130),
            1: FixedColumnWidth(90),
            2: FixedColumnWidth(80),
            3: FixedColumnWidth(90),
            4: FixedColumnWidth(80),
            5: FixedColumnWidth(90),
            6: FixedColumnWidth(60),
          },
          children: [
            TableRow(
              decoration: const BoxDecoration(color: kPrimarySoft),
              children: [
                for (final h in const ['المكوّن', 'السعر', 'لكل', 'الكمية', 'الوحدة', 'التكلفة', ''])
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(h, style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
            for (var i = 0; i < rows.length; i++) line(i),
          ],
        ),
      ),
    );
  }

  Widget _line(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            Text(value,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                    fontSize: bold ? 17 : 14)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final rows = s['rows'] as List;
    final fixed = s['fixed'] as List;
    final fv = s['fv'] as Map;
    final ingredients = rows.fold<double>(0, (a, r) => a + (_cost(r as Map) ?? 0));
    final other = fixed.fold<double>(0, (a, n) => a + _n(fv[n]));
    final all = ingredients + other;
    final m = _n(s['margin']);
    final sale = s['mode'] == 'sale' ? (m < 100 ? all / (1 - m / 100) : 0.0) : all * (1 + m / 100);
    final pieces = _n(s['pieces']), weight = _n(s['weight']);

    return Scaffold(
      appBar: AppBar(
        title: const Text('حاسبة لمياء'),
        actions: [
          PopupMenuButton<bool>(
            icon: const Icon(Icons.cloud_outlined),
            onSelected: _cloud,
            itemBuilder: (_) => const [
              PopupMenuItem(value: true, child: Text('حفظ للمدراء')),
              PopupMenuItem(value: false, child: Text('جلب المحفوظ')),
            ],
          ),
          IconButton(tooltip: 'أسعار الفواتير', icon: const Icon(Icons.sync), onPressed: _sync),
          IconButton(
            tooltip: 'الإدارة',
            icon: const Icon(Icons.settings),
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => _CalcSettings(state: s, save: _save)));
              if (mounted) setState(() => _version++);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Column(
            key: ValueKey('head$_version'),
            children: [
              _field('اسم الوصفة', s['name'], (v) => _change(() => s['name'] = v), number: false),
              Row(
                children: [
                  Expanded(
                      child: _field('عدد الحبات', s['pieces'], (v) => _change(() => s['pieces'] = v))),
                  const SizedBox(width: 6),
                  Expanded(
                      child: _field('الوزن (كغ)', s['weight'], (v) => _change(() => s['weight'] = v))),
                  const SizedBox(width: 6),
                  Expanded(
                      child: _field('الربح %', s['margin'], (v) => _change(() => s['margin'] = v))),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _pick(
                    s['mode'] as String?,
                    const {'cost': 'الهامش نسبة من التكلفة', 'sale': 'الهامش نسبة من سعر البيع'},
                    (v) => _change(() => s['mode'] = v)),
              ),
            ],
          ),
          _table(s),
          OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('إضافة مكوّن'),
            onPressed: () => _change(
                () => rows.add(<String, dynamic>{'i': '', 'p': '', 'pu': 'kg', 'q': '', 'qu': 'g'})),
          ),
          const SizedBox(height: 10),
          const Text('تكاليف أخرى', style: TextStyle(fontWeight: FontWeight.bold)),
          for (final n in fixed)
            KeyedSubtree(
              key: ValueKey('f$_version-$n'),
              child: _field('$n', fv[n], (v) => _change(() => fv[n] = v)),
            ),
          const SizedBox(height: 10),
          Card(
            color: kPrimarySoft,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _line('مجموع المكونات', _money(ingredients)),
                  _line('التكاليف الأخرى', _money(other)),
                  _line('المجموع الكلي', _money(all), bold: true),
                  const Divider(),
                  _line('سعر البيع بالحبة', pieces > 0 ? _money(sale / pieces) : 'أدخل العدد',
                      bold: true),
                  _line('سعر البيع بالكيلوغرام', weight > 0 ? _money(sale / weight) : 'أدخل الوزن',
                      bold: true),
                  _line('سعر البيع الإجمالي', _money(sale)),
                  _line('الربح الإجمالي', _money(sale - all)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// إدارة قائمة المكونات والتكاليف الثابتة
class _CalcSettings extends StatefulWidget {
  final Map<String, dynamic> state;
  final Future<void> Function() save;
  const _CalcSettings({required this.state, required this.save});

  @override
  State<_CalcSettings> createState() => _CalcSettingsState();
}

class _CalcSettingsState extends State<_CalcSettings> {
  void _change(VoidCallback f) {
    setState(f);
    widget.save();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final ings = s['ings'] as List;
    final fixed = s['fixed'] as List;
    final fv = s['fv'] as Map;
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة الحاسبة')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Text('المكونات', style: TextStyle(fontWeight: FontWeight.bold)),
          for (var i = 0; i < ings.length; i++)
            Row(
              key: ObjectKey(ings[i]),
              children: [
                Expanded(
                  flex: 2,
                  child: _field('الاسم', (ings[i] as Map)['n'], (v) {
                    final old = (ings[i] as Map)['n'];
                    _change(() {
                      (ings[i] as Map)['n'] = v;
                      for (final r in s['rows'] as List) {
                        if ((r as Map)['i'] == old) r['i'] = v;
                      }
                    });
                  }, number: false),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _field('السعر', (ings[i] as Map)['p'],
                      (v) => _change(() => (ings[i] as Map)['p'] = v)),
                ),
                _pick((ings[i] as Map)['u'] as String?, _units,
                    (v) => _change(() => (ings[i] as Map)['u'] = v)),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.red),
                  onPressed: () => _change(() => ings.removeAt(i)),
                ),
              ],
            ),
          OutlinedButton(
            onPressed: () => _change(
                () => ings.add(<String, dynamic>{'n': 'مكوّن ${ings.length + 1}', 'p': '0', 'u': 'kg'})),
            child: const Text('+ مكوّن جديد'),
          ),
          const SizedBox(height: 12),
          const Text('التكاليف الثابتة', style: TextStyle(fontWeight: FontWeight.bold)),
          for (final n in fixed.toList())
            ListTile(
              title: Text('$n'),
              trailing: IconButton(
                icon: const Icon(Icons.close, color: Colors.red),
                onPressed: () => _change(() {
                  fixed.remove(n);
                  fv.remove(n);
                }),
              ),
            ),
          TextField(
            decoration: const InputDecoration(labelText: 'بند جديد (ثم اضغط إدخال)'),
            onSubmitted: (v) {
              final name = v.trim();
              if (name.isNotEmpty && !fixed.contains(name)) _change(() => fixed.add(name));
            },
          ),
          const SizedBox(height: 20),
          TextButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('إعادة الضبط الافتراضي؟'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false), child: const Text('لا')),
                    FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(true), child: const Text('نعم')),
                  ],
                ),
              );
              if (ok != true || !context.mounted) return;
              s.addAll(_defaults());
              await widget.save();
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('إعادة الضبط الافتراضي'),
          ),
        ],
      ),
    );
  }
}
