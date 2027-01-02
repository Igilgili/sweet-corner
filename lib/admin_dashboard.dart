import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin.dart';
import 'admin_chat.dart';
import 'extras.dart';
import 'main.dart';
import 'pro_tools.dart';
import 'business.dart';
import 'zones.dart';
import 'presence.dart';
import 'dessert_calculator.dart';
import 'purchases_page.dart';
import 'push.dart';
import 'support_chat.dart';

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

int _total(Map<String, dynamic> r) => num.tryParse('${r['total'] ?? 0}')?.toInt() ?? 0;

Map<String, int> _itemQty(Iterable<Map<String, dynamic>> rows) {
  final qty = <String, int>{};
  for (final r in rows) {
    for (final it in (r['items'] as List?) ?? const []) {
      final name = '${(it as Map)['name']}';
      qty[name] = (qty[name] ?? 0) + (num.tryParse('${it['qty'] ?? 0}')?.toInt() ?? 0);
    }
  }
  return qty;
}

Future<void> _copy(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) _toast(context, 'تم النسخ');
}

Future<void> exportOrdersCsv(BuildContext context, List<Map<String, dynamic>> rows) {
  String cell(Object? v) {
    var t = '${v ?? ''}';
    if (t.startsWith(RegExp(r'[=+\-@]'))) t = "'$t";
    return '"${t.replaceAll('"', '""')}"';
  }

  final lines = [
    'code,name,phone,total,status,needed_date,created_at',
    for (final r in rows)
      [r['code'], r['customer_name'], r['phone'], r['total'], r['status'], r['needed_date'], r['created_at']]
          .map(cell)
          .join(','),
  ];
  return _copy(context, lines.join('\n'));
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
    final total = _total(r);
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
  List<Map<String, dynamic>> _urgent = [];
  bool _loading = true;
  int _lastNew = -1;
  int _support = 0;
  int _low = 0;
  int _onlineNow = 0;
  Timer? _timer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    AdminChatNotifier.startListening(pushMessengerKey);
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    AdminChatNotifier.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    onlineCount().then((n) {
      if (mounted) setState(() => _onlineNow = n);
    }).catchError((_) {});
    lowMaterialsCount().then((n) {
      if (mounted) setState(() => _low = n);
    }).catchError((_) {});
    supportUnread().then((n) {
      if (!mounted) return;
      if (n > _support) {
        _alertNewOrder();
        _toast(context, '💬 لديك رسالة من زبون');
      }
      setState(() => _support = n);
    }).catchError((_) {});
    try {
      final rows = await db
          .from('orders')
          .select()
          .order('created_at', ascending: false)
          .limit(500);
      final all = List<Map<String, dynamic>>.from(rows);
      final s = _compute(all);
      if (!mounted) return;
      _urgent = all
          .where((r) => [0, 1, 2, 3].any((d) => _dueIn(r, d)))
          .toList()
        ..sort((a, b) => '${a['needed_date']}'.compareTo('${b['needed_date']}'));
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
    } finally {
      _busy = false;
    }
  }

  Future<void> _editSetting(String key, String current, {bool number = false}) async {
    var text = current;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(number ? 'مهلة التحضير' : 'رسالة الترحيب'),
        content: TextFormField(
          initialValue: current,
          keyboardType: number ? TextInputType.number : TextInputType.text,
          onChanged: (v) => text = v,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
    if (result == null) return;
    final value = number ? '${(int.tryParse(result) ?? 1).clamp(1, 30)}' : result;
    try {
      await db.from('settings').upsert({'key': key, 'value': value});
      if (number) {
        prepDays.value = int.parse(value);
      } else {
        welcomeMessage.value = value;
      }
      if (mounted) _toast(context, 'تم الحفظ');
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ');
    }
  }

  Future<void> _editCapacity() async {
    var text = '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سعة اليوم الواحد'),
        content: TextField(
          keyboardType: TextInputType.number,
          onChanged: (v) => text = v.trim(),
          decoration: const InputDecoration(hintText: 'مثال: 4'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(text), child: const Text('حفظ')),
        ],
      ),
    );
    final value = int.tryParse(result ?? '');
    if (value == null || value < 0) return;
    try {
      await db.from('settings').upsert({'key': 'daily_capacity', 'value': '$value'});
      if (mounted) _toast(context, 'تم الحفظ');
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ');
    }
  }

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الخروج؟'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('خروج')),
        ],
      ),
    );
    if (ok == true) widget.onLogout();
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
            onPressed: _confirmLogout,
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
            if (_urgent.isNotEmpty)
              Card(
                color: const Color(0xFFFFF3E0),
                elevation: 0,
                child: Column(
                  children: [
                    const ListTile(
                      title: Text('🔥 المهام المستعجلة',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    for (final r in _urgent)
                      ListTile(
                        dense: true,
                        title: Text('${r['customer_name']} — ${dzd(_total(r))}'),
                        subtitle: Text('${r['needed_date']}'),
                        trailing: Text(
                          const ['اليوم', 'غدًا', 'بعد يومين', 'بعد 3 أيام']
                              [[0, 1, 2, 3].firstWhere((d) => _dueIn(r, d), orElse: () => 0)],
                          style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary),
                        ),
                        onTap: () async {
                          await Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => OrderDetailScreen(row: r)));
                          _load();
                        },
                      ),
                  ],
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
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Text('الطلبات',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: kPrimary)),
            ),
            _tile(
              Icons.receipt_long_outlined,
              'الطلبات',
              'تتحدث تلقائيًا مع تنبيه عند وصول طلب جديد',
              () => const LiveOrdersScreen(),
              badge: s?.newCount ?? 0,
            ),
            _tile(
              Icons.soup_kitchen_outlined,
              'قائمة التحضير',
              'الكميات المطلوبة لليوم وغدًا',
              () => const _OrdersLoader(prep: true),
            ),
            _tile(
              Icons.event_note,
              'أجندة الإنتاج',
              'المواعيد والعربون والملاحظات',
              () => const AdminAgendaScreen(),
            ),
            _tile(
              Icons.delivery_dining_outlined,
              'التوصيل',
              'رسوم حسب الولاية والبلدية · الافتراضي: ${dzd(deliveryFee.value)}',
              () => const AdminZonesScreen(),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Text('التواصل',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: kPrimary)),
            ),
            _tile(
              Icons.wifi_tethering,
              'المتصلون والحظر',
              'المتصلون الآن: $_onlineNow',
              () => const AdminPresenceScreen(),
            ),
            _tile(
              Icons.support_agent,
              'رسائل الزبائن',
              'الرد على استفسارات الزبائن',
              () => const SupportInboxScreen(),
              badge: _support,
            ),
            ValueListenableBuilder<int>(
              valueListenable: AdminChatNotifier.unreadCount,
              builder: (context, unread, _) => _tile(
                Icons.forum_outlined,
                'دردشة المدراء',
                'رسائل وصور وملفات بين المدراء',
                () => const AdminChatScreen(),
                badge: unread,
              ),
            ),
            _tile(
              Icons.reviews_outlined,
              'التقييمات والتعليقات',
              'مراجعة آراء الزبائن وإخفاء أو حذف أي تعليق',
              () => const AdminReviewsScreen(),
            ),
            _tile(
              Icons.people_outline,
              'الزبائن',
              'السجل والأوفياء والتواصل',
              () => const AdminCustomersScreen(),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Text('المتجر',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: kPrimary)),
            ),
            _tile(
              Icons.cake_outlined,
              'المنتجات',
              'إضافة وتعديل وحذف وإخفاء المنتجات والصور',
              () => const AdminProductsScreen(),
            ),
            _tile(
              Icons.category_outlined,
              'الأقسام',
              'إضافة الأقسام وتعديلها وترتيبها وإخفاؤها',
              () => const AdminCategoriesScreen(),
            ),
            _tile(
              Icons.inventory_outlined,
              'المخزون',
              'تعديل الكميات والتوفر',
              () => const AdminStockScreen(),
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
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Text('المالية والإنتاج',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: kPrimary)),
            ),
            _tile(
              Icons.savings_outlined,
              'الأرباح الحقيقية',
              'المبيعات ناقص المشتريات والمصاريف',
              () => const ProfitScreen(),
            ),
            _tile(
              Icons.bar_chart,
              'تقرير المبيعات',
              'اليوم والشهر والأكثر طلبًا',
              () => const _OrdersLoader(prep: false),
            ),
            _tile(
              Icons.insights,
              'مركز التحليلات',
              'المبيعات والذروة والمقارنة الشهرية',
              () => const AdminAnalyticsScreen(),
            ),
            _tile(
              Icons.receipt_long,
              'المشتريات والفواتير',
              'تصوير الفواتير ومتابعة الأسعار',
              () => const PurchasesPage(geminiApiKey: ''),
            ),
            _tile(
              Icons.science_outlined,
              'المواد والوصفات',
              'مخزون المواد وتكلفة كل منتج',
              () => const MaterialsScreen(),
              badge: _low,
            ),
            _tile(
              Icons.calculate_outlined,
              'حاسبة لمياء',
              'حساب المقادير، التكلفة، سعر البيع والوصفات المحفوظة',
              () => const DessertCalculatorScreen(),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Text('الإعدادات',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: kPrimary)),
            ),
            Card(
              elevation: 0,
              color: Colors.white,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.timer_outlined, color: kPrimary),
                    title: const Text('مهلة التحضير (بالأيام)'),
                    onTap: () => _editSetting('prep_days', '${prepDays.value}', number: true),
                  ),
                  ListTile(
                    leading: const Icon(Icons.event_busy_outlined, color: kPrimary),
                    title: const Text('أقصى عدد طلبات في اليوم (0 = بلا حد)'),
                    onTap: _editCapacity,
                  ),
                  ListTile(
                    leading: const Icon(Icons.waving_hand_outlined, color: kPrimary),
                    title: const Text('رسالة الترحيب'),
                    onTap: () => _editSetting('welcome_message', welcomeMessage.value),
                  ),
                ],
              ),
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

  static const _next = {'new': 'preparing', 'preparing': 'ready', 'ready': 'delivered'};

  Future<void> _advance(Map<String, dynamic> r) async {
    final status = _next['${r['status'] ?? 'new'}'];
    if (status == null) return;
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('نقل الطلب إلى "${_labels[status]}"؟'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('تراجع')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false), child: const Text('بدون رسالة')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true), child: const Text('مع واتساب')),
        ],
      ),
    );
    if (send == null) return;
    try {
      await db.from('orders').update({'status': status}).eq('id', r['id']);
      if (send) {
        var phone = '${r['phone']}'.replaceAll(RegExp(r'[^0-9]'), '');
        if (phone.startsWith('00')) phone = phone.substring(2);
        if (phone.startsWith('0')) phone = '213${phone.substring(1)}';
        final text = 'مرحبًا ${r['customer_name']}، طلبك ${r['code']} أصبح: ${_labels[status]}. '
            'شكرًا لاختيارك $kStoreName';
        await launchUrl(Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(text)}'),
            mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      if (mounted) _toast(context, 'تعذّرت العملية. تحقق من الاتصال.');
    }
    await _load(silent: true);
  }

  Future<void> _call(Map<String, dynamic> r) async {
    final phone = '${r['phone'] ?? ''}'.replaceAll(RegExp(r'[^0-9+]'), '');
    try {
      final ok = await launchUrl(Uri.parse('tel:$phone'));
      if (!ok && mounted) _toast(context, 'تعذّر فتح الاتصال');
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر فتح الاتصال');
    }
  }

  Future<void> _deposit(Map<String, dynamic> r) async {
    var value = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تسبيق ${r['customer_name']} (دج)'),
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
    final amount = int.tryParse(value);
    if (ok != true || amount == null || amount < 0 || amount > _total(r)) return;
    try {
      await db.from('orders').update({'deposit_paid': amount}).eq('id', r['id']);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّرت العملية. تحقق من الاتصال.');
    }
    await _load(silent: true);
  }

  Future<void> _cancel(Map<String, dynamic> r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('إلغاء طلب ${r['customer_name']}؟'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('إلغاء الطلب')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db.from('orders').update({'status': 'cancelled'}).eq('id', r['id']);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّرت العملية. تحقق من الاتصال.');
    }
    await _load(silent: true);
  }

  int _count(String status) => _rows.where((r) => r['status'] == status).length;

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final list = _rows.where((r) {
      if (_filter == 'today' || _filter == 'tomorrow') {
        if (!_dueIn(r, _filter == 'today' ? 0 : 1)) return false;
      } else if (_filter != 'all' && r['status'] != _filter) {
        return false;
      }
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
            tooltip: 'نسخ الطلبات (CSV)',
            icon: const Icon(Icons.copy_all_outlined),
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
                for (final d in const [('today', 'استلام اليوم', 0), ('tomorrow', 'استلام غدًا', 1)])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text('${d.$2} (${_rows.where((r) => _dueIn(r, d.$3)).length})'),
                      selected: _filter == d.$1,
                      onSelected: (_) => setState(() => _filter = d.$1),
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
                                              dzd(_total(r)),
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
                                        Wrap(
                                          children: [
                                            if (_next[status] != null)
                                              TextButton.icon(
                                                onPressed: () => _advance(r),
                                                icon: const Icon(Icons.arrow_circle_left_outlined),
                                                label: Text('نقل إلى: ${_labels[_next[status]]}'),
                                              ),
                                            TextButton.icon(
                                              onPressed: () => _call(r),
                                              icon: const Icon(Icons.call_outlined),
                                              label: const Text('اتصال'),
                                            ),
                                            TextButton.icon(
                                              onPressed: () => _deposit(r),
                                              icon: const Icon(Icons.payments_outlined),
                                              label: Text('التسبيق: ${r['deposit_paid'] ?? 0}'),
                                            ),
                                            if (_next[status] != null)
                                              TextButton.icon(
                                                onPressed: () => _cancel(r),
                                                icon: const Icon(Icons.close),
                                                label: const Text('إلغاء'),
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


bool _dueIn(Map<String, dynamic> r, int days) {
  final d = DateTime.tryParse('${r['needed_date'] ?? ''}');
  if (d == null || r['status'] == 'delivered' || r['status'] == 'cancelled') return false;
  final now = DateTime.now();
  final t = DateTime(now.year, now.month, now.day + days);
  return d.year == t.year && d.month == t.month && d.day == t.day;
}

/// يحمّل الطلبات ثم يعرض تقرير المبيعات أو قائمة التحضير
class _OrdersLoader extends StatefulWidget {
  final bool prep;
  const _OrdersLoader({required this.prep});

  @override
  State<_OrdersLoader> createState() => _OrdersLoaderState();
}

class _OrdersLoaderState extends State<_OrdersLoader> {
  late final Future<List<Map<String, dynamic>>> _future = () async {
    final data =
        await db.from('orders').select().order('created_at', ascending: false).limit(1000);
    return List<Map<String, dynamic>>.from(data);
  }();

  Widget _day(String title, List<Map<String, dynamic>> rows, int days) {
    final qty = _itemQty(rows.where((r) => _dueIn(r, days)));
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Column(
        children: [
          ListTile(
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            trailing: IconButton(
              tooltip: 'نسخ القائمة',
              icon: const Icon(Icons.copy),
              onPressed: qty.isEmpty
                  ? null
                  : () => _copy(context,
                      '$title:\n${qty.entries.map((e) => '${e.key} × ${e.value}').join('\n')}'),
            ),
          ),
          if (qty.isEmpty) const ListTile(dense: true, title: Text('لا توجد طلبات')),
          for (final e in qty.entries)
            ListTile(dense: true, title: Text(e.key), trailing: Text('× ${e.value}')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        final rows = snap.data;
        if (rows == null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: snap.hasError
                  ? const Text('تعذّر تحميل الطلبات')
                  : const CircularProgressIndicator(),
            ),
          );
        }
        if (!widget.prep) return SalesReportScreen(orders: rows);
        return Scaffold(
          appBar: AppBar(title: const Text('قائمة التحضير')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [_day('اليوم', rows, 0), _day('غدًا', rows, 1)],
          ),
        );
      },
    );
  }
}

/// تقرير المبيعات (الطلبات الملغاة لا تُحتسب)
class SalesReportScreen extends StatelessWidget {
  final List<Map<String, dynamic>> rows;
  const SalesReportScreen({super.key, required List<Map<String, dynamic>> orders}) : rows = orders;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // الطلبات خلال آخر [days] يومًا
    List<Map<String, dynamic>> within(int days) => rows.where((r) {
          final d = DateTime.tryParse('${r['created_at'] ?? ''}')?.toLocal();
          if (d == null || r['status'] == 'cancelled') return false;
          final age = today.difference(DateTime(d.year, d.month, d.day)).inDays;
          return age >= 0 && age < days;
        }).toList();

    Widget period(String title, int days) {
      final list = within(days);
      final sum = list.fold<int>(0, (a, r) => a + _total(r));
      final average = list.isEmpty ? 0 : sum ~/ list.length;
      return Card(
        elevation: 0,
        color: Colors.white,
        child: ListTile(
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('عدد الطلبات: ${list.length} · متوسط الطلب: ${dzd(average)}'),
          trailing: Text(dzd(sum),
              style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary)),
        ),
      );
    }

    final top = _itemQty(within(30)).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(title: const Text('تقرير المبيعات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          period('اليوم', 1),
          period('آخر 7 أيام', 7),
          period('آخر 30 يومًا', 30),
          Card(
            elevation: 0,
            color: Colors.white,
            child: Column(
              children: [
                const ListTile(
                  title: Text('الأكثر طلبًا (30 يومًا)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                if (top.isEmpty) const ListTile(dense: true, title: Text('لا توجد بيانات')),
                for (final e in top.take(10))
                  ListTile(dense: true, title: Text(e.key), trailing: Text('× ${e.value}')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
