import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart';

// رقم الإصدار الحالي للتطبيق (لمقارنته بالتحديثات المتوفرة)
const String kAppVersion = '1.0.0';

// ============================================================
//  extras.dart — إضافات متقدمة لتطبيق ركن الحلويات (sweet_corner)
//  1) نافذة التحديث التلقائي للتطبيق (AppUpdateChecker)
//  2) حاسبة طلبيات المناسبات (EventCalculatorScreen)
//  3) تشكيلة العلبة الخاصة (BoxMixScreen)
//  4) مساعد اختيار الحلويات حسب الميزانية (SweetAssistantScreen)
//  5) تصدير تقرير المبيعات CSV (exportOrdersCsv)
// ============================================================

// ------------------------------------------------------------
//  1) التحديث التلقائي للتطبيق
// ------------------------------------------------------------
class AppUpdateChecker {
  AppUpdateChecker._();
  static bool _shown = false;

  static int _compareVersions(String a, String b) {
    final pa = a.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
    final pb = b.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  static void listen(BuildContext context) {
    void check() {
      if (_shown) return;
      final latest = latestAppVersion.value.trim();
      final url = latestApkUrl.value.trim();
      if (latest.isEmpty || url.isEmpty) return;
      if (_compareVersions(latest, kAppVersion) > 0 && context.mounted) {
        _shown = true;
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.system_update, color: kPrimary),
                SizedBox(width: 8),
                Text('تحديث جديد متوفر!'),
              ],
            ),
            content: Text(
              'يتوفر إصدار جديد من تطبيق $kStoreName (v$latest) بتحسينات ومميزات إضافية. هل تريد تحميله الآن؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('لاحقًا'),
              ),
              FilledButton.icon(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  final uri = Uri.tryParse(url);
                  if (uri != null) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.download),
                label: const Text('تحديث الآن'),
              ),
            ],
          ),
        );
      }
    }

    latestAppVersion.addListener(check);
    latestApkUrl.addListener(check);
    check();
  }
}

// ------------------------------------------------------------
//  2) حاسبة طلبيات المناسبات (أعراس، خطوبة، أعياد)
// ------------------------------------------------------------
class EventCalculatorScreen extends StatefulWidget {
  const EventCalculatorScreen({super.key});

  @override
  State<EventCalculatorScreen> createState() => _EventCalculatorScreenState();
}

class _EventCalculatorScreenState extends State<EventCalculatorScreen> {
  final _guestsCtrl = TextEditingController(text: '100');
  int _piecesPerGuest = 3;
  final Set<int> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    for (final p in products.take(3)) {
      _selectedIds.add(p.id);
    }
  }

  @override
  void dispose() {
    _guestsCtrl.dispose();
    super.dispose();
  }

  int get _guests => int.tryParse(_guestsCtrl.text.trim()) ?? 0;

  @override
  Widget build(BuildContext context) {
    final chosen = products.where((p) => _selectedIds.contains(p.id)).toList();
    final totalPieces = _guests * _piecesPerGuest;
    final perProduct = chosen.isEmpty ? 0 : (totalPieces / chosen.length).ceil();

    int estimatedTotal = 0;
    for (final p in chosen) {
      final isKg = p.unit.contains('كيلو');
      final qty = isKg ? (perProduct / 30).ceil() : perProduct;
      estimatedTotal += p.price * (qty < 1 ? 1 : qty);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('حاسبة طلبيات المناسبات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('عدد المدعوين', style: TextStyle(fontWeight: FontWeight.bold, color: kBrown)),
                const SizedBox(height: 8),
                TextField(
                  controller: _guestsCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'مثال: 100',
                    prefixIcon: const Icon(Icons.groups_outlined),
                    filled: true,
                    fillColor: kCream,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'عدد الحبات لكل ضيف: $_piecesPerGuest حبات',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: kBrown),
                ),
                Slider(
                  value: _piecesPerGuest.toDouble(),
                  min: 1,
                  max: 6,
                  divisions: 5,
                  label: '$_piecesPerGuest',
                  onChanged: (v) => setState(() => _piecesPerGuest = v.round()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text('اختر الأصناف المرغوبة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kBrown)),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                for (final p in products)
                  CheckboxListTile(
                    value: _selectedIds.contains(p.id),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selectedIds.add(p.id);
                      } else {
                        _selectedIds.remove(p.id);
                      }
                    }),
                    title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${dzd(p.price)} · ${p.unit}'),
                    secondary: Text(p.emoji, style: const TextStyle(fontSize: 24)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kPrimarySoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('التقدير المقترح', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kPrimary)),
                const SizedBox(height: 8),
                Text('إجمالي الحبات المطلوبة: $totalPieces حبة', style: const TextStyle(fontWeight: FontWeight.w600)),
                if (chosen.isNotEmpty)
                  Text('المقترح من كل صنف: ~$perProduct حبة (تقريبًا)'),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('السعر التقديري:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    Text(
                      dzd(estimatedTotal),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: kPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: kWhatsApp,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: chosen.isEmpty || _guests <= 0
                      ? null
                      : () {
                          final names = chosen.map((p) => p.name).join('، ');
                          final msg = 'السلام عليكم، أود الاستفسار عن طلبية مناسبة:\n'
                              '- عدد الضيوف: $_guests\n'
                              '- عدد الحبات لكل ضيف: $_piecesPerGuest (المجموع: $totalPieces حبة)\n'
                              '- الأصناف المختارة: $names\n'
                              '- السعر التقديري في التطبيق: ${dzd(estimatedTotal)}';
                          openWhatsApp(ScaffoldMessenger.of(context), msg);
                        },
                  icon: const Icon(Icons.chat),
                  label: const Text('اطلب عرض السعر عبر واتساب'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------
//  3) تشكيلة العلبة الخاصة (Box Mix)
// ------------------------------------------------------------
class BoxMixScreen extends StatefulWidget {
  const BoxMixScreen({super.key});

  @override
  State<BoxMixScreen> createState() => _BoxMixScreenState();
}

class _BoxMixScreenState extends State<BoxMixScreen> {
  final Map<int, int> _mix = {};

  int get _totalItems => _mix.values.fold<int>(0, (a, b) => a + b);

  int get _totalPrice {
    var sum = 0;
    for (final e in _mix.entries) {
      final p = products.where((x) => x.id == e.key).firstOrNull;
      if (p != null) sum += p.price * e.value;
    }
    return sum;
  }

  void _addAllToCart() {
    for (final e in _mix.entries) {
      final p = products.where((x) => x.id == e.key).firstOrNull;
      if (p != null && e.value > 0) cart.add(p, e.value);
    }
    Navigator.of(context).pop();
    tabIndex.value = 2;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تمت إضافة تشكيلتك الخاصة إلى السلة!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final available = products.where((p) => p.inStock).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('كوّن علبتك الخاصة')),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        itemCount: available.length,
        itemBuilder: (_, i) {
          final p = available[i];
          final q = _mix[p.id] ?? 0;
          return Card(
            elevation: 0,
            color: Colors.white,
            margin: const EdgeInsets.symmetric(vertical: 4),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              leading: Text(p.emoji, style: const TextStyle(fontSize: 28)),
              title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${dzd(p.price)} · ${p.unit}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.outlined(
                    visualDensity: VisualDensity.compact,
                    onPressed: q == 0 ? null : () => setState(() => _mix[p.id] = q - 1),
                    icon: const Icon(Icons.remove, size: 18),
                  ),
                  SizedBox(
                    width: 28,
                    child: Text('$q', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  IconButton.outlined(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _mix[p.id] = q + 1),
                    icon: const Icon(Icons.add, size: 18),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Color(0x18000000), blurRadius: 10, offset: Offset(0, -2))],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(formatCartCount(_totalItems), style: const TextStyle(color: kMuted, fontSize: 12)),
                    Text(
                      dzd(_totalPrice),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: kPrimary),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: _totalItems == 0 ? null : _addAllToCart,
                icon: const Icon(Icons.shopping_cart_checkout),
                label: const Text('أضف العلبة للسلة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------
//  4) مساعد اختيار الحلويات حسب الميزانية
// ------------------------------------------------------------
class SweetAssistantScreen extends StatefulWidget {
  const SweetAssistantScreen({super.key});

  @override
  State<SweetAssistantScreen> createState() => _SweetAssistantScreenState();
}

class _SweetAssistantScreenState extends State<SweetAssistantScreen> {
  final _budgetCtrl = TextEditingController(text: '3000');
  List<CartLine> _suggestion = [];

  @override
  void initState() {
    super.initState();
    _generate();
  }

  @override
  void dispose() {
    _budgetCtrl.dispose();
    super.dispose();
  }

  void _generate() {
    final budget = int.tryParse(_budgetCtrl.text.trim()) ?? 0;
    if (budget <= 0) {
      setState(() => _suggestion = []);
      return;
    }
    final pool = products.where((p) => p.inStock && p.price <= budget).toList()
      ..sort((a, b) => a.price.compareTo(b.price));

    final map = <int, int>{};
    var remaining = budget;
    var safety = 0;
    while (pool.isNotEmpty && safety < 100) {
      safety++;
      var addedAny = false;
      for (final p in pool) {
        if (p.price <= remaining) {
          map[p.id] = (map[p.id] ?? 0) + 1;
          remaining -= p.price;
          addedAny = true;
        }
      }
      if (!addedAny) break;
    }

    final result = <CartLine>[];
    for (final e in map.entries) {
      final p = pool.firstWhere((x) => x.id == e.key);
      result.add(CartLine(p, e.value));
    }
    setState(() => _suggestion = result);
  }

  @override
  Widget build(BuildContext context) {
    final total = _suggestion.fold<int>(0, (s, l) => s + l.total);
    return Scaffold(
      appBar: AppBar(title: const Text('مساعد اختيار الحلويات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('أدخل ميزانيتك وسنقترح عليك تشكيلة جاهزة:', style: TextStyle(fontWeight: FontWeight.bold, color: kBrown)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _budgetCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(
                          hintText: 'مثال: 3500',
                          suffixText: 'د.ج',
                          filled: true,
                          fillColor: kCream,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _generate,
                      child: const Text('اقترح لي'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_suggestion.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('أدخل ميزانية مناسبة لعرض الاقتراحات', style: TextStyle(color: kMuted)),
              ),
            )
          else ...[
            const Text('التشكيلة المقترحة لك:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kBrown)),
            const SizedBox(height: 8),
            for (final l in _suggestion)
              Card(
                elevation: 0,
                color: Colors.white,
                margin: const EdgeInsets.symmetric(vertical: 4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                child: ListTile(
                  leading: Text(l.product.emoji, style: const TextStyle(fontSize: 26)),
                  title: Text('${l.product.name} × ${l.qty}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  trailing: Text(dzd(l.total), style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary)),
                ),
              ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: kPrimarySoft, borderRadius: BorderRadius.circular(16)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('المجموع المقترح:', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(dzd(total), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: kPrimary)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () {
                for (final l in _suggestion) {
                  cart.add(l.product, l.qty);
                }
                Navigator.of(context).pop();
                tabIndex.value = 2;
              },
              icon: const Icon(Icons.add_shopping_cart),
              label: const Text('إضافة التشكيلة كاملة للسلة'),
            ),
          ],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------
//  5) تصدير تقرير المبيعات CSV ونسخه للحافظة
// ------------------------------------------------------------
Future<void> exportOrdersCsv(BuildContext context, List<Map<String, dynamic>> rows) async {
  final buf = StringBuffer();
  buf.writeln('code,customer_name,phone,status,total,created_at');
  for (final r in rows) {
    final name = '${r['customer_name'] ?? ''}'.replaceAll(',', ' ');
    buf.writeln(
      '${r['code'] ?? ''},$name,${r['phone'] ?? ''},${r['status'] ?? ''},${r['total'] ?? 0},${r['created_at'] ?? ''}',
    );
  }
  await Clipboard.setData(ClipboardData(text: buf.toString()));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ تقرير المبيعات (CSV) للحافظة! يمكنك لصقه في Excel.')),
    );
  }
}
