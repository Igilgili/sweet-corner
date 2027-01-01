import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';

/// حاسبة ركن الحلويات — تخزين محلي على الهاتف.
/// الأسعار تحفظ بسعر الوحدة الأساسية: غرام أو ملليلتر أو حبة.
class Ingredient {
  final String id;
  String name;
  String unit; // g, ml, piece
  double stock; // بالوحدة الأساسية
  double purchasePrice; // سعر الكمية المشتراة بالدينار
  double purchaseQty; // كمية الشراء بالوحدة الأساسية

  Ingredient({
    required this.id,
    required this.name,
    required this.unit,
    required this.stock,
    required this.purchasePrice,
    required this.purchaseQty,
  });

  double get unitCost => purchaseQty <= 0 ? 0 : purchasePrice / purchaseQty;

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'unit': unit, 'stock': stock,
    'purchasePrice': purchasePrice, 'purchaseQty': purchaseQty,
  };

  factory Ingredient.fromJson(Map<String, dynamic> j) => Ingredient(
    id: '${j['id']}', name: '${j['name']}', unit: '${j['unit']}',
    stock: (j['stock'] as num).toDouble(),
    purchasePrice: (j['purchasePrice'] as num).toDouble(),
    purchaseQty: (j['purchaseQty'] as num).toDouble(),
  );
}

class RecipeLine {
  final String ingredientId;
  double quantity;
  RecipeLine(this.ingredientId, this.quantity);
  Map<String, dynamic> toJson() => {'ingredientId': ingredientId, 'quantity': quantity};
  factory RecipeLine.fromJson(Map<String, dynamic> j) =>
      RecipeLine('${j['ingredientId']}', (j['quantity'] as num).toDouble());
}

class SavedRecipe {
  final String id;
  String name;
  int portions;
  double extraCost;
  List<RecipeLine> lines;

  SavedRecipe({
    required this.id, required this.name, required this.portions,
    required this.extraCost, required this.lines,
  });

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'portions': portions,
    'extraCost': extraCost, 'lines': lines.map((e) => e.toJson()).toList(),
  };

  factory SavedRecipe.fromJson(Map<String, dynamic> j) => SavedRecipe(
    id: '${j['id']}', name: '${j['name']}',
    portions: (j['portions'] as num).toInt(),
    extraCost: (j['extraCost'] as num).toDouble(),
    lines: (j['lines'] as List).map((e) => RecipeLine.fromJson(Map<String, dynamic>.from(e))).toList(),
  );
}

class BakeryCalculatorScreen extends StatefulWidget {
  const BakeryCalculatorScreen({super.key});
  @override
  State<BakeryCalculatorScreen> createState() => _BakeryCalculatorScreenState();
}

class _BakeryCalculatorScreenState extends State<BakeryCalculatorScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final List<Ingredient> _ingredients = [];
  final List<SavedRecipe> _recipes = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _tabs.addListener(_onTabChanged);
    _load();
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final a = jsonDecode(p.getString('sc_ingredients_v1') ?? '[]') as List;
      _ingredients.addAll(a.map((e) => Ingredient.fromJson(Map<String, dynamic>.from(e))));
      final b = jsonDecode(p.getString('sc_recipes_v1') ?? '[]') as List;
      _recipes.addAll(b.map((e) => SavedRecipe.fromJson(Map<String, dynamic>.from(e))));
    } catch (_) {
      // نتجاوز البيانات القديمة غير الصالحة دون تعطيل التطبيق.
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('sc_ingredients_v1', jsonEncode(_ingredients.map((e) => e.toJson()).toList()));
    await p.setString('sc_recipes_v1', jsonEncode(_recipes.map((e) => e.toJson()).toList()));
  }

  String _unitName(String unit) => unit == 'g' ? 'غ' : unit == 'ml' ? 'مل' : 'حبة';
  String _money(double n) => '${n.toStringAsFixed(2)} د.ج';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('حاسبة ركن الحلويات'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          labelColor: kPrimary,
          tabs: const [
            Tab(icon: Icon(Icons.inventory_2_outlined), text: 'المواد'),
            Tab(icon: Icon(Icons.menu_book_outlined), text: 'الوصفات'),
            Tab(icon: Icon(Icons.swap_horiz), text: 'التحويل'),
            Tab(icon: Icon(Icons.trending_up), text: 'التسعير'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(controller: _tabs, children: [
              _inventoryTab(),
              _recipesTab(),
              _converterTab(),
              _pricingTab(),
            ]),
      floatingActionButton: _tabs.index == 0
          ? FloatingActionButton.extended(
              onPressed: _addIngredient,
              icon: const Icon(Icons.add),
              label: const Text('إضافة مادة'),
            )
          : _tabs.index == 1
              ? FloatingActionButton.extended(
                  onPressed: _addRecipe,
                  icon: const Icon(Icons.add),
                  label: const Text('وصفة جديدة'),
                )
              : null,
    );
  }

  Widget _inventoryTab() {
    if (_ingredients.isEmpty) {
      return const _EmptyHint(
        icon: Icons.inventory_2_outlined,
        title: 'قائمة المواد الأولية فارغة',
        subtitle: 'أضف الفرينة والسكر والزبدة والبيض… وحدد سعر الشراء.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
      children: [
        _infoCard('تحديث الأسعار تلقائياً', 'عند تعديل سعر المادة، تتحدث تكلفة كل الوصفات المحفوظة تلقائياً.'),
        for (final x in _ingredients)
          Card(
            child: ListTile(
              leading: CircleAvatar(backgroundColor: kPrimarySoft, child: const Icon(Icons.grain, color: kPrimary)),
              title: Text(x.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('المخزون: ${x.stock.toStringAsFixed(2)} ${_unitName(x.unit)}  •  سعر الوحدة: ${_money(x.unitCost)}'),
              trailing: PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'edit') _editIngredient(x);
                  if (v == 'delete') _deleteIngredient(x);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('تعديل المادة')),
                  PopupMenuItem(value: 'delete', child: Text('حذف المادة')),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _recipesTab() {
    if (_recipes.isEmpty) {
      return const _EmptyHint(
        icon: Icons.menu_book_outlined,
        title: 'لا توجد وصفات محفوظة',
        subtitle: 'أنشئ وصفة وأضف مكوناتها لتحسب تكلفتها وسعر القطعة.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
      children: [
        for (final r in _recipes)
          Builder(builder: (_) {
            final cost = _recipeCost(r);
            return Card(
              child: ListTile(
                leading: const CircleAvatar(child: Text('🧁')),
                title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${r.portions} حصة • تكلفة الدفعة ${_money(cost)} • الحصة ${_money(cost / (r.portions <= 0 ? 1 : r.portions))}'),
                isThreeLine: true,
                onTap: () => _showRecipe(r),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'edit') _editRecipe(r);
                    if (v == 'delete') _deleteRecipe(r);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('تعديل الوصفة')),
                    PopupMenuItem(value: 'delete', child: Text('حذف الوصفة')),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  double _recipeCost(SavedRecipe r) {
    var total = r.extraCost;
    for (final line in r.lines) {
      final i = _ingredients.where((x) => x.id == line.ingredientId).firstOrNull;
      if (i != null) total += i.unitCost * line.quantity;
    }
    return total;
  }

  Widget _converterTab() => _ConverterPanel(money: _money);

  Widget _pricingTab() => _PricingPanel(money: _money);

  Future<void> _addIngredient() async {
    final result = await showDialog<Ingredient>(
      context: context, builder: (_) => const _IngredientDialog(),
    );
    if (result == null) return;
    setState(() => _ingredients.add(result));
    await _save();
  }

  Future<void> _editIngredient(Ingredient item) async {
    final result = await showDialog<Ingredient>(
      context: context, builder: (_) => _IngredientDialog(existing: item),
    );
    if (result == null) return;
    setState(() {
      item.name = result.name;
      item.unit = result.unit;
      item.stock = result.stock;
      item.purchasePrice = result.purchasePrice;
      item.purchaseQty = result.purchaseQty;
    });
    await _save();
  }

  Future<void> _deleteIngredient(Ingredient item) async {
    final ok = await _confirm('حذف ${item.name}؟', 'لن تُحذف الوصفات، لكن هذا المكون لن يدخل في حساب تكلفتها.');
    if (!ok) return;
    setState(() => _ingredients.remove(item));
    await _save();
  }

  Future<void> _addRecipe() async {
    if (_ingredients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أضف المواد الأولية أولاً.')));
      _tabs.animateTo(0);
      return;
    }
    final r = await showDialog<SavedRecipe>(context: context, builder: (_) => _RecipeDialog(ingredients: _ingredients));
    if (r == null) return;
    setState(() => _recipes.add(r));
    await _save();
  }

  Future<void> _editRecipe(SavedRecipe old) async {
    final r = await showDialog<SavedRecipe>(context: context, builder: (_) => _RecipeDialog(ingredients: _ingredients, existing: old));
    if (r == null) return;
    setState(() {
      old.name = r.name;
      old.portions = r.portions;
      old.extraCost = r.extraCost;
      old.lines = r.lines;
    });
    await _save();
  }

  Future<void> _deleteRecipe(SavedRecipe r) async {
    final ok = await _confirm('حذف وصفة ${r.name}؟', 'سيتم حذف الوصفة المحفوظة من هذا الهاتف.');
    if (!ok) return;
    setState(() => _recipes.remove(r));
    await _save();
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: Text(title), content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
        ],
      )) ?? false;

  void _showRecipe(SavedRecipe r) {
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (_) => SafeArea(child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          for (final line in r.lines)
            Builder(builder: (_) {
              final i = _ingredients.where((x) => x.id == line.ingredientId).firstOrNull;
              return Text('• ${i?.name ?? 'مادة محذوفة'}: ${line.quantity} ${i == null ? '' : _unitName(i.unit)}');
            }),
          const Divider(),
          Text('تكلفة الدفعة: ${_money(_recipeCost(r))}', style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('تكلفة الحصة: ${_money(_recipeCost(r) / (r.portions <= 0 ? 1 : r.portions))}'),
          const SizedBox(height: 10),
        ]),
      )),
    );
  }
}

class _IngredientDialog extends StatefulWidget {
  final Ingredient? existing;
  const _IngredientDialog({this.existing});
  @override
  State<_IngredientDialog> createState() => _IngredientDialogState();
}

class _IngredientDialogState extends State<_IngredientDialog> {
  late final TextEditingController _name, _stock, _price, _qty;
  String _unit = 'g';
  @override
  void initState() {
    super.initState();
    final x = widget.existing;
    _name = TextEditingController(text: x?.name ?? '');
    _stock = TextEditingController(text: x?.stock.toString() ?? '0');
    _price = TextEditingController(text: x?.purchasePrice.toString() ?? '');
    _qty = TextEditingController(text: x?.purchaseQty.toString() ?? '1000');
    _unit = x?.unit ?? 'g';
  }
  @override
  void dispose() { _name.dispose(); _stock.dispose(); _price.dispose(); _qty.dispose(); super.dispose(); }

  double _n(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.')) ?? 0;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'إضافة مادة أولية' : 'تعديل المادة'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم المادة')),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        value: _unit, decoration: const InputDecoration(labelText: 'وحدة القياس الأساسية'),
        items: const [
          DropdownMenuItem(value: 'g', child: Text('غرام')),
          DropdownMenuItem(value: 'ml', child: Text('ملليلتر')),
          DropdownMenuItem(value: 'piece', child: Text('حبة')),
        ],
        onChanged: (v) => setState(() { _unit = v ?? 'g'; _qty.text = _unit == 'piece' ? '1' : '1000'; }),
      ),
      TextField(controller: _stock, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المخزون الحالي (غ / مل / حبة)')),
      TextField(controller: _price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الشراء بالدينار')),
      TextField(controller: _qty, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية التي اشتريتها (غ / مل / حبة)')),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: () {
        if (_name.text.trim().isEmpty || _n(_price) < 0 || _n(_qty) <= 0) return;
        Navigator.pop(context, Ingredient(
          id: widget.existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
          name: _name.text.trim(), unit: _unit, stock: _n(_stock),
          purchasePrice: _n(_price), purchaseQty: _n(_qty),
        ));
      }, child: const Text('حفظ')),
    ],
  );
}

class _RecipeDialog extends StatefulWidget {
  final List<Ingredient> ingredients;
  final SavedRecipe? existing;
  const _RecipeDialog({required this.ingredients, this.existing});
  @override
  State<_RecipeDialog> createState() => _RecipeDialogState();
}

class _RecipeDialogState extends State<_RecipeDialog> {
  late final TextEditingController _name, _portions, _extra;
  late List<RecipeLine> _lines;
  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    _name = TextEditingController(text: r?.name ?? '');
    _portions = TextEditingController(text: r?.portions.toString() ?? '20');
    _extra = TextEditingController(text: r?.extraCost.toString() ?? '0');
    _lines = r?.lines.map((e) => RecipeLine(e.ingredientId, e.quantity)).toList() ?? [];
  }
  @override
  void dispose() { _name.dispose(); _portions.dispose(); _extra.dispose(); super.dispose(); }
  double _num(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.')) ?? 0;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'إنشاء وصفة' : 'تعديل الوصفة'),
    content: SizedBox(width: double.maxFinite, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم الوصفة')),
      TextField(controller: _portions, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد القطع / الحصص الناتجة')),
      TextField(controller: _extra, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تكاليف إضافية للدفعة (غاز، تغليف...)')),
      const Divider(),
      const Align(alignment: Alignment.centerRight, child: Text('المكونات', style: TextStyle(fontWeight: FontWeight.bold))),
      for (var n = 0; n < _lines.length; n++)
        Row(children: [
          Expanded(child: DropdownButton<String>(
            isExpanded: true, value: widget.ingredients.any((x) => x.id == _lines[n].ingredientId) ? _lines[n].ingredientId : null,
            hint: const Text('المادة'),
            items: widget.ingredients.map((x) => DropdownMenuItem(value: x.id, child: Text('${x.name} (${x.unit == 'g' ? 'غ' : x.unit == 'ml' ? 'مل' : 'حبة'})'))).toList(),
            onChanged: (v) => setState(() { if (v != null) _lines[n] = RecipeLine(v, _lines[n].quantity); }),
          )),
          SizedBox(width: 82, child: TextFormField(
            key: ValueKey('q$n-${_lines[n].quantity}'),
            initialValue: _lines[n].quantity.toString(),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'الكمية'),
            onChanged: (v) => _lines[n].quantity = double.tryParse(v.replaceAll(',', '.')) ?? 0,
          )),
          IconButton(onPressed: () => setState(() => _lines.removeAt(n)), icon: const Icon(Icons.delete_outline)),
        ]),
      OutlinedButton.icon(
        onPressed: () => setState(() => _lines.add(RecipeLine(widget.ingredients.first.id, 0))),
        icon: const Icon(Icons.add), label: const Text('إضافة مكون'),
      ),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: () {
        final portions = _num(_portions).round();
        if (_name.text.trim().isEmpty || portions <= 0 || _lines.isEmpty) return;
        Navigator.pop(context, SavedRecipe(
          id: widget.existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
          name: _name.text.trim(), portions: portions, extraCost: _num(_extra),
          lines: _lines.where((e) => e.quantity > 0).toList(),
        ));
      }, child: const Text('حفظ الوصفة')),
    ],
  );
}

class _ConverterPanel extends StatefulWidget {
  final String Function(double) money;
  const _ConverterPanel({required this.money});
  @override
  State<_ConverterPanel> createState() => _ConverterPanelState();
}
class _ConverterPanelState extends State<_ConverterPanel> {
  final _amount = TextEditingController(text: '1000');
  String _from = 'mg', _to = 'g';
  final Map<String, double> _factor = {'mg': 0.001, 'g': 1, 'kg': 1000, 'ml': 1, 'cl': 10, 'l': 1000};
  String _label(String u) => {'mg':'ملغ','g':'غ','kg':'كغ','ml':'مل','cl':'سل','l':'لتر'}[u]!;
  double get _result {
    final n = double.tryParse(_amount.text.replaceAll(',', '.')) ?? 0;
    final mass = {'mg','g','kg'}.contains(_from);
    final targetMass = {'mg','g','kg'}.contains(_to);
    if (mass != targetMass) return -1; // لا نحول الوزن إلى الحجم دون كثافة المادة.
    return n * _factor[_from]! / _factor[_to]!;
  }
  @override
  void dispose() { _amount.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('تحويل الوحدات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    const SizedBox(height: 8),
    TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'الكمية')),
    const SizedBox(height: 12),
    Row(children: [
      Expanded(child: DropdownButtonFormField(value: _from, decoration: const InputDecoration(labelText: 'من'), items: _factor.keys.map((u) => DropdownMenuItem(value: u, child: Text(_label(u)))).toList(), onChanged: (v) => setState(() => _from = v ?? 'g'))),
      const SizedBox(width: 10),
      Expanded(child: DropdownButtonFormField(value: _to, decoration: const InputDecoration(labelText: 'إلى'), items: _factor.keys.map((u) => DropdownMenuItem(value: u, child: Text(_label(u)))).toList(), onChanged: (v) => setState(() => _to = v ?? 'kg'))),
    ]),
    const SizedBox(height: 18),
    Card(color: kPrimarySoft, child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
      const Text('النتيجة', style: TextStyle(color: kBrown)),
      const SizedBox(height: 6),
      Text(_result < 0 ? 'غير ممكن دون معرفة كثافة المادة' : '${_result.toStringAsFixed(4)} ${_label(_to)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: kPrimary)),
    ]))),
    const Text('الوحدات المتاحة: ملغ، غ، كغ، مل، سل، لتر. لا توجد وحدة ميكروغرام.', style: TextStyle(color: kMuted)),
  ]);
}

class _PricingPanel extends StatefulWidget {
  final String Function(double) money;
  const _PricingPanel({required this.money});
  @override
  State<_PricingPanel> createState() => _PricingPanelState();
}
class _PricingPanelState extends State<_PricingPanel> {
  final _cost = TextEditingController(text: '1000');
  final _margin = TextEditingController(text: '30');
  final _qty = TextEditingController(text: '20');
  double _v(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.')) ?? 0;
  @override
  void dispose() { _cost.dispose(); _margin.dispose(); _qty.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final cost = _v(_cost), margin = _v(_margin), qty = _v(_qty);
    final price = cost * (1 + margin / 100);
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('حساب سعر البيع والربح', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      TextField(controller: _cost, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'تكلفة الدفعة بالدينار')),
      TextField(controller: _qty, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'عدد القطع الناتجة')),
      TextField(controller: _margin, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'نسبة الزيادة على التكلفة %')),
      const SizedBox(height: 16),
      Card(color: kPrimarySoft, child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
        _resultRow('سعر بيع الدفعة المقترح', widget.money(price)),
        _resultRow('سعر القطعة المقترح', widget.money(qty <= 0 ? 0 : price / qty)),
        _resultRow('الربح المتوقع', widget.money(price - cost)),
        _resultRow('الربح لكل قطعة', widget.money(qty <= 0 ? 0 : (price - cost) / qty)),
      ]))),
      const Text('هذه النسبة زيادة على التكلفة وليست هامش ربح من سعر البيع.', style: TextStyle(color: kMuted)),
    ]);
  }
  Widget _resultRow(String label, String value) => Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [Expanded(child: Text(label)), Text(value, style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary))]));
}

class _EmptyHint extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  const _EmptyHint({required this.icon, required this.title, required this.subtitle});
  @override
  Widget build(BuildContext context) => Center(child: Padding(
    padding: const EdgeInsets.all(28),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 54, color: kPrimary),
      const SizedBox(height: 12),
      Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      const SizedBox(height: 6),
      Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: kMuted)),
    ]),
  ));
}

Widget _infoCard(String title, String subtitle) => Card(
  color: kPrimarySoft,
  child: ListTile(
    leading: const Icon(Icons.autorenew, color: kPrimary),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: kBrown)),
    subtitle: Text(subtitle),
  ),
);
