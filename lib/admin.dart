import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart';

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
        return AdminHome(
          onLogout: () async {
            final nav = Navigator.of(context);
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

  Future<void> _editFee(BuildContext context) async {
    final controller = TextEditingController(text: '${deliveryFee.value}');
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سعر التوصيل (د.ج)'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(hintText: 'مثال: 300'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(int.tryParse(controller.text) ?? 0),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (value == null || !context.mounted) return;
    try {
      await db.from('settings').upsert({'key': 'delivery_fee', 'value': '$value'});
      deliveryFee.value = value;
      if (context.mounted) _toast(context, 'تم حفظ سعر التوصيل');
    } catch (_) {
      if (context.mounted) _toast(context, 'تعذّر الحفظ. تحقق من الاتصال.');
    }
  }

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
            subtitle: 'إضافة وتعديل وحذف وإخفاء المنتجات والصور',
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
            icon: Icons.delivery_dining_outlined,
            title: 'سعر التوصيل',
            subtitle: 'الحالي: ${dzd(deliveryFee.value)}',
            onTap: () => _editFee(context),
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
                              '${active ? '' : ' · مخفي'}',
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
  late final TextEditingController _emoji;
  late String _category;
  late String _unit;
  late String _color;
  late bool _active;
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
    _emoji = TextEditingController(text: (r?['emoji'] ?? '🍰') as String);
    _category = (r?['category'] as String?) ?? categories.first.name;
    _unit = (r?['unit'] as String?) ?? _units.first;
    if (_unit.isEmpty) _unit = _units.first;
    _color = (r?['color'] as String?) ?? _palette.first;
    _active = r == null ? true : r['is_active'] == true;
    _images = ((r?['images'] as List?) ?? const []).map((e) => e.toString()).toList();
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _price.dispose();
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
    final data = {
      'name': _name.text.trim(),
      'category': _category,
      'description': _desc.text.trim(),
      'price': int.parse(_price.text.trim()),
      'unit': _unit,
      'emoji': emoji,
      'color': _color,
      'images': _images,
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
  // علامات LRM تمنع انقلاب ترتيب الأرقام في الواجهة العربية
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
          .limit(300);
      _rows = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحميل الطلبات');
    }
    if (mounted) setState(() => _loading = false);
  }

  int _count(String status) => _rows.where((r) => r['status'] == status).length;

  @override
  Widget build(BuildContext context) {
    final list = _filter == 'all'
        ? _rows
        : _rows.where((r) => r['status'] == _filter).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('الطلبات')),
      body: Column(
        children: [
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
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '\u200E${r['code']}\u200E · ${dzd((r['total'] as num).toInt())}'
                                      '\n${_fmtDate(r['created_at'] as String?)}',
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
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _status = (widget.row['status'] ?? 'new') as String;
  }

  Future<void> _setStatus(String s) async {
    if (s == _status || _busy) return;
    setState(() => _busy = true);
    try {
      await db.from('orders').update({'status': s}).eq('id', widget.row['id']);
      if (mounted) setState(() => _status = s);
    } catch (_) {
      if (mounted) _toast(context, 'تعذّر تحديث الحالة');
    }
    if (mounted) setState(() => _busy = false);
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
            Text(
              _fmtDate(r['created_at'] as String?),
              style: const TextStyle(color: kMuted, fontSize: 12),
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
            ],
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('ملاحظات: $notes'),
            ],
          ]),
          _card([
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
        ],
      ),
    );
  }
}
