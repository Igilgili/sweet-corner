import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin_dashboard.dart';
import 'baker_calculator.dart';
import 'events.dart';
import 'bell.dart';
import 'invoice.dart';
import 'main.dart';
import 'order_receipt_card.dart';
import 'push.dart';
import 'reviews.dart';

// ============================================================
//  لوحة الإدارة: دخول صاحب المحل + إدارة المنتجات والصور + التوصيل
// ============================================================

const String _bucket = 'product-images';
const int _maxImages = 5;

const List<String> _palette = [
  '#FFE0B2', '#FFECB3', '#FFE082', '#D7CCC8', '#F8BBD0', '#FFF3E0',
  '#FFCCBC', '#BCAAA4', '#E1BEE7', '#C8E6C9', '#B3E5FC', '#FFCDD2',
];

const List<String> _units = ['للقطعة', 'للكيلو', 'للعلبة', 'للكيكة', 'للكأس'];

Color _hex(String? hex) {
  final h = (hex ?? '').replaceAll('#', '');
  final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
  return Color(v ?? 0xFFFFE0B2);
}

void _toast(BuildContext context, String message) {
  final m = ScaffoldMessenger.of(context);
  m.clearSnackBars();
  m.showSnackBar(SnackBar(content: Text(message)));
}

/// هل المستخدم الحالي مسجَّل كمسؤول؟
Future<bool> isAdminUser() async {
  try {
    final r = await db.rpc('is_admin');
    return r == true;
  } catch (_) {
    return false;
  }
}

// ============================================================
//  بوابة الدخول
// ============================================================
enum _GateState { checking, login, admin }

class AdminGate extends StatefulWidget {
  const AdminGate({super.key});

  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  _GateState _state = _GateState.checking;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (!cloudReady || db.auth.currentSession == null) {
      setState(() => _state = _GateState.login);
      return;
    }
    final ok = await isAdminUser();
    if (!mounted) return;
    setState(() => _state = ok ? _GateState.admin : _GateState.login);
  }

  @override
  Widget build(BuildContext context) {
    switch (_state) {
      case _GateState.checking:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      case _GateState.login:
        return AdminLoginScreen(
          onLoggedIn: () => setState(() => _state = _GateState.admin),
        );
      case _GateState.admin:
        registerAdminPush();
        return AdminDashboardHome(
          onLogout: () async {
            final nav = Navigator.of(context);
            await unregisterAdminPush();
            try {
              await db.auth.signOut();
            } catch (_) {}
            nav.pop();
          },
        );
    }
  }
}

class AdminLoginScreen extends StatefulWidget {
  final VoidCallback onLoggedIn;
  const AdminLoginScreen({super.key, required this.onLoggedIn});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await db.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      final ok = await isAdminUser();
      if (!mounted) return;
      if (ok) {
        widget.onLoggedIn();
        return;
      }
      await db.auth.signOut();
      _error = 'هذا الحساب ليس حساب إدارة.';
    } on AuthException {
      _error = 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
    } catch (_) {
      _error = 'تعذّر الاتصال. تحقق من الإنترنت.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('دخول الإدارة')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 20),
            const Center(child: Text('🔐', style: TextStyle(fontSize: 60))),
            const SizedBox(height: 20),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: _decoration('البريد الإلكتروني', Icons.email_outlined),
              validator: (v) =>
                  (v == null || !v.contains('@')) ? 'أدخل بريدًا صحيحًا' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              obscureText: _hide,
              decoration: _decoration('كلمة المرور', Icons.lock_outline).copyWith(
                suffixIcon: IconButton(
                  icon: Icon(_hide ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'أدخل كلمة المرور' : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _busy ? null : _login,
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('دخول'),
            ),
          ],
        ),
      ),
    );
  }
}

InputDecoration _decoration(String label, IconData icon) => InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    );

// ============================================================
//  الصفحة الرئيسية للوحة الإدارة
// ============================================================
class AdminHome extends StatelessWidget {
  final VoidCallback onLogout;
  const AdminHome({super.key, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة الإدارة'),
        actions: [
          IconButton(
            tooltip: 'تسجيل الخروج',
            icon: const Icon(Icons.logout),
            onPressed: onLogout,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _AdminTile(
            icon: Icons.cake_outlined,
            title: 'المنتجات',
            subtitle: 'إضافة وتعديل وحذف وإخفاء المنتجات والصور والكميات',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminProductsScreen()),
            ),
          ),
          _AdminTile(
            icon: Icons.receipt_long_outlined,
            title: 'الطلبات',
            subtitle: 'متابعة الطلبات وتغيير حالتها',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminOrdersScreen()),
            ),
          ),
          _AdminTile(
            icon: Icons.celebration_outlined,
            title: 'طلبيات المناسبات',
            subtitle: 'طلبات الأعراس والحفلات وتحديد السعر',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminEventsScreen()),
            ),
          ),
          _AdminTile(
            icon: Icons.notifications_active_outlined,
            title: 'إرسال إعلان',
            subtitle: 'تنبيه لكل الزبائن: عروض أو تحديث التطبيق',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminAnnounceScreen()),
            ),
          ),
          _AdminTile(
            icon: Icons.reviews_outlined,
            title: 'التقييمات والتعليقات',
            subtitle: 'مراجعة آراء الزبائن وإخفاء أو حذف أي تعليق',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminReviewsScreen()),
            ),
          ),
          _AdminTile(
            icon: Icons.category_outlined,
            title: 'الأقسام',
            subtitle: 'إضافة الأقسام وتعديلها وترتيبها وإخفاؤها',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminCategoriesScreen()),
            ),
          ),
          _AdminTile(
            icon: Icons.local_offer_outlined,
            title: 'الخصومات',
            subtitle: 'أكواد الخصم والعروض والتخفيضات',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminDiscountsScreen()),
            ),
          ),
          _AdminTile(
            icon: Icons.campaign_outlined,
            title: 'البانرات والعروض الموسمية',
            subtitle: 'ما يظهر أعلى الصفحة الرئيسية، مع جدولة البداية والنهاية',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminBannersScreen()),
            ),
          ),
          _AdminTile(
            icon: Icons.calculate_outlined,
            title: 'حاسبة ركن الحلويات',
            subtitle: 'حساب المقادير، التكلفة، سعر البيع والوصفات المحفوظة',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const BakerCalculatorScreen()),
            ),
          ),
          _AdminTile(
            icon: Icons.delivery_dining_outlined,
            title: 'التوصيل',
            subtitle: 'رسوم حسب الولاية والبلدية · الافتراضي: ${dzd(deliveryFee.value)}',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminDeliveryScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _AdminTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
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
        trailing: const Icon(Icons.chevron_left),
        onTap: onTap,
      ),
    );
  }
}

// ============================================================
//  قائمة المنتجات (للمسؤول)
// ============================================================
class AdminProductsScreen extends StatefulWidget {
  const AdminProductsScreen({super.key});

  @override
  State<AdminProductsScreen> createState() => _AdminProductsScreenState();
}

class _AdminProductsScreenState extends State<AdminProductsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await db.from('products').select().order('id');
      _rows = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحميل المنتجات');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggle(Map<String, dynamic> row, bool value) async {
    try {
      await db.from('products').update({'is_active': value}).eq('id', row['id']);
      await _load();
      refreshData();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحديث الحالة');
    }
  }

  Future<void> _open(Map<String, dynamic>? row) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProductEditScreen(row: row)),
    );
    if (changed == true) {
      await _load();
      refreshData();
    }
  }

  Widget _thumb(Map<String, dynamic> r) {
    final images = (r['images'] as List?) ?? const [];
    final emoji = (r['emoji'] ?? '🍰') as String;
    return SizedBox(
      width: 56,
      height: 56,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: _hex(r['color'] as String?),
          child: images.isEmpty
              ? Center(child: Text(emoji, style: const TextStyle(fontSize: 26)))
              : Image.network(
                  images.first.toString(),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      Center(child: Text(emoji, style: const TextStyle(fontSize: 26))),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة المنتجات')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(null),
        icon: const Icon(Icons.add),
        label: const Text('إضافة منتج'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(child: Text('لا توجد منتجات بعد')),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                      itemCount: _rows.length,
                      itemBuilder: (_, i) {
                        final r = _rows[i];
                        final active = r['is_active'] == true;
                        final stockQty = (r['stock_quantity'] as num?)?.toInt() ?? -1;
                        final stockText = stockQty == 0
                            ? ' · غير متوفر (0)'
                            : stockQty > 0
                                ? ' · متوفر: $stockQty'
                                : '';
                        return Card(
                          elevation: 0,
                          color: Colors.white,
                          surfaceTintColor: Colors.transparent,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ListTile(
                            leading: _thumb(r),
                            title: Text(
                              '${r['name']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              '${dzd((r['price'] as num).toInt())} · ${r['category']}'
                              '${active ? '' : ' · مخفي'}'
                              '$stockText'
                              '${(r['in_stock'] == false && stockQty != 0) ? ' · نفدت الكمية' : ''}',
                            ),
                            trailing: Switch(
                              value: active,
                              onChanged: (v) => _toggle(r, v),
                            ),
                            onTap: () => _open(r),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

// ============================================================
//  إضافة / تعديل منتج
// ============================================================
class ProductEditScreen extends StatefulWidget {
  final Map<String, dynamic>? row;
  const ProductEditScreen({super.key, this.row});

  @override
  State<ProductEditScreen> createState() => _ProductEditScreenState();
}

class _ProductEditScreenState extends State<ProductEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _desc;
  late final TextEditingController _price;
  late final TextEditingController _stock;
  late final TextEditingController _emoji;
  late String _category;
  late String _unit;
  late String _color;
  late bool _active;
  late bool _inStock;
  late List<String> _images;
  bool _saving = false;
  bool _uploading = false;

  bool get _isEdit => widget.row != null;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    _name = TextEditingController(text: (r?['name'] ?? '') as String);
    _desc = TextEditingController(text: (r?['description'] ?? '') as String);
    _price = TextEditingController(text: r == null ? '' : '${r['price']}');
    _stock = TextEditingController(
      text: r == null ? '-1' : '${(r['stock_quantity'] as num?)?.toInt() ?? -1}',
    );
    _emoji = TextEditingController(text: (r?['emoji'] ?? '🍰') as String);
    _category = (r?['category'] as String?) ??
        (categories.isNotEmpty ? categories.first.name : 'عام');
    _unit = (r?['unit'] as String?) ?? _units.first;
    if (_unit.isEmpty) _unit = _units.first;
    _color = (r?['color'] as String?) ?? _palette.first;
    _active = r == null ? true : r['is_active'] == true;
    _inStock = r == null ? true : r['in_stock'] != false;
    _images = ((r?['images'] as List?) ?? const []).map((e) => e.toString()).toList();
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _price.dispose();
    _stock.dispose();
    _emoji.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_images.length >= _maxImages) {
      _toast(context, 'الحد الأقصى $_maxImages صور لكل منتج');
      return;
    }
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1280,
      imageQuality: 80,
    );
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final dot = file.name.lastIndexOf('.');
      var ext = dot >= 0 ? file.name.substring(dot + 1).toLowerCase() : 'jpg';
      if (!['jpg', 'jpeg', 'png', 'webp'].contains(ext)) ext = 'jpg';
      final type = ext == 'png'
          ? 'image/png'
          : ext == 'webp'
              ? 'image/webp'
              : 'image/jpeg';
      final path = 'p_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await db.storage
          .from(_bucket)
          .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
      final url = db.storage.from(_bucket).getPublicUrl(path);
      if (mounted) setState(() => _images.add(url));
    } catch (_) {
      if (mounted) {
        _toast(context, 'تعذّر رفع الصورة. تأكد من إعداد مخزن الصور في Supabase.');
      }
    }
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final emoji = _emoji.text.trim().isEmpty ? '🍰' : _emoji.text.trim();
    final stockQty = int.tryParse(_stock.text.trim()) ?? -1;
    final effectiveInStock = stockQty == 0 ? false : _inStock;
    final data = {
      'name': _name.text.trim(),
      'category': _category,
      'description': _desc.text.trim(),
      'price': int.parse(_price.text.trim()),
      'unit': _unit,
      'emoji': emoji,
      'color': _color,
      'images': _images,
      'stock_quantity': stockQty,
      'in_stock': effectiveInStock,
      'is_active': _active,
    };
    try {
      if (_isEdit) {
        await db.from('products').update(data).eq('id', widget.row!['id']);
      } else {
        await db.from('products').insert(data);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        _toast(context, 'تعذّر الحفظ. تحقق من الاتصال ومن صلاحيات حسابك.');
      }
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المنتج'),
        content: const Text('سيُحذف هذا المنتج نهائيًا. هل أنت متأكد؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db.from('products').delete().eq('id', widget.row!['id']);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحذف');
    }
  }

  Widget _imageTile(int index) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: SizedBox(
        width: 96,
        height: 96,
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  _images[index],
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const ColoredBox(
                    color: Colors.black12,
                    child: Icon(Icons.broken_image),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: 2,
              start: 2,
              child: InkWell(
                onTap: () => setState(() => _images.removeAt(index)),
                child: const CircleAvatar(
                  radius: 12,
                  backgroundColor: Colors.red,
                  child: Icon(Icons.close, size: 14, color: Colors.white),
                ),
              ),
            ),
            if (index == 0)
              const PositionedDirectional(
                bottom: 4,
                end: 4,
                child: Chip(
                  label: Text('رئيسية', style: TextStyle(fontSize: 10)),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoryNames = categories.map((c) => c.name).toList();
    if (!categoryNames.contains(_category)) categoryNames.insert(0, _category);
    final unitNames = <String>{..._units, _unit}.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'تعديل المنتج' : 'منتج جديد'),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: 'حذف',
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              textInputAction: TextInputAction.next,
              decoration: _decoration('اسم المنتج', Icons.label_outline),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'أدخل اسم المنتج' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _category,
              decoration: _decoration('القسم', Icons.category_outlined),
              items: [
                for (final c in categoryNames)
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _desc,
              maxLines: 3,
              decoration: _decoration('الوصف', Icons.notes),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _price,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: _decoration('السعر (د.ج)', Icons.payments_outlined),
                    validator: (v) =>
                        int.tryParse((v ?? '').trim()) == null ? 'أدخل السعر' : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _unit,
                    decoration: _decoration('الوحدة', Icons.scale_outlined),
                    items: [
                      for (final u in unitNames)
                        DropdownMenuItem(value: u, child: Text(u)),
                    ],
                    onChanged: (v) => setState(() => _unit = v ?? _unit),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _stock,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              decoration: _decoration(
                'الكمية المتوفرة (-1 مفتوح، 0 غير متوفر)',
                Icons.inventory_2_outlined,
              ),
              validator: (v) =>
                  int.tryParse((v ?? '').trim()) == null ? 'أدخل رقمًا صحيحًا' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _emoji,
              decoration: _decoration('رمز تعبيري (يظهر إن لم توجد صورة)', Icons.emoji_emotions_outlined),
            ),
            const SizedBox(height: 16),
            const Text('لون الخلفية', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in _palette)
                  GestureDetector(
                    onTap: () => setState(() => _color = c),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: _hex(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _color == c ? kPrimary : Colors.black12,
                          width: _color == c ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'الصور (${_images.length}/$_maxImages) - الأولى هي الرئيسية',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 96,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (var i = 0; i < _images.length; i++) _imageTile(i),
                  if (_images.length < _maxImages)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _uploading ? null : _pickImage,
                      child: Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: _uploading
                            ? const Center(
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : const Icon(Icons.add_photo_alternate_outlined, size: 32),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('متوفر حاليًا'),
              subtitle: const Text('أطفئه عند نفاد الكمية: يبقى ظاهرًا ولا يمكن طلبه'),
              value: _inStock,
              onChanged: (v) => setState(() => _inStock = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('إظهار المنتج للزبائن'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              onPressed: (_saving || _uploading) ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  الطلبات
// ============================================================
const Map<String, String> _statusLabels = {
  'new': 'جديد',
  'preparing': 'قيد التحضير',
  'ready': 'جاهز',
  'delivered': 'تم التسليم',
  'cancelled': 'ملغى',
};

const Map<String, Color> _statusColors = {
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

String _intlPhone(String raw) {
  var d = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith('213')) return d;
  if (d.startsWith('0')) return '213${d.substring(1)}';
  if (d.length == 9) return '213$d';
  return d;
}

Future<void> _launch(BuildContext context, Uri uri) async {
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) _toast(context, 'تعذّر فتح التطبيق المطلوب');
  } catch (_) {
    if (context.mounted) _toast(context, 'تعذّر فتح التطبيق المطلوب');
  }
}

class _StatusChip extends StatelessWidget {
  final String status;
  const _StatusChip(this.status);

  @override
  Widget build(BuildContext context) {
    final color = _statusColors[status] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _statusLabels[status] ?? status,
        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class AdminOrdersScreen extends StatefulWidget {
  const AdminOrdersScreen({super.key});

  @override
  State<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends State<AdminOrdersScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String _filter = 'all';
  String _search = '';

  /// هل موعد استلام الطلب بعد عدد الأيام المحدد من اليوم؟
  bool _dueIn(Map<String, dynamic> r, int days) {
    final d = DateTime.tryParse('${r['needed_date'] ?? ''}');
    if (d == null || r['status'] == 'delivered' || r['status'] == 'cancelled') return false;
    final now = DateTime.now();
    final t = DateTime(now.year, now.month, now.day + days);
    return d.year == t.year && d.month == t.month && d.day == t.day;
  }

  Future<void> _editPrepDays() async {
    final res = await _askFee(context, 'أقل مهلة للتحضير (بالأيام)', prepDays.value,
        allowDefault: false);
    if (res == null) return;
    final days = (int.tryParse(res) ?? 1).clamp(1, 30).toInt();
    try {
      await db.from('settings').upsert({'key': 'prep_days', 'value': '$days'});
      prepDays.value = days;
      if (mounted) _toast(context, 'تم الحفظ: $days يوم');
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ. تحقق من الاتصال.');
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await db
          .from('orders')
          .select()
          .order('created_at', ascending: false)
          .limit(1000);
      _rows = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحميل الطلبات');
    }
    if (mounted) setState(() => _loading = false);
  }

  int _count(String status) => _rows.where((r) => r['status'] == status).length;

  @override
  Widget build(BuildContext context) {
    final byFilter = switch (_filter) {
      'all' => _rows,
      'today' => _rows.where((r) => _dueIn(r, 0)).toList(),
      'tomorrow' => _rows.where((r) => _dueIn(r, 1)).toList(),
      _ => _rows.where((r) => r['status'] == _filter).toList(),
    };
    final q = _search.toLowerCase();
    final list = q.isEmpty
        ? byFilter
        : byFilter
            .where((r) =>
                '${r['customer_name']} ${r['phone']} ${r['code']}'.toLowerCase().contains(q))
            .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('الطلبات'),
        actions: [
          IconButton(
            tooltip: 'تقرير المبيعات',
            icon: const Icon(Icons.bar_chart),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => SalesReportScreen(orders: _rows)),
            ),
          ),
          IconButton(
            tooltip: 'مهلة التحضير',
            icon: const Icon(Icons.timer_outlined),
            onPressed: _editPrepDays,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: TextField(
              onChanged: (v) => setState(() => _search = v.trim()),
              decoration: _decoration('ابحث بالاسم أو الهاتف أو رقم الطلب', Icons.search),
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
                for (final e in _statusLabels.entries)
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
                              final status = (r['status'] ?? 'new') as String;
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
                                      _StatusChip(status),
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
                                              _fmtDate(r['created_at'] as String?),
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
                                    _load();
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

class OrderDetailScreen extends StatefulWidget {
  final Map<String, dynamic> row;
  const OrderDetailScreen({super.key, required this.row});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late String _status;
  late final TextEditingController _adminNotes;
  bool _busy = false;
  bool _notesBusy = false;
  bool _invoiceBusy = false;

  @override
  void initState() {
    super.initState();
    _status = (widget.row['status'] ?? 'new') as String;
    _adminNotes = TextEditingController(text: '${widget.row['admin_notes'] ?? ''}');
  }

  @override
  void dispose() {
    _adminNotes.dispose();
    super.dispose();
  }

  Future<void> _saveAdminNotes() async {
    if (_notesBusy) return;
    setState(() => _notesBusy = true);
    final text = _adminNotes.text.trim();
    try {
      await db.from('orders').update({'admin_notes': text}).eq('id', widget.row['id']);
      widget.row['admin_notes'] = text;
      if (mounted) _toast(context, 'تم حفظ الملاحظة الداخلية');
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ. تأكد من تنفيذ أمر SQL لإضافة عمود admin_notes.');
    }
    if (mounted) setState(() => _notesBusy = false);
  }

  Future<void> _setStatus(String s) async {
    if (s == _status || _busy) return;

    if (s == 'delivered' || s == 'cancelled') {
      final isCancel = s == 'cancelled';
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(isCancel ? 'تأكيد إلغاء الطلب' : 'تأكيد تسليم الطلب'),
          content: Text('هل أنت متأكد من تغيير حالة الطلب إلى "${_statusLabels[s]}"؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('تراجع'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: isCancel ? Colors.red : const Color(0xFF2E7D32),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('نعم، تأكيد'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    setState(() => _busy = true);
    try {
      await db.from('orders').update({'status': s}).eq('id', widget.row['id']);
      if (mounted) setState(() => _status = s);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحديث الحالة');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _invoice({required bool share}) async {
    if (_invoiceBusy) return;
    setState(() => _invoiceBusy = true);
    try {
      if (share) {
        await shareInvoice(widget.row);
      } else {
        await printInvoice(widget.row);
      }
    } catch (_) {
      if (mounted) {
        _toast(context, 'تعذّر إنشاء الفاتورة. تحقق من الاتصال (الخط يُحمَّل من الإنترنت).');
      }
    }
    if (mounted) setState(() => _invoiceBusy = false);
  }

  Future<void> _editDeposit() async {
    final r = widget.row;
    final res = await _askFee(context, 'العربون المدفوع (د.ج)',
        ((r['deposit_paid'] ?? 0) as num).toInt(), allowDefault: false);
    if (res == null || !mounted) return;
    final value = int.tryParse(res) ?? 0;
    if (value > (r['total'] as num)) {
      _toast(context, 'العربون أكبر من إجمالي الطلب');
      return;
    }
    try {
      await db.from('orders').update({'deposit_paid': value}).eq('id', r['id']);
      if (mounted) setState(() => r['deposit_paid'] = value);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ. هل نفّذتَ ملف deposit_capacity.sql؟');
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

  @override
  Widget build(BuildContext context) {
    final r = widget.row;
    final phone = '${r['phone']}';
    final isDelivery = r['delivery_method'] == 'delivery';
    final items = ((r['items'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final address = '${r['address'] ?? ''}'.trim();
    final notes = '${r['notes'] ?? ''}'.trim();

    return Scaffold(
      appBar: AppBar(title: Text('طلب \u200E${r['code']}\u200E')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _card([
            const Text('حالة الطلب', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final e in _statusLabels.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _status == e.key,
                    onSelected: _busy ? null : (_) => _setStatus(e.key),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.calendar_today, size: 13, color: kMuted),
                const SizedBox(width: 6),
                Text(
                  _fmtDate(r['created_at'] as String?),
                  style: const TextStyle(color: kMuted, fontSize: 12),
                ),
              ],
            ),
          ]),
          _card([
            const Text('الزبون', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('${r['customer_name']}', style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 2),
            Text('\u200E$phone\u200E', style: const TextStyle(color: kMuted)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _launch(context, Uri.parse('tel:$phone')),
                    icon: const Icon(Icons.call),
                    label: const Text('اتصال'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: kWhatsApp,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _launch(
                      context,
                      Uri.parse('https://wa.me/${_intlPhone(phone)}'),
                    ),
                    icon: const Icon(Icons.chat),
                    label: const Text('واتساب'),
                  ),
                ),
              ],
            ),
          ]),
          _card([
            const Text('الاستلام', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(isDelivery ? 'توصيل' : 'استلام من المحل'),
            if (isDelivery && address.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('العنوان: $address'),
              if (RegExp(r'https://maps\.google\.com/\?q=[-0-9.,]+').firstMatch(address)
                  case final link?)
                TextButton.icon(
                  onPressed: () => _launch(context, Uri.parse(link[0]!)),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('فتح الموقع على الخريطة'),
                ),
            ],
            if (r['needed_date'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'تاريخ الاستلام: ${r['needed_date']}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('ملاحظات: $notes'),
            ],
          ]),
          _card([
            const Row(
              children: [
                Icon(Icons.lock_outline, size: 16, color: kPrimary),
                SizedBox(width: 6),
                Text('ملاحظة داخلية (تظهر لك فقط)', style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _adminNotes,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'مثال: دفع 1000 د.ج عربون، أو الزبون سيستلم مع أخيه...',
                isDense: true,
                filled: true,
                fillColor: kCream,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.tonalIcon(
                onPressed: _notesBusy ? null : _saveAdminNotes,
                icon: _notesBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined, size: 18),
                label: const Text('حفظ الملاحظة'),
              ),
            ),
          ]),
          _card([
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.payments_outlined, color: kPrimary),
              title: Text('العربون: ${dzd(((r['deposit_paid'] ?? 0) as num).toInt())}'),
              subtitle: Text(
                  'المتبقي: ${dzd(((r['total'] as num) - ((r['deposit_paid'] ?? 0) as num)).toInt())}'),
              trailing: TextButton(onPressed: _editDeposit, child: const Text('تعديل')),
            ),
            const Text('المنتجات', style: TextStyle(fontWeight: FontWeight.bold)),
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
                Text(dzd((r['subtotal'] as num).toInt())),
              ],
            ),
            if (((r['discount_amount'] ?? 0) as num) > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'الخصم (${r['discount_code']})',
                        style: const TextStyle(color: Color(0xFF2E7D32)),
                      ),
                    ),
                    Text(
                      '-${dzd((r['discount_amount'] as num).toInt())}',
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
                    Text(dzd((r['delivery_fee'] as num).toInt())),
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
                  dzd((r['total'] as num).toInt()),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: kPrimary,
                  ),
                ),
              ],
            ),
          ]),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _invoiceBusy ? null : () => _invoice(share: false),
                  icon: _invoiceBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('فاتورة PDF'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: _invoiceBusy ? null : () => _invoice(share: true),
                icon: const Icon(Icons.share_outlined),
                label: const Text('مشاركة'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: () {
                final receiptItems = items
                    .map((it) => ReceiptOrderItem(
                          name: '${it['name'] ?? ''}',
                          quantity: ((it['qty'] ?? 1) as num).toDouble(),
                          unit: '${it['unit'] ?? 'حبة'}',
                          unitPrice: ((it['price'] ?? 0) as num).toDouble(),
                        ))
                    .toList();

                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => OrderReceiptPage(
                      customerName: '${r['customer_name'] ?? ''}',
                      orderNumber: '${r['code'] ?? r['id']}',
                      deliveryDate: '${r['needed_date'] ?? _fmtDate(r['created_at'] as String?)}',
                      depositPaid: ((r['deposit_paid'] ?? 0) as num).toDouble(),
                      items: receiptItems,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.image_outlined),
              label: const Text('بطاقة صورة للزبون (واتساب / تيليجرام)'),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
//  الخصومات
// ============================================================
String _dateOnly(DateTime d) =>
    '\u200E${d.year}/${_two(d.month)}/${_two(d.day)}\u200E';

class AdminDiscountsScreen extends StatefulWidget {
  const AdminDiscountsScreen({super.key});

  @override
  State<AdminDiscountsScreen> createState() => _AdminDiscountsScreenState();
}

class _AdminDiscountsScreenState extends State<AdminDiscountsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await db.from('discounts').select().order('id', ascending: false);
      _rows = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      if (mounted) {
        _toast(context, 'تعذّر تحميل الخصومات. هل نفّذتَ ملف discounts.sql؟');
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggle(Map<String, dynamic> r, bool v) async {
    try {
      await db.from('discounts').update({'is_active': v}).eq('id', r['id']);
      await _load();
      refreshData();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحديث الحالة');
    }
  }

  Future<void> _open(Map<String, dynamic>? row) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => DiscountEditScreen(row: row)),
    );
    if (changed == true) {
      await _load();
      refreshData();
    }
  }

  String _state(Map<String, dynamic> r) {
    final now = DateTime.now();
    final start = DateTime.tryParse('${r['starts_at'] ?? ''}');
    final end = DateTime.tryParse('${r['ends_at'] ?? ''}');
    if (start != null && start.isAfter(now)) return 'لم يبدأ';
    if (end != null && end.isBefore(now)) return 'منتهٍ';
    final max = r['max_uses'];
    if (max is num && ((r['used_count'] ?? 0) as num) >= max) return 'استُنفد';
    return 'جارٍ';
  }

  String _subtitle(Map<String, dynamic> r) {
    final v = (r['value'] as num).toInt();
    final off = r['type'] == 'percent' ? '$v%' : dzd(v);
    final used = (r['used_count'] ?? 0) as num;
    final max = r['max_uses'];
    final products = (r['product_ids'] as List?) ?? const [];
    final parts = <String>[
      'خصم $off',
      'استُعمل ${used.toInt()}${max is num ? ' من ${max.toInt()}' : ''}',
      products.isEmpty ? 'كل المنتجات' : '${products.length} منتج',
      _state(r),
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الخصومات')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(null),
        icon: const Icon(Icons.add),
        label: const Text('إضافة خصم'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(child: Text('لا توجد خصومات بعد')),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                      itemCount: _rows.length,
                      itemBuilder: (_, i) {
                        final r = _rows[i];
                        return Card(
                          elevation: 0,
                          color: Colors.white,
                          surfaceTintColor: Colors.transparent,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: kPrimarySoft,
                              child: Icon(Icons.local_offer, color: kPrimary),
                            ),
                            title: Text(
                              '\u200E${r['code']}\u200E',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(_subtitle(r)),
                            trailing: Switch(
                              value: r['is_active'] == true,
                              onChanged: (v) => _toggle(r, v),
                            ),
                            onTap: () => _open(r),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

class DiscountEditScreen extends StatefulWidget {
  final Map<String, dynamic>? row;
  const DiscountEditScreen({super.key, this.row});

  @override
  State<DiscountEditScreen> createState() => _DiscountEditScreenState();
}

class _DiscountEditScreenState extends State<DiscountEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _code;
  late final TextEditingController _title;
  late final TextEditingController _value;
  late final TextEditingController _maxUses;
  late String _type;
  late bool _active;
  late bool _showOnHome;
  late List<int> _productIds;
  DateTime? _start;
  DateTime? _end;
  bool _saving = false;

  bool get _isEdit => widget.row != null;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    _code = TextEditingController(text: (r?['code'] ?? '') as String);
    _title = TextEditingController(text: (r?['title'] ?? '') as String);
    _value = TextEditingController(text: r == null ? '' : '${r['value']}');
    _maxUses = TextEditingController(text: r?['max_uses'] == null ? '' : '${r!['max_uses']}');
    _type = (r?['type'] as String?) ?? 'percent';
    _active = r == null ? true : r['is_active'] == true;
    _showOnHome = r == null ? true : r['show_on_home'] == true;
    _productIds = ((r?['product_ids'] as List?) ?? const [])
        .map((e) => (e as num).toInt())
        .toList();
    _start = DateTime.tryParse('${r?['starts_at'] ?? ''}')?.toLocal();
    _end = DateTime.tryParse('${r?['ends_at'] ?? ''}')?.toLocal();
  }

  @override
  void dispose() {
    _code.dispose();
    _title.dispose();
    _value.dispose();
    _maxUses.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = (isStart ? _start : _end) ?? DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2036),
    );
    if (d == null) return;
    setState(() {
      if (isStart) {
        _start = d;
      } else {
        _end = d;
      }
    });
  }

  Future<void> _pickProducts() async {
    List<Map<String, dynamic>> all;
    try {
      final rows = await db.from('products').select('id,name').order('id');
      all = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحميل المنتجات');
      return;
    }
    if (!mounted) return;
    final selected = <int>{..._productIds};
    final result = await showDialog<Set<int>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('المنتجات المشمولة'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final p in all)
                  CheckboxListTile(
                    dense: true,
                    title: Text('${p['name']}'),
                    value: selected.contains((p['id'] as num).toInt()),
                    onChanged: (v) => setLocal(() {
                      final id = (p['id'] as num).toInt();
                      if (v == true) {
                        selected.add(id);
                      } else {
                        selected.remove(id);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(<int>{}),
              child: const Text('كل المنتجات'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(selected),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      setState(() => _productIds = result.toList()..sort());
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_start != null && _end != null && _end!.isBefore(_start!)) {
      _toast(context, 'تاريخ النهاية قبل تاريخ البداية');
      return;
    }
    setState(() => _saving = true);
    final data = {
      'code': _code.text.trim().toUpperCase(),
      'title': _title.text.trim(),
      'type': _type,
      'value': int.parse(_value.text.trim()),
      'starts_at': _start == null
          ? null
          : DateTime(_start!.year, _start!.month, _start!.day).toUtc().toIso8601String(),
      'ends_at': _end == null
          ? null
          : DateTime(_end!.year, _end!.month, _end!.day, 23, 59, 59)
              .toUtc()
              .toIso8601String(),
      'product_ids': _productIds,
      'max_uses': int.tryParse(_maxUses.text.trim()),
      'is_active': _active,
      'show_on_home': _showOnHome,
    };
    try {
      if (_isEdit) {
        await db.from('discounts').update(data).eq('id', widget.row!['id']);
      } else {
        await db.from('discounts').insert(data);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(context, e.code == '23505' ? 'هذا الكود مستعمل مسبقًا' : 'تعذّر الحفظ');
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(context, 'تعذّر الحفظ. تحقق من الاتصال.');
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الخصم'),
        content: const Text('سيُحذف هذا الكود نهائيًا. هل أنت متأكد؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db.from('discounts').delete().eq('id', widget.row!['id']);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحذف');
    }
  }

  Widget _dateTile(String label, DateTime? value, bool isStart) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event),
      title: Text(label),
      subtitle: Text(value == null ? 'غير محدد' : _dateOnly(value)),
      trailing: value == null
          ? null
          : IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => setState(() {
                if (isStart) {
                  _start = null;
                } else {
                  _end = null;
                }
              }),
            ),
      onTap: () => _pickDate(isStart),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'تعديل الخصم' : 'خصم جديد'),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: 'حذف',
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_-]')),
              ],
              decoration: _decoration('كود الخصم (حروف إنجليزية وأرقام)', Icons.confirmation_number_outlined),
              validator: (v) =>
                  (v == null || v.trim().length < 3) ? 'أدخل كودًا من 3 أحرف على الأقل' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _title,
              decoration: _decoration('عنوان العرض (يظهر في الواجهة)', Icons.title),
            ),
            const SizedBox(height: 16),
            const Text('نوع الخصم', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'percent', label: Text('نسبة %')),
                ButtonSegment(value: 'fixed', label: Text('مبلغ ثابت')),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _value,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: _decoration(
                _type == 'percent' ? 'نسبة الخصم (1 - 100)' : 'قيمة الخصم (د.ج)',
                Icons.percent,
              ),
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                if (n == null || n <= 0) return 'أدخل قيمة صحيحة';
                if (_type == 'percent' && n > 100) return 'النسبة لا تتجاوز 100';
                return null;
              },
            ),
            const SizedBox(height: 8),
            _dateTile('تاريخ البداية (اختياري)', _start, true),
            _dateTile('تاريخ النهاية (اختياري)', _end, false),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cake_outlined),
              title: const Text('المنتجات المشمولة'),
              subtitle: Text(
                _productIds.isEmpty ? 'كل المنتجات' : '${_productIds.length} منتج محدد',
              ),
              trailing: const Icon(Icons.chevron_left),
              onTap: _pickProducts,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _maxUses,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: _decoration('أقصى عدد مرات الاستعمال (اتركه فارغًا لبلا حد)', Icons.repeat),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('الكود مفعّل'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('عرضه في الصفحة الرئيسية للزبائن'),
              value: _showOnHome,
              onChanged: (v) => setState(() => _showOnHome = v),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  الأقسام
// ============================================================
class AdminCategoriesScreen extends StatefulWidget {
  const AdminCategoriesScreen({super.key});

  @override
  State<AdminCategoriesScreen> createState() => _AdminCategoriesScreenState();
}

class _AdminCategoriesScreenState extends State<AdminCategoriesScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await db.from('categories').select().order('sort_order').order('id');
      _rows = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      if (mounted) {
        _toast(context, 'تعذّر تحميل الأقسام. هل نفّذتَ ملف categories.sql؟');
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggle(Map<String, dynamic> r, bool v) async {
    try {
      await db.from('categories').update({'is_active': v}).eq('id', r['id']);
      await _load();
      refreshData();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحديث الحالة');
    }
  }

  Future<void> _move(int index, int delta) async {
    final j = index + delta;
    if (j < 0 || j >= _rows.length) return;
    final list = List<Map<String, dynamic>>.from(_rows);
    final item = list.removeAt(index);
    list.insert(j, item);
    try {
      for (var i = 0; i < list.length; i++) {
        await db.from('categories').update({'sort_order': i + 1}).eq('id', list[i]['id']);
      }
      await _load();
      refreshData();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تغيير الترتيب');
    }
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final name = row['name'] as String;
    try {
      final used = await db.from('products').select('id').eq('category', name).limit(1);
      if ((used as List).isNotEmpty) {
        if (mounted) {
          _toast(context, 'لا يمكن حذف قسم فيه منتجات. انقل منتجاته أو عطّل القسم بدل حذفه.');
        }
        return;
      }
      await db.from('categories').delete().eq('id', row['id']);
      await _load();
      refreshData();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحذف');
    }
  }

  Future<void> _edit(Map<String, dynamic>? row) async {
    final nameCtrl = TextEditingController(text: (row?['name'] ?? '') as String);
    final emojiCtrl = TextEditingController(text: (row?['emoji'] ?? '🍰') as String);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(row == null ? 'قسم جديد' : 'تعديل القسم'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'اسم القسم'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: emojiCtrl,
              decoration: const InputDecoration(labelText: 'رمز تعبيري'),
            ),
          ],
        ),
        actions: [
          if (row != null)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('delete'),
              child: const Text('حذف', style: TextStyle(color: Colors.red)),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'delete') {
      await _delete(row!);
      return;
    }
    final name = nameCtrl.text.trim();
    final emoji = emojiCtrl.text.trim().isEmpty ? '🍰' : emojiCtrl.text.trim();
    if (name.isEmpty) {
      _toast(context, 'أدخل اسم القسم');
      return;
    }
    try {
      if (row == null) {
        var next = 1;
        for (final r in _rows) {
          final v = (r['sort_order'] as num).toInt();
          if (v >= next) next = v + 1;
        }
        await db.from('categories').insert({'name': name, 'emoji': emoji, 'sort_order': next});
      } else {
        final old = row['name'] as String;
        await db.from('categories').update({'name': name, 'emoji': emoji}).eq('id', row['id']);
        if (old != name) {
          await db.from('products').update({'category': name}).eq('category', old);
        }
      }
      await _load();
      refreshData();
    } on PostgrestException catch (e) {
      if (mounted) {
        _toast(context, e.code == '23505' ? 'اسم القسم مستعمل مسبقًا' : 'تعذّر الحفظ');
      }
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ. تحقق من الاتصال.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة الأقسام')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(null),
        icon: const Icon(Icons.add),
        label: const Text('إضافة قسم'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(child: Text('لا توجد أقسام بعد')),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                      itemCount: _rows.length,
                      itemBuilder: (_, i) {
                        final r = _rows[i];
                        final active = r['is_active'] == true;
                        return Card(
                          elevation: 0,
                          color: Colors.white,
                          surfaceTintColor: Colors.transparent,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ListTile(
                            leading: Text(
                              '${r['emoji']}',
                              style: const TextStyle(fontSize: 28),
                            ),
                            title: Text(
                              '${r['name']}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(active ? 'ظاهر للزبائن' : 'مخفي'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'أعلى',
                                  icon: const Icon(Icons.arrow_upward, size: 20),
                                  onPressed: i == 0 ? null : () => _move(i, -1),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'أسفل',
                                  icon: const Icon(Icons.arrow_downward, size: 20),
                                  onPressed:
                                      i == _rows.length - 1 ? null : () => _move(i, 1),
                                ),
                                Switch(
                                  value: active,
                                  onChanged: (v) => _toggle(r, v),
                                ),
                              ],
                            ),
                            onTap: () => _edit(r),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

// ============================================================
//  إدارة التقييمات والتعليقات
// ============================================================
class AdminReviewsScreen extends StatefulWidget {
  const AdminReviewsScreen({super.key});

  @override
  State<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends State<AdminReviewsScreen> {
  List<Map<String, dynamic>> _rows = [];
  Map<int, String> _names = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await db
          .from('reviews')
          .select('id,product_id,author_name,rating,comment,created_at,is_visible')
          .order('created_at', ascending: false)
          .limit(200);
      final products = await db.from('products').select('id,name');
      _rows = List<Map<String, dynamic>>.from(rows);
      _names = {
        for (final p in List<Map<String, dynamic>>.from(products))
          (p['id'] as num).toInt(): '${p['name']}',
      };
    } catch (_) {
      if (mounted) {
        _toast(context, 'تعذّر تحميل التقييمات. هل نفّذتَ ملف reviews.sql؟');
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggle(Map<String, dynamic> r, bool v) async {
    try {
      await db.from('reviews').update({'is_visible': v}).eq('id', r['id']);
      await _load();
      loadRatings();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحديث الحالة');
    }
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف التعليق'),
        content: const Text('سيُحذف هذا التقييم نهائيًا. هل أنت متأكد؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db.from('reviews').delete().eq('id', r['id']);
      await _load();
      loadRatings();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحذف');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('التقييمات والتعليقات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(child: Text('لا توجد تقييمات بعد')),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                      itemCount: _rows.length,
                      itemBuilder: (_, i) {
                        final r = _rows[i];
                        final visible = r['is_visible'] == true;
                        final comment = '${r['comment'] ?? ''}';
                        return Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: visible ? Colors.white : const Color(0xFFEEEEEE),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _names[(r['product_id'] as num).toInt()] ?? 'منتج محذوف',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: kPrimary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _fmtDate(r['created_at'] as String?),
                                    style: const TextStyle(fontSize: 11, color: kMuted),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  StarsRow(rating: (r['rating'] as num).toDouble(), size: 16),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text('${r['author_name']}')),
                                ],
                              ),
                              if (comment.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(comment, style: const TextStyle(height: 1.5)),
                              ],
                              Row(
                                children: [
                                  const Spacer(),
                                  Text(visible ? 'ظاهر' : 'مخفي'),
                                  Switch(value: visible, onChanged: (v) => _toggle(r, v)),
                                  IconButton(
                                    tooltip: 'حذف',
                                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                                    onPressed: () => _delete(r),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

// ============================================================
//  التوصيل: السعر الافتراضي + الولايات + البلديات
// ============================================================

Future<String?> _askFee(
  BuildContext context,
  String title,
  int? current, {
  bool allowDefault = true,
}) {
  final controller = TextEditingController(text: current == null ? '' : '$current');
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(hintText: 'مثال: 300'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('إلغاء'),
        ),
        if (allowDefault)
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(''),
            child: const Text('الافتراضي'),
          ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}

class AdminDeliveryScreen extends StatefulWidget {
  const AdminDeliveryScreen({super.key});

  @override
  State<AdminDeliveryScreen> createState() => _AdminDeliveryScreenState();
}

class _AdminDeliveryScreenState extends State<AdminDeliveryScreen> {
  List<Map<String, dynamic>> _rows = [];
  Map<int, int> _communeCounts = {};
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await db.from('delivery_wilayas').select().order('code');
      final cs = await db.from('delivery_communes').select('wilaya_code');
      _rows = List<Map<String, dynamic>>.from(rows);
      final counts = <int, int>{};
      for (final c in List<Map<String, dynamic>>.from(cs)) {
        final k = (c['wilaya_code'] as num).toInt();
        counts[k] = (counts[k] ?? 0) + 1;
      }
      _communeCounts = counts;
    } catch (_) {
      if (mounted) {
        _toast(context, 'تعذّر تحميل الولايات. هل نفّذتَ ملف delivery_zones.sql؟');
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _editDefault() async {
    final res = await _askFee(
      context,
      'السعر الافتراضي (د.ج)',
      deliveryFee.value,
      allowDefault: false,
    );
    if (res == null || !mounted) return;
    final value = int.tryParse(res) ?? 0;
    try {
      await db.from('settings').upsert({'key': 'delivery_fee', 'value': '$value'});
      deliveryFee.value = value;
      if (mounted) {
        setState(() {});
        _toast(context, 'تم حفظ السعر الافتراضي');
      }
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ. تحقق من الاتصال.');
    }
  }

  Future<void> _editFee(Map<String, dynamic> r) async {
    final res = await _askFee(
      context,
      'رسوم التوصيل: ${r['name']}',
      (r['fee'] as num?)?.toInt(),
    );
    if (res == null || !mounted) return;
    final fee = res.isEmpty ? null : int.tryParse(res);
    try {
      await db.from('delivery_wilayas').update({'fee': fee}).eq('code', r['code']);
      await _load();
      refreshData();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ');
    }
  }

  Future<void> _toggle(Map<String, dynamic> r, bool v) async {
    try {
      await db.from('delivery_wilayas').update({'is_active': v}).eq('code', r['code']);
      await _load();
      refreshData();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحديث الحالة');
    }
  }

  Future<void> _openCommunes(Map<String, dynamic> r) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AdminCommunesScreen(wilaya: r)),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _query.isEmpty
        ? _rows
        : _rows.where((r) => '${r['name']}'.contains(_query)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('رسوم التوصيل')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: Card(
                    elevation: 0,
                    color: kPrimarySoft,
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: ListTile(
                      leading: const Icon(Icons.delivery_dining, color: kPrimary),
                      title: const Text(
                        'السعر الافتراضي',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text('يُطبَّق على الولايات التي ليس لها سعر خاص'),
                      trailing: Text(
                        dzd(deliveryFee.value),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: kPrimary,
                        ),
                      ),
                      onTap: _editDefault,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: Card(
                    elevation: 0,
                    color: Colors.white,
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: ValueListenableBuilder<int>(
                      valueListenable: minDeliveryAmount,
                      builder: (context, minAmt, _) => ListTile(
                        leading: const Icon(Icons.shopping_bag_outlined, color: kPrimary),
                        title: const Text(
                          'الحد الأدنى للتوصيل',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: const Text('اتركه 0 لإلغاء الحد الأدنى'),
                        trailing: Text(
                          minAmt == 0 ? 'بلا حد' : dzd(minAmt),
                          style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary),
                        ),
                        onTap: () async {
                          final res = await _askFee(
                            context,
                            'الحد الأدنى للتوصيل (د.ج)',
                            minAmt,
                            allowDefault: false,
                          );
                          if (res == null || !mounted) return;
                          final v = int.tryParse(res) ?? 0;
                          try {
                            await db.from('settings').upsert({'key': 'min_delivery_amount', 'value': '$v'});
                            minDeliveryAmount.value = v;
                            if (mounted) {
                              setState(() {});
                              _toast(context, 'تم حفظ الحد الأدنى للتوصيل');
                            }
                          } catch (_) {
                            if (mounted) _toast(context, 'تعذّر الحفظ.');
                          }
                        },
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v.trim()),
                    decoration: InputDecoration(
                      hintText: 'ابحث عن ولاية...',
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
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: list.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 100),
                              Center(child: Text('لا توجد ولايات')),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                            itemCount: list.length,
                            itemBuilder: (_, i) {
                              final r = list[i];
                              final code = (r['code'] as num).toInt();
                              final fee = (r['fee'] as num?)?.toInt();
                              final n = _communeCounts[code] ?? 0;
                              final active = r['is_active'] == true;
                              return Card(
                                elevation: 0,
                                color: active ? Colors.white : const Color(0xFFEEEEEE),
                                surfaceTintColor: Colors.transparent,
                                margin: const EdgeInsets.symmetric(vertical: 3),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: kPrimarySoft,
                                    child: Text(
                                      '\u200E${_two(code)}\u200E',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: kPrimary,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    '${r['name']}',
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                  subtitle: Text(
                                    '${fee == null ? 'الافتراضي' : dzd(fee)}'
                                    '${n > 0 ? ' · $n بلدية' : ''}'
                                    '${active ? '' : ' · لا نوصّل إليها'}',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'البلديات',
                                        icon: const Icon(Icons.location_city_outlined),
                                        onPressed: () => _openCommunes(r),
                                      ),
                                      Switch(value: active, onChanged: (v) => _toggle(r, v)),
                                    ],
                                  ),
                                  onTap: () => _editFee(r),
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

class AdminCommunesScreen extends StatefulWidget {
  final Map<String, dynamic> wilaya;
  const AdminCommunesScreen({super.key, required this.wilaya});

  @override
  State<AdminCommunesScreen> createState() => _AdminCommunesScreenState();
}

class _AdminCommunesScreenState extends State<AdminCommunesScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  int get _code => (widget.wilaya['code'] as num).toInt();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await db
          .from('delivery_communes')
          .select()
          .eq('wilaya_code', _code)
          .order('name');
      _rows = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحميل البلديات');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggle(Map<String, dynamic> r, bool v) async {
    try {
      await db.from('delivery_communes').update({'is_active': v}).eq('id', r['id']);
      await _load();
      refreshData();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحديث الحالة');
    }
  }

  Future<void> _edit(Map<String, dynamic>? row) async {
    final isNew = row == null;
    final nameCtrl = TextEditingController(text: (row?['name'] ?? '') as String);
    final feeCtrl = TextEditingController(text: row?['fee'] == null ? '' : '${row!['fee']}');
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isNew ? 'إضافة بلديات' : 'تعديل البلدية'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                minLines: isNew ? 3 : 1,
                maxLines: isNew ? 8 : 1,
                decoration: InputDecoration(
                  labelText: isNew ? 'أسماء البلديات (كل بلدية في سطر)' : 'اسم البلدية',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: feeCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'رسوم التوصيل (د.ج)',
                  helperText: 'اتركه فارغًا لاستعمال سعر الولاية',
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (!isNew)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('delete'),
              child: const Text('حذف', style: TextStyle(color: Colors.red)),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    try {
      if (action == 'delete') {
        await db.from('delivery_communes').delete().eq('id', row!['id']);
      } else {
        final fee = int.tryParse(feeCtrl.text.trim());
        final names = nameCtrl.text
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList();
        if (names.isEmpty) {
          _toast(context, 'أدخل اسم البلدية');
          return;
        }
        if (isNew) {
          await db.from('delivery_communes').insert(<Map<String, dynamic>>[
            for (final n in names) {'wilaya_code': _code, 'name': n, 'fee': fee},
          ]);
        } else {
          await db
              .from('delivery_communes')
              .update({'name': names.first, 'fee': fee}).eq('id', row['id']);
        }
      }
      await _load();
      refreshData();
    } on PostgrestException catch (e) {
      if (mounted) {
        _toast(context, e.code == '23505' ? 'إحدى البلديات مضافة مسبقًا' : 'تعذّر الحفظ');
      }
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ. تحقق من الاتصال.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('بلديات ${widget.wilaya['name']}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(null),
        icon: const Icon(Icons.add),
        label: const Text('إضافة بلديات'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: const [
                        SizedBox(height: 90),
                        Center(
                          child: Text(
                            'لا توجد بلديات مضافة.\nسيُطبَّق سعر الولاية على كل طلباتها.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kMuted, height: 1.6),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                      itemCount: _rows.length,
                      itemBuilder: (_, i) {
                        final r = _rows[i];
                        final fee = (r['fee'] as num?)?.toInt();
                        final active = r['is_active'] == true;
                        return Card(
                          elevation: 0,
                          color: active ? Colors.white : const Color(0xFFEEEEEE),
                          surfaceTintColor: Colors.transparent,
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ListTile(
                            title: Text(
                              '${r['name']}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              '${fee == null ? 'سعر الولاية' : dzd(fee)}'
                              '${active ? '' : ' · مخفية'}',
                            ),
                            trailing: Switch(
                              value: active,
                              onChanged: (v) => _toggle(r, v),
                            ),
                            onTap: () => _edit(r),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

// ============================================================
//  البانرات والعروض الموسمية (أعلى الصفحة الرئيسية)
// ============================================================
String _bannerStatus(Map<String, dynamic> b) {
  if (b['is_active'] != true) return 'متوقف';
  final now = DateTime.now();
  final st = DateTime.tryParse('${b['starts_at'] ?? ''}')?.toLocal();
  final en = DateTime.tryParse('${b['ends_at'] ?? ''}')?.toLocal();
  if (st != null && st.isAfter(now)) return 'يبدأ ${_dateOnly(st)}';
  if (en != null && en.isBefore(now)) return 'انتهى ${_dateOnly(en)}';
  if (en != null) return 'ظاهر حتى ${_dateOnly(en)}';
  return 'ظاهر الآن';
}

class AdminBannersScreen extends StatefulWidget {
  const AdminBannersScreen({super.key});

  @override
  State<AdminBannersScreen> createState() => _AdminBannersScreenState();
}

class _AdminBannersScreenState extends State<AdminBannersScreen> {
  Future<void> _editWelcome() async {
    var text = welcomeMessage.value;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رسالة الترحيب'),
        content: TextFormField(
          initialValue: text,
          onChanged: (v) => text = v,
          maxLength: 80,
          decoration: const InputDecoration(helperText: 'اتركها فارغة لإخفاء الشريط'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (result == null) return;
    try {
      await db.from('settings').upsert({'key': 'welcome_message', 'value': result});
      welcomeMessage.value = result;
      if (mounted) _toast(context, 'تم حفظ رسالة الترحيب');
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحفظ. تحقق من الاتصال.');
    }
  }

  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await db.from('home_banners').select().order('sort_order').order('id');
      _rows = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر التحميل. هل نفّذتَ ملف home_banners.sql؟');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open([Map<String, dynamic>? row]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => BannerEditScreen(row: row)),
    );
    if (changed == true) _load();
  }

  Future<void> _toggle(Map<String, dynamic> r, bool v) async {
    try {
      await db.from('home_banners').update({'is_active': v}).eq('id', r['id']);
      await _load();
      refreshData();
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحديث الحالة');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('البانرات'),
        actions: [
          TextButton.icon(
            onPressed: _editWelcome,
            icon: const Icon(Icons.waving_hand_outlined),
            label: const Text('رسالة الترحيب'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(),
        icon: const Icon(Icons.add),
        label: const Text('إضافة بانر'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: const [
                        SizedBox(height: 90),
                        Center(
                          child: Text(
                            'لا توجد بانرات.\nيظهر البانر الافتراضي للمتجر حتى تضيف بانرًا.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kMuted, height: 1.6),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                      itemCount: _rows.length,
                      itemBuilder: (_, i) {
                        final r = _rows[i];
                        final colors = kBannerThemes[r['theme']] ?? kBannerThemes['pink']!;
                        final emoji = '${r['emoji'] ?? ''}'.trim();
                        final status = _bannerStatus(r);
                        return Card(
                          elevation: 0,
                          color: Colors.white,
                          surfaceTintColor: Colors.transparent,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ListTile(
                            leading: Container(
                              width: 46,
                              height: 46,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                gradient: LinearGradient(colors: colors),
                              ),
                              child: Text(
                                emoji.isEmpty ? '🎉' : emoji,
                                style: const TextStyle(fontSize: 22),
                              ),
                            ),
                            title: Text(
                              '${r['title']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(status),
                            trailing: Switch(
                              value: r['is_active'] == true,
                              onChanged: (v) => _toggle(r, v),
                            ),
                            onTap: () => _open(r),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

class BannerEditScreen extends StatefulWidget {
  final Map<String, dynamic>? row;
  const BannerEditScreen({super.key, this.row});

  @override
  State<BannerEditScreen> createState() => _BannerEditScreenState();
}

class _BannerEditScreenState extends State<BannerEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _subtitle;
  late final TextEditingController _emoji;
  late final TextEditingController _button;
  late final TextEditingController _code;
  late final TextEditingController _order;
  late String _theme;
  late String _category;
  late bool _active;
  DateTime? _start;
  DateTime? _end;
  bool _saving = false;

  bool get _isEdit => widget.row != null;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    _title = TextEditingController(text: (r?['title'] ?? '') as String);
    _subtitle = TextEditingController(text: (r?['subtitle'] ?? '') as String);
    _emoji = TextEditingController(text: (r?['emoji'] ?? '🎉') as String);
    _button = TextEditingController(text: (r?['button_label'] ?? '') as String);
    _code = TextEditingController(text: (r?['code'] ?? '') as String);
    _order = TextEditingController(text: r == null ? '0' : '${r['sort_order'] ?? 0}');
    _theme = (r?['theme'] as String?) ?? 'pink';
    if (!kBannerThemes.containsKey(_theme)) _theme = 'pink';
    _category = (r?['category'] as String?) ?? '';
    _active = r == null ? true : r['is_active'] == true;
    _start = DateTime.tryParse('${r?['starts_at'] ?? ''}')?.toLocal();
    _end = DateTime.tryParse('${r?['ends_at'] ?? ''}')?.toLocal();
  }

  @override
  void dispose() {
    _title.dispose();
    _subtitle.dispose();
    _emoji.dispose();
    _button.dispose();
    _code.dispose();
    _order.dispose();
    super.dispose();
  }

  Map<String, dynamic> _fields() => {
        'title': _title.text.trim(),
        'subtitle': _subtitle.text.trim(),
        'emoji': _emoji.text.trim().isEmpty ? '🎉' : _emoji.text.trim(),
        'theme': _theme,
        'button_label': _button.text.trim(),
        'category': _category,
        'code': _code.text.trim().toUpperCase(),
      };

  Future<void> _pickDate(bool isStart) async {
    final d = await showDatePicker(
      context: context,
      initialDate: (isStart ? _start : _end) ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime(2036),
    );
    if (d == null) return;
    setState(() {
      if (isStart) {
        _start = d;
      } else {
        _end = d;
      }
    });
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    if (_start != null && _end != null && _end!.isBefore(_start!)) {
      _toast(context, 'تاريخ النهاية قبل تاريخ البداية');
      return;
    }
    setState(() => _saving = true);
    final data = {
      ..._fields(),
      'starts_at': _start == null
          ? null
          : DateTime(_start!.year, _start!.month, _start!.day).toUtc().toIso8601String(),
      'ends_at': _end == null
          ? null
          : DateTime(_end!.year, _end!.month, _end!.day, 23, 59, 59)
              .toUtc()
              .toIso8601String(),
      'is_active': _active,
      'sort_order': int.tryParse(_order.text.trim()) ?? 0,
    };
    try {
      if (_isEdit) {
        await db.from('home_banners').update(data).eq('id', widget.row!['id']);
      } else {
        await db.from('home_banners').insert(data);
      }
      refreshData();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        _toast(context, 'تعذّر الحفظ. تحقق من الاتصال والصلاحيات.');
      }
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف البانر؟'),
        content: const Text('لا يمكن التراجع. يمكنك إيقافه بدل حذفه.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db.from('home_banners').delete().eq('id', widget.row!['id']);
      refreshData();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر الحذف');
    }
  }

  Widget _dateButton(String label, DateTime? value, bool isStart) {
    return Expanded(
      child: OutlinedButton.icon(
        onPressed: () => _pickDate(isStart),
        icon: const Icon(Icons.event, size: 18),
        label: Text(value == null ? label : '$label: ${_dateOnly(value)}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = categoriesNotifier.value.map((c) => c.name).toList();
    if (_category.isNotEmpty && !names.contains(_category)) names.add(_category);

    final preview = _fields();
    if ((preview['title'] as String).isEmpty) preview['title'] = 'عنوان البانر';

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'تعديل البانر' : 'بانر جديد'),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: 'حذف',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SizedBox(
              height: 212,
              child: HeroBannerCard(banner: preview, interactive: false),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _title,
              onChanged: (_) => setState(() {}),
              decoration: _decoration('العنوان', Icons.title),
              validator: (v) => (v ?? '').trim().isEmpty ? 'أدخل عنوان البانر' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _subtitle,
              onChanged: (_) => setState(() {}),
              decoration: _decoration('نص إضافي (اختياري)', Icons.notes),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _emoji,
              onChanged: (_) => setState(() {}),
              decoration: _decoration('الرمز التعبيري', Icons.emoji_emotions_outlined),
            ),
            const SizedBox(height: 14),
            const Text('اللون', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final e in kBannerThemes.entries)
                  GestureDetector(
                    onTap: () => setState(() => _theme = e.key),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: e.value),
                        border: Border.all(
                          color: _theme == e.key ? kBrown : Colors.transparent,
                          width: 3,
                        ),
                      ),
                      child: _theme == e.key
                          ? const Icon(Icons.check, color: Colors.white)
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _button,
              onChanged: (_) => setState(() {}),
              decoration: _decoration('نص الزر (اتركه فارغًا بلا زر)', Icons.smart_button_outlined),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _category,
              isExpanded: true,
              decoration: _decoration('القسم الذي يفتحه الزر', Icons.category_outlined),
              items: [
                const DropdownMenuItem(value: '', child: Text('كل المنتجات')),
                for (final n in names) DropdownMenuItem(value: n, child: Text(n)),
              ],
              onChanged: (v) => setState(() => _category = v ?? ''),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _code,
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.characters,
              decoration: _decoration('كود خصم يظهر على البانر (اختياري)', Icons.local_offer_outlined),
            ),
            const SizedBox(height: 16),
            const Text('فترة العرض (اختياري)', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                _dateButton('من', _start, true),
                const SizedBox(width: 8),
                _dateButton('إلى', _end, false),
                if (_start != null || _end != null)
                  IconButton(
                    tooltip: 'مسح التواريخ',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() {
                      _start = null;
                      _end = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _order,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: _decoration('الترتيب (الأصغر يظهر أولًا)', Icons.sort),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('مفعّل'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  تقرير المبيعات
// ============================================================
class SalesReportScreen extends StatelessWidget {
  final List<Map<String, dynamic>> orders;
  const SalesReportScreen({super.key, required this.orders});

  Widget _tile(String title, Iterable<Map<String, dynamic>> rows) {
    final total = rows.fold<int>(0, (s, r) => s + ((r['total'] ?? 0) as num).toInt());
    return Card(
      elevation: 0,
      color: Colors.white,
      child: ListTile(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('عدد الطلبات: ${rows.length}'),
        trailing: Text(
          dzd(total),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimary),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final valid = orders.where((r) => r['status'] != 'cancelled').toList();
    DateTime? date(Map<String, dynamic> r) =>
        DateTime.tryParse('${r['created_at'] ?? ''}')?.toLocal();
    final month = valid.where((r) {
      final d = date(r);
      return d != null && d.year == now.year && d.month == now.month;
    }).toList();
    final today = month.where((r) => date(r)!.day == now.day).toList();

    final sold = <String, int>{};
    for (final r in month) {
      for (final it in (r['items'] as List?) ?? const []) {
        final name = '${(it as Map)['name']}';
        sold[name] = (sold[name] ?? 0) + ((it['qty'] ?? 0) as num).toInt();
      }
    }
    final top = sold.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(title: const Text('تقرير المبيعات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _tile('اليوم', today),
          _tile('هذا الشهر', month),
          _tile('آخر ${orders.length} طلب', valid),
          const SizedBox(height: 16),
          const Text('الأكثر طلبًا هذا الشهر', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (top.isEmpty) const Text('لا توجد بيانات بعد'),
          for (final e in top.take(5))
            ListTile(dense: true, title: Text(e.key), trailing: Text('${e.value}')),
          const SizedBox(height: 8),
          const Text(
            'المبالغ تشمل كل الطلبات غير الملغاة، مع رسوم التوصيل.',
            style: TextStyle(fontSize: 12, color: kMuted),
          ),
        ],
      ),
    );
  }
}
