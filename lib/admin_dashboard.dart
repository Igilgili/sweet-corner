import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'admin.dart';
import 'baker_calculator.dart';
import 'extras.dart';
import 'main.dart';

// ============================================================
//  لوحة الإدارة المطوّرة:
//  - إحصائيات المبيعات (اليوم، 7 أيام، الأكثر طلبًا، رسم بياني)
//  - صفحة طلبات تتحدث تلقائيًا مع تنبيه عند وصول طلب جديد + بحث
// ============================================================

const Map<String, String> _labels = {
  'new': 'جديد',
  'preparing': 'قيد التحضير',
  'ready': 'جاهز',
  'delivered': 'تم التسليم',
  'cancelled': 'ملغى',
};

const Map<String, Color> _colors = {
  'new': Color(0xFFE65100),
  'preparing': Color(0xFF1565C0),
  'ready': Color(0xFF6A1B9A),
  'delivered': Color(0xFF2E7D32),
  'cancelled': Color(0xFF757575),
};

String _two(int n) => n.toString().padLeft(2, '0');

String _fmt(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  return '\u200E${d.year}/${_two(d.month)}/${_two(d.day)}\u200E  \u200E${_two(d.hour)}:${_two(d.minute)}\u200E';
}

void _toast(BuildContext context, String message) {
  final m = ScaffoldMessenger.of(context);
  m.clearSnackBars();
  m.showSnackBar(SnackBar(content: Text(message)));
}

void _alertNewOrder() {
  try {
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.heavyImpact();
  } catch (_) {}
}

// ---------- حساب الإحصائيات ----------
class _Stats {
  int newCount = 0;
  int todayOrders = 0;
  int todayRevenue = 0;
  int weekRevenue = 0;
  int monthOrders = 0;
  final List<int> last7 = List<int>.filled(7, 0); // عدد الطلبات يوميًا، الأقدم أولًا
  List<MapEntry<String, int>> top = [];
}

_Stats _compute(List<Map<String, dynamic>> rows) {
  final s = _Stats();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final qty = <String, int>{};
  for (final r in rows) {
    final status = '${r['status'] ?? 'new'}';
    if (status == 'new') s.newCount++;
    if (status == 'cancelled') continue;
    final created = DateTime.tryParse('${r['created_at'] ?? ''}')?.toLocal();
    if (created == null) continue;
    final day = DateTime(created.year, created.month, created.day);
    final age = today.difference(day).inDays;
    if (age < 0) continue;
    final total = ((r['total'] ?? 0) as num).toInt();
    if (age == 0) {
      s.todayOrders++;
      s.todayRevenue += total;
    }
    if (age < 7) {
      s.weekRevenue += total;
      s.last7[6 - age]++;
    }
    if (age < 30) {
      s.monthOrders++;
      final items = (r['items'] as List?) ?? const [];
      for (final it in items) {
        final m = Map<String, dynamic>.from(it as Map);
        final name = '${m['name']}';
        qty[name] = (qty[name] ?? 0) + ((m['qty'] ?? 0) as num).toInt();
      }
    }
  }
  final sorted = qty.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  s.top = sorted.take(3).toList();
  return s;
}

// ============================================================
//  الصفحة الرئيسية للإدارة (بديلة عن AdminHome)
// ============================================================
class AdminDashboardHome extends StatefulWidget {
  final VoidCallback onLogout;
  const AdminDashboardHome({super.key, required this.onLogout});

  @override
  State<AdminDashboardHome> createState() => _AdminDashboardHomeState();
}

class _AdminDashboardHomeState extends State<AdminDashboardHome> {
  _Stats? _s;
  bool _loading = true;
  int _lastNew = -1;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await db
          .from('orders')
          .select('status,total,created_at,items')
          .order('created_at', ascending: false)
          .limit(500);
      final s = _compute(List<Map<String, dynamic>>.from(rows));
      if (!mounted) return;
      if (_lastNew >= 0 && s.newCount > _lastNew) {
        _alertNewOrder();
        _toast(context, '🔔 وصل طلب جديد');
      }
      _lastNew = s.newCount;
      setState(() {
        _s = s;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _stat(String title, String value, IconData icon, {Color? color}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color ?? kPrimary),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: kBrown,
                ),
              ),
            ),
            Text(title, style: const TextStyle(fontSize: 12, color: kMuted)),
          ],
        ),
      ),
    );
  }

  Widget _card(String title, Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: kBrown)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _chart(List<int> v) {
    const names = ['اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
    final maxV = v.fold<int>(1, (a, b) => b > a ? b : a);
    final now = DateTime.now();
    return SizedBox(
      height: 116,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${v[i]}',
                    style: const TextStyle(fontSize: 11, color: kMuted),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    width: 18,
                    height: 6 + 66 * v[i] / maxV,
                    decoration: BoxDecoration(
                      color: i == 6 ? kPrimary : kPrimarySoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    names[now.subtract(Duration(days: 6 - i)).weekday - 1],
                    style: const TextStyle(fontSize: 10, color: kMuted),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _tile(
    IconData icon,
    String title,
    String subtitle,
    Widget Function() page, {
    int badge = 0,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ListTile(
        contentPadding: const EdgeInsets.all(14),
        leading: CircleAvatar(
          backgroundColor: kPrimarySoft,
          child: Icon(icon, color: kPrimary),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: badge > 0
            ? Badge(label: Text('$badge'), child: const Icon(Icons.chevron_left))
            : const Icon(Icons.chevron_left),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page()));
          _load();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة الإدارة'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
          IconButton(
            tooltip: 'تسجيل الخروج',
            icon: const Icon(Icons.logout),
            onPressed: widget.onLogout,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: storeIsOpen,
              builder: (context, isOpen, _) => Card(
                elevation: 0,
                color: isOpen ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: SwitchListTile(
                  title: Text(
                    isOpen ? 'المحل يستقبل الطلبات' : 'استقبال الطلبات متوقف مؤقتًا',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isOpen ? const Color(0xFF2E7D32) : Colors.red,
                    ),
                  ),
                  subtitle: Text(
                    isOpen
                        ? 'اضغط للإيقاف المؤقت عند الانشغال أو انتهاء الكمية'
                        : 'يظهر تنبيه للزبائن بعدم استقبال الطلبات حاليًا',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: isOpen,
                  onChanged: (v) async {
                    try {
                      await db.from('settings').upsert({
                        'key': 'is_store_open',
                        'value': v ? 'true' : 'false',
                      });
                      storeIsOpen.value = v;
                      if (mounted) _toast(context, v ? 'تم فتح استقبال الطلبات' : 'تم إيقاف استقبال الطلبات مؤقتًا');
                    } catch (_) {
                      if (mounted) _toast(context, 'تعذّر تحديث حالة المحل');
                    }
                  },
                ),
              ),
            ),
            if (s == null && _loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (s == null && !_loading)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'تعذّر تحميل الإحصائيات. اسحب للأسفل للمحاولة مجددًا.',
                  style: TextStyle(color: kMuted),
                ),
              ),
            if (s != null) ...[
              Row(
                children: [
                  _stat('طلبات جديدة', '${s.newCount}', Icons.notifications_active_outlined,
                      color: const Color(0xFFE65100)),
                  const SizedBox(width: 10),
                  _stat('طلبات اليوم', '${s.todayOrders}', Icons.today_outlined),
                  const SizedBox(width: 10),
                  _stat('مبيعات اليوم', dzd(s.todayRevenue), Icons.payments_outlined,
                      color: const Color(0xFF2E7D32)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _stat('مبيعات 7 أيام', dzd(s.weekRevenue), Icons.trending_up,
                      color: const Color(0xFF1565C0)),
                  const SizedBox(width: 10),
                  _stat('طلبات 30 يومًا', '${s.monthOrders}', Icons.calendar_month_outlined),
                ],
              ),
              const SizedBox(height: 12),
              _card('الطلبات في آخر 7 أيام', _chart(s.last7)),
              if (s.top.isNotEmpty) ...[
                const SizedBox(height: 12),
                _card(
                  'الأكثر طلبًا (30 يومًا)',
                  Column(
                    children: [
                      for (var i = 0; i < s.top.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Text(
                                ['🥇', '🥈', '🥉'][i],
                                style: const TextStyle(fontSize: 18),
                              ),
                              const SizedBox(width: 8),
                              Expanded(child: Text(s.top[i].key)),
                              Text(
                                '\u200E${s.top[i].value}\u200E',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: kPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
            ],
            _tile(
              Icons.cake_outlined,
              'المنتجات',
              'إضافة وتعديل وحذف وإخفاء المنتجات والصور',
              () => const AdminProductsScreen(),
            ),
            _tile(
              Icons.receipt_long_outlined,
              'الطلبات',
              'تتحدث تلقائيًا مع تنبيه عند وصول طلب جديد',
              () => const LiveOrdersScreen(),
              badge: s?.newCount ?? 0,
            ),
            _tile(
              Icons.reviews_outlined,
              'التقييمات والتعليقات',
              'مراجعة آراء الزبائن وإخفاء أو حذف أي تعليق',
              () => const AdminReviewsScreen(),
            ),
            _tile(
              Icons.category_outlined,
              'الأقسام',
              'إضافة الأقسام وتعديلها وترتيبها وإخفاؤها',
              () => const AdminCategoriesScreen(),
            ),
            _tile(
              Icons.local_offer_outlined,
              'الخصومات',
              'أكواد الخصم والعروض والتخفيضات',
              () => const AdminDiscountsScreen(),
            ),
            _tile(
              Icons.campaign_outlined,
              'البانرات والعروض الموسمية',
              'ما يظهر أعلى الصفحة الرئيسية، مع جدولة البداية والنهاية',
              () => const AdminBannersScreen(),
            ),
            _tile(
              Icons.calculate_outlined,
              'حاسبة الحلواني',
              'حساب المقادير، التكلفة، سعر البيع والوصفات المحفوظة',
              () => const BakerCalculatorScreen(),
            ),
            _tile(
              Icons.delivery_dining_outlined,
              'التوصيل',
              'رسوم حسب الولاية والبلدية · الافتراضي: ${dzd(deliveryFee.value)}',
              () => const AdminDeliveryScreen(),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  الطلبات: تحديث تلقائي كل 15 ثانية + تنبيه + بحث
// ============================================================
class LiveOrdersScreen extends StatefulWidget {
  const LiveOrdersScreen({super.key});

  @override
  State<LiveOrdersScreen> createState() => _LiveOrdersScreenState();
}

class _LiveOrdersScreenState extends State<LiveOrdersScreen> {
  List<Map<String, dynamic>> _rows = [];
  Set<dynamic> _seen = {};
  bool _loading = true;
  bool _first = true;
  String _filter = 'all';
  String _query = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final data = await db
          .from('orders')
          .select()
          .order('created_at', ascending: false)
          .limit(300);
      final rows = List<Map<String, dynamic>>.from(data);
      final fresh = rows.where((r) => !_seen.contains(r['id'])).toList();
      if (!_first && fresh.isNotEmpty && mounted) {
        _alertNewOrder();
        _toast(
          context,
          fresh.length == 1
              ? '🔔 وصل طلب جديد من ${fresh.first['customer_name']}'
              : '🔔 وصلت ${fresh.length} طلبات جديدة',
        );
      }
      _first = false;
      _seen = rows.map((r) => r['id']).toSet();
      _rows = rows;
    } catch (_) {
      if (!silent && mounted) _toast(context, 'تعذّر تحميل الطلبات');
    }
    if (mounted) setState(() => _loading = false);
  }

  int _count(String status) => _rows.where((r) => r['status'] == status).length;

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final list = _rows.where((r) {
      if (_filter != 'all' && r['status'] != _filter) return false;
      if (q.isEmpty) return true;
      return '${r['customer_name']}'.toLowerCase().contains(q) ||
          '${r['phone']}'.contains(q) ||
          '${r['code']}'.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('الطلبات'),
        actions: [
          IconButton(
            tooltip: 'تصدير CSV',
            icon: const Icon(Icons.download_outlined),
            onPressed: _rows.isEmpty ? null : () => exportOrdersCsv(context, _rows),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: TextField(
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: InputDecoration(
                hintText: 'ابحث بالاسم أو الهاتف أو رقم الطلب...',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text('الكل (${_rows.length})'),
                    selected: _filter == 'all',
                    onSelected: (_) => setState(() => _filter = 'all'),
                  ),
                ),
                for (final e in _labels.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text('${e.value} (${_count(e.key)})'),
                      selected: _filter == e.key,
                      onSelected: (_) => setState(() => _filter = e.key),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: list.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 120),
                              Center(child: Text('لا توجد طلبات')),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                            itemCount: list.length,
                            itemBuilder: (_, i) {
                              final r = list[i];
                              final status = '${r['status'] ?? 'new'}';
                              return Card(
                                elevation: 0,
                                color: Colors.white,
                                surfaceTintColor: Colors.transparent,
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: ListTile(
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${r['customer_name']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _colors[status] ?? Colors.grey,
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          _labels[status] ?? status,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              '\u200E${r['code']}\u200E',
                                              style: const TextStyle(fontSize: 12, color: kMuted),
                                            ),
                                            const Text(' · '),
                                            Text(
                                              dzd((r['total'] as num).toInt()),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: kPrimary,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Row(
                                          children: [
                                            const Icon(Icons.access_time, size: 12, color: kMuted),
                                            const SizedBox(width: 4),
                                            Text(
                                              _fmt(r['created_at'] as String?),
                                              style: const TextStyle(fontSize: 11, color: kMuted),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  isThreeLine: true,
                                  onTap: () async {
                                    await Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => OrderDetailScreen(row: r),
                                      ),
                                    );
                                    _load(silent: true);
                                  },
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
