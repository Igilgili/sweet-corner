import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'invoice.dart';
import 'main.dart';
import 'order_progress.dart';
import 'push.dart';

// ============================================================
//  تتبّع الطلب للزبون: تبويب "طلباتي" + التتبّع برقم الطلب والهاتف
//  التحديث تلقائي: كل 10 ثوانٍ في "طلباتي" وكل 8 ثوانٍ في صفحة الطلب
// ============================================================

const Map<String, String> _labels = {
  'new': 'تم استلام الطلب',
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

String _fmtDate(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  return '\u200E${d.year}/${_two(d.month)}/${_two(d.day)}\u200E  \u200E${_two(d.hour)}:${_two(d.minute)}\u200E';
}

void _toast(BuildContext context, String message) {
  final m = ScaffoldMessenger.of(context);
  m.clearSnackBars();
  m.showSnackBar(SnackBar(content: Text(message)));
}

/// دالة مشتركة لإعادة الطلب بضغطة واحدة
void _reorderItems(BuildContext context, Map<String, dynamic> d) {
  final items = ((d['items'] as List?) ?? const [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
  var added = 0;
  var missing = 0;
  for (final it in items) {
    final name = '${it['name']}';
    final qty = ((it['qty'] ?? 1) as num).toInt();
    Product? match;
    for (final p in products) {
      if (p.name == name) {
        match = p;
        break;
      }
    }
    if (match != null && match.inStock) {
      cart.add(match, qty);
      added++;
    } else {
      missing++;
    }
  }
  final nav = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  if (added == 0) {
    messenger.showSnackBar(
      const SnackBar(content: Text('منتجات هذا الطلب غير متوفرة حاليًا')),
    );
    return;
  }
  nav.popUntil((route) => route.isFirst);
  tabIndex.value = 2;
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        missing == 0
            ? 'تمت إضافة منتجات الطلب إلى السلة'
            : 'أُضيفت $added منتجات، و$missing غير متوفرة حاليًا',
      ),
    ),
  );
}

// ---------- الطلبات المحفوظة على هاتف الزبون ----------
class SavedOrder {
  final String code;
  final String phone;
  const SavedOrder(this.code, this.phone);
}

class MyOrders {
  static const String _key = 'my_orders_v1';

  static Future<List<SavedOrder>> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getStringList(_key) ?? [];
      return raw.map((e) {
        final m = jsonDecode(e) as Map<String, dynamic>;
        return SavedOrder(m['code'] as String, m['phone'] as String);
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> add(String code, String phone) async {
    try {
      final p = await SharedPreferences.getInstance();
      final list = p.getStringList(_key) ?? [];
      list.removeWhere((e) => (jsonDecode(e) as Map)['code'] == code);
      list.insert(0, jsonEncode({'code': code, 'phone': phone}));
      await p.setStringList(_key, list.take(30).toList());
      linkOrder(code, phone);
    } catch (_) {}
  }

  static Future<void> remove(String code) async {
    try {
      final p = await SharedPreferences.getInstance();
      final list = p.getStringList(_key) ?? [];
      list.removeWhere((e) => (jsonDecode(e) as Map)['code'] == code);
      await p.setStringList(_key, list);
    } catch (_) {}
  }
}

/// يعيد null عند تعذّر الاتصال، وإلا خريطة فيها ok (true/false) ورسالة.
Future<Map<String, dynamic>?> trackOrder(String code, String phone) async {
  if (!cloudReady) return null;
  try {
    final r = await db.rpc('track_order', params: {'p_code': code, 'p_phone': phone});
    return Map<String, dynamic>.from(r as Map);
  } catch (_) {
    return null;
  }
}

class _StatusChip extends StatelessWidget {
  final String status;
  const _StatusChip(this.status);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _colors[status] ?? Colors.grey,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _labels[status] ?? status,
        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }
}

// ============================================================
//  تبويب "طلباتي"
// ============================================================
class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  List<SavedOrder> _saved = [];
  final Map<String, Map<String, dynamic>> _data = {};
  bool _loading = true;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    tabIndex.addListener(_onTab);
    _load();
    // تحديث تلقائي كل 10 ثوانٍ عندما يكون تبويب "طلباتي" ظاهرًا
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (tabIndex.value == 3) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    tabIndex.removeListener(_onTab);
    super.dispose();
  }

  void _onTab() {
    if (tabIndex.value == 3) _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    try {
      final saved = await MyOrders.load();
      if (!mounted) return;
      setState(() {
        _saved = saved;
        _loading = false;
      });
      await Future.wait(saved.map((o) async {
        final r = await trackOrder(o.code, o.phone);
        if (r != null && r['ok'] == true) _data[o.code] = r;
      }));
      if (mounted) setState(() {});
    } finally {
      _busy = false;
    }
  }

  Future<void> _open(String code, String phone) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrderTrackScreen(code: code, phone: phone, initial: _data[code]),
      ),
    );
    _load();
  }

  Future<void> _trackByNumber() async {
    final codeCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تتبّع طلب'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codeCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: 'رقم الطلب (مثل SC-123456)'.tr),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: 'رقم الهاتف المستعمل في الطلب'.tr),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('تتبّع'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    final code = codeCtrl.text.trim().toUpperCase();
    final phone = phoneCtrl.text.trim();
    final r = await trackOrder(code, phone);
    if (!mounted) return;
    if (r == null) {
      _toast(context, 'تعذّر الاتصال. تحقق من الإنترنت.');
      return;
    }
    if (r['ok'] != true) {
      _toast(context, (r['message'] ?? 'لم نجد الطلب') as String);
      return;
    }
    await MyOrders.add(code, phone);
    _data[code] = r;
    if (!mounted) return;
    await _open(code, phone);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          FilledButton.tonalIcon(
            onPressed: _trackByNumber,
            icon: const Icon(Icons.search),
            label: const Text('تتبّع طلب برقمه'),
          ),
          const SizedBox(height: 12),
          if (_saved.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'لا توجد طلبات محفوظة على هذا الهاتف.\nبعد إرسال طلب سيظهر هنا، ويمكنك أيضًا تتبّع طلب برقمه.',
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted, height: 1.6),
              ),
            ),
          for (final o in _saved)
            Card(
              elevation: 0,
              color: Colors.white,
              surfaceTintColor: Colors.transparent,
              margin: const EdgeInsets.symmetric(vertical: 4),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: ListTile(
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '\u200E${o.code}\u200E',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (_data[o.code] != null)
                      _StatusChip((_data[o.code]!['status'] ?? 'new') as String),
                  ],
                ),
                subtitle: _data[o.code] == null
                    ? const Text('جارٍ تحديث الحالة...')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${dzd((_data[o.code]!['total'] as num).toInt())}\n${_fmtDate(_data[o.code]!['created_at'] as String?)}',
                          ),
                          OrderProgressBar(
                              status: (_data[o.code]!['status'] ?? 'new') as String, compact: true),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () => _reorderItems(context, _data[o.code]!),
                              icon: const Icon(Icons.replay, size: 16),
                              label: const Text('أعد الطلب', style: TextStyle(fontSize: 12)),
                            ),
                          ),
                        ],
                      ),
                isThreeLine: _data[o.code] != null,
                trailing: const Icon(Icons.chevron_left),
                onTap: () => _open(o.code, o.phone),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
//  صفحة تتبّع طلب واحد
// ============================================================
class OrderTrackScreen extends StatefulWidget {
  final String code;
  final String phone;
  final Map<String, dynamic>? initial;

  const OrderTrackScreen({
    super.key,
    required this.code,
    required this.phone,
    this.initial,
  });

  @override
  State<OrderTrackScreen> createState() => _OrderTrackScreenState();
}

class _OrderTrackScreenState extends State<OrderTrackScreen> {
  Map<String, dynamic>? _d;
  String? _error;
  bool _busy = false;
  bool _invoiceBusy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _d = widget.initial;
    _refresh();
    // تحديث تلقائي كل 8 ثوانٍ، ويتوقف عند تسليم الطلب أو إلغائه
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      final s = _d?['status'];
      if (s == 'delivered' || s == 'cancelled') {
        _timer?.cancel();
        return;
      }
      _refresh(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (_busy) return;
    _busy = true;
    try {
      final r = await trackOrder(widget.code, widget.phone);
      if (!mounted) return;
      setState(() {
        if (r == null) {
          if (!(silent && _d != null)) {
            _error = 'تعذّر الاتصال. سنعيد المحاولة تلقائيًا.';
          }
        } else if (r['ok'] == true) {
          _d = r;
          _error = null;
        } else {
          _error = (r['message'] ?? 'لم نجد الطلب') as String;
        }
      });
    } finally {
      _busy = false;
    }
  }

  Map<String, dynamic> _invoiceData(Map<String, dynamic> d) => {
        'code': widget.code,
        'phone': widget.phone,
        'customer_name': d['customer_name'] ?? 'عزيزي الزبون',
        'items': d['items'] ?? const [],
        'subtotal': d['subtotal'] ?? 0,
        'discount_amount': d['discount'] ?? 0,
        'discount_code': d['discount_code'] ?? '',
        'delivery_fee': d['delivery_fee'] ?? 0,
        'total': d['total'] ?? 0,
        'deposit': d['deposit'] ?? 0,
        'delivery_method': d['delivery_method'] ?? 'pickup',
        'address': d['address'] ?? '',
        'notes': d['notes'] ?? '',
        'created_at': d['created_at'],
      };

  Future<void> _shareInvoice(Map<String, dynamic> d) async {
    if (_invoiceBusy) return;
    setState(() => _invoiceBusy = true);
    try {
      await shareInvoice(_invoiceData(d));
    } catch (_) {
      if (mounted) {
        _toast(context, 'تعذّر إنشاء الفاتورة. تحقق من الاتصال بالإنترنت.');
      }
    }
    if (mounted) setState(() => _invoiceBusy = false);
  }

  Future<void> _contactShop() async {
    final text = 'السلام عليكم، بخصوص طلبي رقم ${widget.code}';
    final uri = Uri.parse('https://wa.me/$kWhatsAppNumber?text=${Uri.encodeComponent(text)}');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) _toast(context, 'تعذّر فتح واتساب');
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر فتح واتساب');
    }
  }

  Widget _card(List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  Future<void> _confirmReceipt() async {
    try {
      final ok = await db.rpc('confirm_receipt',
          params: {'p_code': widget.code, 'p_phone': widget.phone});
      if (ok != true || !mounted) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle, size: 96, color: Colors.green),
                SizedBox(height: 12),
                Text('شكرًا لك! تم تأكيد الاستلام', textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      );
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذّر الاتصال. تحقق من الإنترنت.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      appBar: AppBar(
        title: Text('طلب \u200E${widget.code}\u200E'),
        actions: [
          IconButton(
            tooltip: 'نسخ رقم الطلب'.tr,
            icon: const Icon(Icons.copy),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.code));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('تم النسخ')));
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            if (d == null && _error == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (d != null) ..._content(d),
            if (d != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _invoiceBusy ? null : () => _shareInvoice(d),
                        icon: _invoiceBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('فاتورتي PDF'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _reorderItems(context, d),
                        icon: const Icon(Icons.replay),
                        label: const Text('أعد الطلب'),
                      ),
                    ),
                  ],
                ),
              ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: kWhatsApp,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
              ),
              onPressed: _contactShop,
              icon: const Icon(Icons.chat),
              label: const Text('تواصل مع المحل عبر واتساب'),
            ),
            TextButton(
              onPressed: () async {
                final nav = Navigator.of(context);
                await MyOrders.remove(widget.code);
                nav.pop();
              },
              child: const Text('إزالة من طلباتي'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(Map<String, dynamic> d) {
    final status = (d['status'] ?? 'new') as String;
    final isDelivery = d['delivery_method'] == 'delivery';
    final items = ((d['items'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final discount = ((d['discount'] ?? 0) as num).toInt();
    return [
      _card([
        const Text('حالة الطلب', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        OrderProgressBar(status: status, isDelivery: isDelivery),
        if (status == 'ready' || status == 'preparing')
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.icon(
              onPressed: _confirmReceipt,
              icon: const Icon(Icons.check_circle),
              label: const Text('تأكيد استلام الطلب'),
            ),
          ),
        const SizedBox(height: 6),
        Text(
          _fmtDate(d['created_at'] as String?),
          style: const TextStyle(color: kMuted, fontSize: 12),
        ),
      ]),
      _card([
        const Text('تفاصيل الطلب', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        for (final it in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(child: Text('${it['name']} × ${it['qty']}')),
                Text(dzd(((it['price'] as num) * (it['qty'] as num)).toInt())),
              ],
            ),
          ),
        const Divider(height: 20),
        Row(
          children: [
            const Expanded(child: Text('المجموع الفرعي')),
            Text(dzd(((d['subtotal'] ?? 0) as num).toInt())),
          ],
        ),
        if (discount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'الخصم (${d['discount_code'] ?? ''})',
                    style: const TextStyle(color: Color(0xFF2E7D32)),
                  ),
                ),
                Text(
                  '-${dzd(discount)}',
                  style: const TextStyle(color: Color(0xFF2E7D32)),
                ),
              ],
            ),
          ),
        if (isDelivery)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                const Expanded(child: Text('رسوم التوصيل')),
                Text(dzd(((d['delivery_fee'] ?? 0) as num).toInt())),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Expanded(
              child: Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            Text(
              dzd(((d['total'] ?? 0) as num).toInt()),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: kPrimary,
              ),
            ),
          ],
        ),
        if (((d['deposit'] ?? 0) as num) > 0) ...[
          ListTile(
            dense: true,
            title: const Text('التسبيق'),
            trailing: Text('-${dzd((d['deposit'] as num).toInt())}'),
          ),
          ListTile(
            dense: true,
            title: const Text('المبلغ المستحق', style: TextStyle(fontWeight: FontWeight.bold)),
            trailing: Text(dzd((((d['total'] ?? 0) as num) - (d['deposit'] as num)).toInt())),
          ),
        ],
      ]),
    ];
  }
}
