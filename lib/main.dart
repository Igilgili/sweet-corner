import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import 'zones.dart';
import 'presence.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:geolocator/geolocator.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin.dart';
import 'extras.dart';
import 'live.dart';
import 'reviews.dart';
import 'tracking.dart';
import 'events.dart';
import 'bell.dart';
import 'push.dart';
import 'pro_tools.dart';
import 'support_chat.dart';

// ============================================================
//  الإعدادات: عدّل هذه القيم فقط
// ============================================================
const String kStoreName = 'ركن الحلويات';
String currentAppVersion = '0.0.0';

/// رقم واتساب المحل بالصيغة الدولية، بدون + وبدون مسافات.
/// مثال لرقم جزائري: 213550123456
const String kWhatsAppNumber = '213666919458';

/// الربط مع Supabase (من Project Settings > API)
const String kSupabaseUrl = 'https://dorzgxpkwqerrekvjlow.supabase.co';
/// ضع هنا المفتاح العام anon public فقط. لا تضع أبدًا مفتاح service_role.
const String kSupabaseAnonKey = 'sb_publishable_MpbVJbW2SYmerVD645dV0A_yiCtfDro';

const Color kPrimary = Color(0xFFC2185B);
const Color kPrimarySoft = Color(0xFFFCE4EC);
const Color kCream = Color(0xFFFFF8F1);
const Color kBrown = Color(0xFF4E342E);
const Color kMuted = Color(0xFF8D6E63);
const Color kWhatsApp = Color(0xFF25D366);

// حالة مشتركة بسيطة: التبويب الحالي والقسم المختار
final ValueNotifier<int> tabIndex = ValueNotifier<int>(0);
final ValueNotifier<String> categoryFilter = ValueNotifier<String>('الكل');

// ============================================================
//  النماذج والبيانات
// ============================================================
class Category {
  final String name;
  final String emoji;
  const Category(this.name, this.emoji);

  factory Category.fromMap(Map<String, dynamic> m) =>
      Category(m['name'] as String, (m['emoji'] ?? '🍰') as String);
}

/// الأقسام الافتراضية: تُستعمل فقط إن تعذّر تحميل الأقسام من قاعدة البيانات
const List<Category> _defaultCategories = [
  Category('تقليدية', '🍪'),
  Category('عصرية', '🍰'),
  Category('كيك وتارت', '🎂'),
  Category('مناسبات', '🎁'),
  Category('مرطبات', '🧃'),
];

final ValueNotifier<List<Category>> categoriesNotifier =
    ValueNotifier<List<Category>>(_defaultCategories);
List<Category> get categories => categoriesNotifier.value;

class Product {
  final int id;
  final String name;
  final String category;
  final String desc;
  final int price; // بالدينار الجزائري
  final String unit;
  final String emoji;
  final Color color;
  final String? image; // الصورة الرئيسية (رابط أو مسار assets)
  final List<String> images; // كل الصور (حتى 5)
  final bool inStock; // false = نفدت الكمية
  final int? stock; // الكمية المتوفرة، null = بدون عدّ

  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.desc,
    required this.price,
    required this.unit,
    required this.emoji,
    required this.color,
    this.image,
    this.images = const [],
    this.inStock = true,
    this.stock,
  });

  factory Product.fromMap(Map<String, dynamic> m) {
    final images = (m['images'] as List?)?.map((e) => e.toString()).toList() ?? <String>[];
    return Product(
      id: (m['id'] as num).toInt(),
      name: m['name'] as String,
      category: m['category'] as String,
      desc: (m['description'] ?? '') as String,
      price: (m['price'] as num).toInt(),
      unit: (m['unit'] ?? '') as String,
      emoji: (m['emoji'] ?? '🍰') as String,
      color: _hexToColor(m['color'] as String?),
      image: images.isNotEmpty ? images.first : null,
      images: images,
      inStock: m['in_stock'] != false,
      stock: (m['stock_quantity'] as num?)?.toInt(),
    );
  }
}

Color _hexToColor(String? hex) {
  final h = (hex ?? '').replaceAll('#', '');
  final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
  return Color(v ?? 0xFFFFE0B2);
}

/// بيانات تجريبية تُعرض فقط إن تعذّر الاتصال بقاعدة البيانات
const List<Product> _demoProducts = [
  Product(
    id: 1,
    name: 'قلب اللوز',
    category: 'تقليدية',
    desc: 'حلوى جزائرية أصيلة من السميد واللوز المطحون، معطّرة بماء الزهر ومغطاة بالسكر الناعم.',
    price: 2400,
    unit: 'للكيلو',
    emoji: '🍪',
    color: Color(0xFFFFE0B2),
    image: 'assets/images/qalb_louz.jpg',
  ),
  Product(
    id: 2,
    name: 'بقلاوة',
    category: 'تقليدية',
    desc: 'طبقات رقيقة من العجين المقرمش محشوة بالمكسرات ومسقية بالعسل.',
    price: 2800,
    unit: 'للكيلو',
    emoji: '🥮',
    color: Color(0xFFFFECB3),
    image: 'assets/images/baklawa.jpg',
  ),
  Product(
    id: 3,
    name: 'مقروط اللوز',
    category: 'تقليدية',
    desc: 'مقروط مقلي محشو بعجينة اللوز ومغموس في العسل، من أشهر حلويات الأعياد.',
    price: 2200,
    unit: 'للكيلو',
    emoji: '🍯',
    color: Color(0xFFFFE082),
    image: 'assets/images/makroud.jpg',
  ),
  Product(
    id: 4,
    name: 'غريبة بالجوز',
    category: 'تقليدية',
    desc: 'غريبة هشّة تذوب في الفم بحشوة الجوز، تُقدَّم مع الشاي والقهوة.',
    price: 2000,
    unit: 'للكيلو',
    emoji: '🍪',
    color: Color(0xFFD7CCC8),
    image: 'assets/images/ghribia.jpg',
  ),
  Product(
    id: 5,
    name: 'ماكرون',
    category: 'عصرية',
    desc: 'ماكرون فرنسي بنكهات متنوعة: فانيليا، فراولة، شوكولاتة وفستق.',
    price: 150,
    unit: 'للقطعة',
    emoji: '🍬',
    color: Color(0xFFF8BBD0),
    image: 'assets/images/macaron.jpg',
  ),
  Product(
    id: 6,
    name: 'ميلفاي',
    category: 'عصرية',
    desc: 'طبقات من العجين المقرمش مع كريمة الفانيليا الغنية.',
    price: 300,
    unit: 'للقطعة',
    emoji: '🍰',
    color: Color(0xFFFFF3E0),
    image: 'assets/images/mille_feuille.jpg',
  ),
  Product(
    id: 7,
    name: 'تارت الفواكه',
    category: 'كيك وتارت',
    desc: 'قاعدة زبدة مقرمشة بكريمة الباتيسير وفواكه موسمية طازجة.',
    price: 450,
    unit: 'للقطعة',
    emoji: '🥧',
    color: Color(0xFFFFCCBC),
    image: 'assets/images/fruit_tart.jpg',
  ),
  Product(
    id: 8,
    name: 'كيكة الشوكولاتة',
    category: 'كيك وتارت',
    desc: 'كيكة شوكولاتة غنية بطبقات الكريمة، مناسبة لأعياد الميلاد (حوالي 8 أشخاص).',
    price: 3500,
    unit: 'للكيكة',
    emoji: '🎂',
    color: Color(0xFFBCAAA4),
    image: 'assets/images/chocolate_cake.jpg',
  ),
  Product(
    id: 9,
    name: 'علبة حلويات الأعراس',
    category: 'مناسبات',
    desc: 'علبة فاخرة تجمع تشكيلة من الحلويات التقليدية والعصرية للأعراس والمناسبات.',
    price: 4500,
    unit: 'للعلبة',
    emoji: '🎁',
    color: Color(0xFFE1BEE7),
    image: 'assets/images/wedding_box.jpg',
  ),
  Product(
    id: 10,
    name: 'عصير طبيعي',
    category: 'مرطبات',
    desc: 'عصير فواكه طازج بدون إضافات، حسب فاكهة اليوم.',
    price: 400,
    unit: 'للكأس',
    emoji: '🧃',
    color: Color(0xFFC8E6C9),
    image: 'assets/images/juice.jpg',
  ),
  Product(
    id: 11,
    name: 'ميلك شيك',
    category: 'مرطبات',
    desc: 'ميلك شيك كثيف بنكهات الفانيليا والشوكولاتة والفراولة.',
    price: 500,
    unit: 'للكأس',
    emoji: '🥤',
    color: Color(0xFFB3E5FC),
    image: 'assets/images/milkshake.jpg',
  ),
];

final ValueNotifier<List<Product>> productsNotifier =
    ValueNotifier<List<Product>>(_demoProducts);
List<Product> get products => productsNotifier.value;

// ============================================================
//  السلة
// ============================================================
class CartLine {
  final Product product;
  final int qty;
  const CartLine(this.product, this.qty);
  int get total => product.price * qty;
}

class Cart extends ChangeNotifier {
  final Map<int, Product> _products = {};
  final Map<int, int> _items = {};

  bool get isEmpty => _items.isEmpty;

  int get count => _items.values.fold<int>(0, (a, b) => a + b);

  List<CartLine> get lines =>
      _items.entries.map((e) => CartLine(_products[e.key]!, e.value)).toList();

  int get total => lines.fold<int>(0, (sum, l) => sum + l.total);

  void add(Product p, [int qty = 1]) {
    _products[p.id] = p;
    _items[p.id] = (_items[p.id] ?? 0) + qty;
    notifyListeners();
  }

  void decrease(Product p) {
    final q = (_items[p.id] ?? 0) - 1;
    if (q <= 0) {
      _items.remove(p.id);
      _products.remove(p.id);
    } else {
      _items[p.id] = q;
    }
    notifyListeners();
  }

  void remove(Product p) {
    _items.remove(p.id);
    _products.remove(p.id);
    notifyListeners();
  }

  void clear() {
    _items.clear();
    _products.clear();
    notifyListeners();
  }
}

final Cart cart = Cart();

// ============================================================
//  قاعدة البيانات (Supabase)
// ============================================================
bool cloudReady = false;
final ValueNotifier<int> deliveryFee = ValueNotifier<int>(0);
final ValueNotifier<String> welcomeMessage = ValueNotifier<String>(kWelcomeMessage);
final ValueNotifier<int> prepDays = ValueNotifier<int>(1); // مهلة التحضير بالأيام
final ValueNotifier<bool> storeIsOpen = ValueNotifier<bool>(true);
final ValueNotifier<int> minDeliveryAmount = ValueNotifier<int>(0);
final ValueNotifier<String> latestAppVersion = ValueNotifier<String>('');
final ValueNotifier<String> latestApkUrl = ValueNotifier<String>('');

// ---------- مناطق التوصيل (الولايات والبلديات) ----------
class Wilaya {
  final int code;
  final String name;
  final int? fee; // null = السعر الافتراضي
  const Wilaya(this.code, this.name, this.fee);

  factory Wilaya.fromMap(Map<String, dynamic> m) =>
      Wilaya((m['code'] as num).toInt(), m['name'] as String, (m['fee'] as num?)?.toInt());
}

class Commune {
  final int id;
  final int wilayaCode;
  final String name;
  final int? fee; // null = سعر الولاية
  const Commune(this.id, this.wilayaCode, this.name, this.fee);

  factory Commune.fromMap(Map<String, dynamic> m) => Commune(
        (m['id'] as num).toInt(),
        (m['wilaya_code'] as num).toInt(),
        m['name'] as String,
        (m['fee'] as num?)?.toInt(),
      );
}

final ValueNotifier<List<Wilaya>> wilayasNotifier = ValueNotifier<List<Wilaya>>([]);
final ValueNotifier<List<Commune>> communesNotifier = ValueNotifier<List<Commune>>([]);

String? wilayaName(int? code) {
  for (final w in wilayasNotifier.value) {
    if (w.code == code) return w.name;
  }
  return null;
}

String? communeName(int? id) {
  for (final c in communesNotifier.value) {
    if (c.id == id) return c.name;
  }
  return null;
}

/// رسوم التوصيل: سعر البلدية، ثم سعر الولاية، ثم السعر الافتراضي.
/// (للعرض فقط: الخادم يحسب السعر النهائي في place_order)
int feeFor(int? wilayaCode, int? communeId) {
  for (final c in communesNotifier.value) {
    if (c.id == communeId && c.fee != null) return c.fee!;
  }
  for (final w in wilayasNotifier.value) {
    if (w.code == wilayaCode && w.fee != null) return w.fee!;
  }
  return deliveryFee.value;
}

SupabaseClient get db => Supabase.instance.client;

Future<void> initCloud() async {
  try {
    await Supabase.initialize(url: kSupabaseUrl, anonKey: kSupabaseAnonKey);
    cloudReady = true;
  } catch (_) {
    cloudReady = false;
  }
}

// ---------- أكواد الخصم ----------
final ValueNotifier<List<Map<String, dynamic>>> offersNotifier =
    ValueNotifier<List<Map<String, dynamic>>>([]);

// ---------- بانرات الصفحة الرئيسية ----------
final ValueNotifier<List<Map<String, dynamic>>> bannersNotifier =
    ValueNotifier<List<Map<String, dynamic>>>([]);

const Map<String, List<Color>> kBannerThemes = {
  'pink': [Color(0xFFC2185B), Color(0xFFFF7043)],
  'purple': [Color(0xFF6A1B9A), Color(0xFFEC407A)],
  'green': [Color(0xFF2E7D32), Color(0xFF9CCC65)],
  'blue': [Color(0xFF1565C0), Color(0xFF4DD0E1)],
  'brown': [Color(0xFF4E342E), Color(0xFFD7A86E)],
  'gold': [Color(0xFFE65100), Color(0xFFFFB300)],
};

class DiscountState extends ChangeNotifier {
  String code = '';
  int amount = 0;
  String message = '';
  bool loading = false;

  bool get applied => code.isNotEmpty && amount > 0;

  List<Map<String, dynamic>> _payload() =>
      cart.lines.map((l) => {'id': l.product.id, 'qty': l.qty}).toList();

  Future<Map<String, dynamic>> _calc(String c) async {
    final r = await db.rpc('calc_discount', params: {'p_code': c, 'p_items': _payload()});
    return Map<String, dynamic>.from(r as Map);
  }

  Future<void> apply(String input) async {
    final c = input.trim();
    if (c.isEmpty) return;
    if (cart.isEmpty) {
      message = 'السلة فارغة';
      notifyListeners();
      return;
    }
    if (!cloudReady) {
      message = 'تطبيق الخصم يحتاج اتصالًا بالإنترنت';
      notifyListeners();
      return;
    }
    loading = true;
    message = '';
    notifyListeners();
    try {
      final r = await _calc(c);
      if (r['ok'] == true) {
        code = c.toUpperCase();
        amount = (r['amount'] as num).toInt();
      } else {
        code = '';
        amount = 0;
      }
      message = (r['message'] ?? '') as String;
    } catch (_) {
      code = '';
      amount = 0;
      message = 'تعذّر التحقق من الكود. تحقق من الاتصال.';
    }
    loading = false;
    notifyListeners();
  }

  /// إعادة حساب الخصم عند تغيّر محتوى السلة
  Future<void> refresh() async {
    if (code.isEmpty) return;
    if (cart.isEmpty) {
      clear();
      return;
    }
    try {
      final r = await _calc(code);
      if (r['ok'] == true) {
        amount = (r['amount'] as num).toInt();
      } else {
        code = '';
        amount = 0;
        message = (r['message'] ?? '') as String;
      }
    } catch (_) {
      // نبقي على آخر قيمة محسوبة
    }
    notifyListeners();
  }

  void clear() {
    code = '';
    amount = 0;
    message = '';
    loading = false;
    notifyListeners();
  }
}

final DiscountState discount = DiscountState();

/// مجموع السلة بعد الخصم (دون التوصيل)
int get payableSubtotal => cart.total - (discount.applied ? discount.amount : 0);

bool _offerIsLive(Map<String, dynamic> o) {
  if (o['show_on_home'] != true || o['is_active'] != true) return false;
  final now = DateTime.now();
  final start = DateTime.tryParse('${o['starts_at'] ?? ''}');
  final end = DateTime.tryParse('${o['ends_at'] ?? ''}');
  if (start != null && start.isAfter(now)) return false;
  if (end != null && end.isBefore(now)) return false;
  final max = o['max_uses'];
  if (max is num && ((o['used_count'] ?? 0) as num) >= max) return false;
  return true;
}

/// تحميل المنتجات وسعر التوصيل من قاعدة البيانات
Future<void> refreshData() async {
  if (!cloudReady) return;
  try {
    final rows = await db.from('products').select().eq('is_active', true).order('id');
    productsNotifier.value = rows.map<Product>((m) => Product.fromMap(m)).toList();
    final sRows = await db.from('settings').select();
    for (final s in List<Map<String, dynamic>>.from(sRows)) {
      final k = '${s['key']}';
      final v = '${s['value'] ?? ''}';
      if (k == 'delivery_fee') deliveryFee.value = int.tryParse(v) ?? 0;
      if (k == 'is_store_open') storeIsOpen.value = v.toLowerCase() != 'false';
      if (k == 'min_delivery_amount') minDeliveryAmount.value = int.tryParse(v) ?? 0;
      if (k == 'latest_version') latestAppVersion.value = v.trim();
      if (k == 'apk_url') latestApkUrl.value = v.trim();
      if (k == 'welcome_message') welcomeMessage.value = v.trim();
      if (k == 'prep_days') prepDays.value = int.tryParse(v) ?? 1;
    }
  } catch (_) {
    // نبقي على آخر بيانات محمّلة (أو التجريبية) إذا فشل الاتصال
  }
  try {
    final rows = await db
        .from('categories')
        .select()
        .eq('is_active', true)
        .order('sort_order')
        .order('id');
    categoriesNotifier.value =
        List<Map<String, dynamic>>.from(rows).map(Category.fromMap).toList();
  } catch (_) {
    // نبقي على الأقسام الحالية إن لم يكن جدول الأقسام جاهزًا بعد
  }
  try {
    final w = await db.from('delivery_wilayas').select().eq('is_active', true).order('code');
    final c = await db.from('delivery_communes').select().eq('is_active', true).order('name');
    wilayasNotifier.value =
        List<Map<String, dynamic>>.from(w).map(Wilaya.fromMap).toList();
    communesNotifier.value =
        List<Map<String, dynamic>>.from(c).map(Commune.fromMap).toList();
  } catch (_) {
    // بلا مناطق إن لم يكن جدول التوصيل جاهزًا: يبقى السعر الواحد القديم
  }
  try {
    final rows = await db.from('discounts').select().order('id');
    offersNotifier.value =
        List<Map<String, dynamic>>.from(rows).where(_offerIsLive).toList();
  } catch (_) {
    // لا عروض إن لم يكن جدول الخصومات جاهزًا بعد
  }
  try {
    final rows = await db
        .from('home_banners')
        .select()
        .eq('is_active', true)
        .order('sort_order')
        .order('id');
    final now = DateTime.now();
    bannersNotifier.value = List<Map<String, dynamic>>.from(rows).where((b) {
      final st = DateTime.tryParse('${b['starts_at'] ?? ''}');
      final en = DateTime.tryParse('${b['ends_at'] ?? ''}');
      if (st != null && st.isAfter(now)) return false;
      if (en != null && en.isBefore(now)) return false;
      return true;
    }).toList();
  } catch (_) {
    // بلا بانرات إن لم يكن الجدول جاهزًا: يظهر البانر الافتراضي
  }
  await loadRatings();
}

/// إنشاء الطلب على الخادم (الأسعار والتوصيل والخصم تُحسب هناك). يعيد null عند الفشل.
Future<Map<String, dynamic>?> placeOrder({
  required String code,
  required String name,
  required String phone,
  required DeliveryMethod method,
  required String address,
  required String notes,
  int? wilayaCode,
  int? communeId,
  DateTime? neededDate,
}) async {
  if (!cloudReady) return null;
  try {
    final r = await db.rpc('place_order', params: {
      'p_code': code,
      'p_name': name,
      'p_phone': phone,
      'p_method': method == DeliveryMethod.delivery ? 'delivery' : 'pickup',
      'p_address': address,
      'p_notes': notes,
      'p_needed_date': neededDate == null ? null : isoDate(neededDate),
      'p_wilaya_code': wilayaCode,
      'p_commune_id': communeId,
      'p_items': cart.lines.map((l) => {'id': l.product.id, 'qty': l.qty}).toList(),
      'p_discount_code': discount.applied ? discount.code : '',
    });
    return Map<String, dynamic>.from(r as Map);
  } catch (_) {
    return null;
  }
}

// ============================================================
//  دوال مساعدة
// ============================================================
String isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String dzd(int value) {
  final formatted = value.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]},',
      );
  return '‎$formatted‎ د.ج';
}

/// تصحيح صيغة العدد في السلة (قطعة واحدة / قطعتان / 4 قطع)
String formatCartCount(int count) {
  if (count == 0) return 'السلة فارغة';
  if (count == 1) return 'قطعة واحدة';
  if (count == 2) return 'قطعتان';
  if (count >= 3 && count <= 10) return '$count قطع';
  return '$count قطعة';
}

Future<bool> openWhatsApp(ScaffoldMessengerState messenger, String message) async {
  void toast(String text) {
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  if (kWhatsAppNumber.contains('X')) {
    toast('عيّن رقم واتساب المحل في الثابت kWhatsAppNumber داخل ملف main.dart');
    return false;
  }
  final uri = Uri.parse('https://wa.me/$kWhatsAppNumber?text=${Uri.encodeComponent(message)}');
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) toast('تعذّر فتح واتساب. تأكد من تثبيته على الهاتف.');
    return ok;
  } catch (_) {
    toast('تعذّر فتح واتساب. تأكد من تثبيته على الهاتف.');
    return false;
  }
}

enum DeliveryMethod { pickup, delivery }

String buildOrderMessage({
  required String code,
  required String name,
  required String phone,
  required DeliveryMethod method,
  required String address,
  required String notes,
  DateTime? neededDate,
  required int subtotal,
  required int fee,
  required int discountAmount,
  required String discountCode,
  required int total,
}) {
  final b = StringBuffer();
  b.writeln('السلام عليكم، طلب جديد من تطبيق $kStoreName 🍰');
  b.writeln('رقم الطلب: $code');
  b.writeln();
  for (final l in cart.lines) {
    b.writeln('• ${l.product.name} × ${l.qty} = ${dzd(l.total)}');
  }
  b.writeln();
  b.writeln('المجموع الفرعي: ${dzd(subtotal)}');
  if (discountAmount > 0) b.writeln('الخصم ($discountCode): -${dzd(discountAmount)}');
  if (method == DeliveryMethod.delivery) b.writeln('رسوم التوصيل: ${dzd(fee)}');
  b.writeln('الإجمالي: ${dzd(total)}');
  b.writeln('طريقة الاستلام: ${method == DeliveryMethod.delivery ? 'توصيل' : 'استلام من المحل'}');
  if (neededDate != null) b.writeln('تاريخ الاستلام: ${isoDate(neededDate)}');
  b.writeln('الاسم: $name');
  b.writeln('الهاتف: $phone');
  if (method == DeliveryMethod.delivery) b.writeln('العنوان: $address');
  if (notes.isNotEmpty) b.writeln('ملاحظات: $notes');
  return b.toString();
}

// ============================================================
//  التطبيق
// ============================================================
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadLang();
  try {
    currentAppVersion = (await PackageInfo.fromPlatform()).version;
  } catch (_) {
    currentAppVersion = '999.0.0';
  }
  await initCloud();
  cart.addListener(() => discount.refresh());
  runApp(const SweetCornerApp());
  if (cloudReady) startPresence();
  LiveSync.start(); // تحميل البيانات من السحابة وتحديثها تلقائيًا + حفظ السلة والمفضلة
}

class SweetCornerApp extends StatelessWidget {
  const SweetCornerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: pushMessengerKey,
      navigatorKey: pushNavigatorKey,
      title: kStoreName,
      debugShowCheckedModeBanner: false,
      locale: Locale(appLang.value),
      supportedLocales: const [Locale('ar'), Locale('fr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kPrimary),
        scaffoldBackgroundColor: kCream,
        chipTheme: ChipThemeData(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          side: const BorderSide(color: Color(0x22000000)),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: kPrimarySoft,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: kCream,
          surfaceTintColor: Colors.transparent,
          foregroundColor: kBrown,
          centerTitle: true,
          titleTextStyle: TextStyle(
            color: kPrimary,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      home: const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const List<String> _titles = [kStoreName, 'المنتجات', 'سلة المشتريات', 'طلباتي'];

  @override
  void initState() {
    super.initState();
    tabIndex.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppUpdateChecker.listen(context);
    });
  }


  @override
  void dispose() {
    tabIndex.removeListener(_onTabChanged);
    super.dispose();
  }

  void _onTabChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // زر الرجوع يعيد إلى الرئيسية قبل الخروج من التطبيق
      canPop: tabIndex.value == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) tabIndex.value = 0;
      },
      child: Scaffold(
      drawer: const _AppDrawer(),
      appBar: AppBar(
        title: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AdminGate()),
          ),
          child: Text(_titles[tabIndex.value]),
        ),
        actions: [
          const BellButton(),
          IconButton(
            tooltip: 'طلبية مناسبة'.tr,
            icon: const Icon(Icons.celebration_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const EventOrderScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: tabIndex.value,
              children: const [
                HomeScreen(),
                ProductsScreen(),
                CartScreen(),
                MyOrdersScreen(),
              ],
            ),
          ),
          if (tabIndex.value < 2) const _CartBar(),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: cart,
        builder: (context, _) => NavigationBar(
          backgroundColor: Colors.white,
          indicatorColor: kPrimarySoft,
          selectedIndex: tabIndex.value,
          onDestinationSelected: (i) => tabIndex.value = i,
          destinations: [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home, color: kPrimary),
              label: 'الرئيسية'.tr,
            ),
            NavigationDestination(
              icon: Icon(Icons.cake_outlined),
              selectedIcon: Icon(Icons.cake, color: kPrimary),
              label: 'المنتجات'.tr,
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: cart.count > 0,
                label: Text('${cart.count}'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: cart.count > 0,
                label: Text('${cart.count}'),
                child: const Icon(Icons.shopping_cart, color: kPrimary),
              ),
              label: 'السلة'.tr,
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long, color: kPrimary),
              label: 'طلباتي'.tr,
            ),
          ],
        ),
      ),
    ));
  }
}

// ============================================================
//  عناصر مشتركة
// ============================================================
// النص الافتراضي، ويمكن تغييره من لوحة الإدارة
const String kWelcomeMessage = '🎉 أهلًا بكم في ركن الحلويات، نتمنى لكم تسوقًا ممتعًا 🍰';

/// شريط ترحيب متحرك
class _WelcomeTicker extends StatefulWidget {
  final String text;
  const _WelcomeTicker(this.text);

  @override
  State<_WelcomeTicker> createState() => _WelcomeTickerState();
}

class _WelcomeTickerState extends State<_WelcomeTicker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  )..repeat();

  late final Animation<Offset> _slide = TweenSequence<Offset>([
    TweenSequenceItem(tween: Tween(begin: const Offset(-1, 0), end: Offset.zero), weight: 15),
    TweenSequenceItem(tween: ConstantTween(Offset.zero), weight: 70),
    TweenSequenceItem(tween: Tween(begin: Offset.zero, end: const Offset(1, 0)), weight: 15),
  ]).animate(_controller);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: kPrimarySoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: SlideTransition(
        position: _slide,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              widget.text,
              style: const TextStyle(fontWeight: FontWeight.bold, color: kBrown),
            ),
          ),
        ),
      ),
    );
  }
}

/// أيقونات مواقع التواصل أسفل الصفحة الرئيسية
class _SocialLinks extends StatelessWidget {
  const _SocialLinks();

  static const _links = [
    ('فيسبوك', Icons.facebook, Color(0xFF1877F2), 'https://www.facebook.com/share/1Kj1KJjShX/'),
    ('تيك توك', Icons.music_note, Color(0xFF000000),
        'https://www.tiktok.com/@gateaux.jijel?_r=1&_t=ZP-9CdYZhXYhfa'),
    ('إنستغرام', Icons.camera_alt, Color(0xFFC13584), 'https://www.instagram.com/lhlwyt79/'),
  ];

  Future<void> _open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر فتح الرابط')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const _SectionTitle('تابعنا'),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final (name, icon, color, url) in _links)
              Column(
                children: [
                  IconButton.filled(
                    tooltip: name,
                    style: IconButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: Colors.white,
                    ),
                    iconSize: 28,
                    icon: Icon(icon),
                    onPressed: () => _open(context, url),
                  ),
                  Text(name, style: const TextStyle(fontSize: 12, color: kMuted)),
                ],
              ),
            Column(
              children: [
                IconButton.filled(
                  tooltip: 'موقعنا'.tr,
                  style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7D32), foregroundColor: Colors.white),
                  iconSize: 28,
                  icon: const Icon(Icons.location_on),
                  onPressed: () => openShopLocation(context),
                ),
                const Text('موقعنا', style: TextStyle(fontSize: 12, color: kMuted)),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// بطاقة اختصار في الصفحة الرئيسية
class _HomeAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Widget Function() screen;
  const _HomeAction(this.icon, this.label, this.screen);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen())),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
            child: Column(
              children: [
                Icon(icon, color: kPrimary, size: 28),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600, color: kBrown),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// شريط سريع للسلة أسفل الرئيسية والمنتجات
class _CartBar extends StatelessWidget {
  const _CartBar();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        if (cart.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: () => tabIndex.value = 2,
            child: Row(
              children: [
                const Icon(Icons.shopping_bag_outlined),
                const SizedBox(width: 8),
                Expanded(child: Text('عرض السلة (${cart.count})')),
                Text(dzd(cart.total), style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// القائمة الجانبية
class _AppDrawer extends StatelessWidget {
  const _AppDrawer();

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    Widget tab(IconData icon, String title, int index) => ListTile(
          leading: Icon(icon, color: kPrimary),
          title: Text(title),
          selected: tabIndex.value == index,
          onTap: () {
            navigator.pop();
            tabIndex.value = index;
          },
        );

    Widget page(IconData icon, String title, Widget Function() screen) => ListTile(
          leading: Icon(icon, color: kPrimary),
          title: Text(title),
          onTap: () {
            navigator.pop();
            navigator.push(MaterialPageRoute(builder: (_) => screen()));
          },
        );

    return Drawer(
      backgroundColor: kCream,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(color: kPrimarySoft),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ClipOval(
                  child: Image.asset(
                    'assets/images/logo.png',
                    width: 80,
                    height: 80,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Text('🍰', style: TextStyle(fontSize: 56)),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  kStoreName,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kBrown),
                ),
              ],
            ),
          ),
          tab(Icons.home_outlined, 'الرئيسية', 0),
          tab(Icons.cake_outlined, 'المنتجات', 1),
          tab(Icons.shopping_cart_outlined, 'السلة', 2),
          tab(Icons.receipt_long_outlined, 'طلباتي', 3),
          const Divider(),
          page(Icons.celebration_outlined, 'طلبية مناسبة', () => const EventOrderScreen()),
          page(Icons.calculate_outlined, 'حاسبة المناسبات', () => const EventCalculatorScreen()),
          page(Icons.inventory_2_outlined, 'علبة مشكلة', () => const BoxMixScreen()),
          page(Icons.auto_awesome, 'المساعد الذكي', () => const SweetAssistantScreen()),
          page(Icons.forum_outlined, 'دردشة مع الإدارة', () => const SupportChatScreen()),
          page(Icons.card_giftcard, 'بطاقة الولاء', () => const LoyaltyScreen()),
          Builder(
            builder: (context) => ListTile(
              leading: const Icon(Icons.location_on, color: kPrimary),
              title: const Text('موقعنا'),
              onTap: () => openShopLocation(context),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.language, color: kPrimary),
            title: Text(appLang.value == 'ar' ? 'Français' : 'العربية'),
            onTap: toggleLang,
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text('الإصدار $currentAppVersion',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: kMuted)),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.chat, color: kWhatsApp),
            title: const Text('تواصل عبر واتساب'),
            onTap: () {
              navigator.pop();
              openWhatsApp(messenger, 'السلام عليكم، لدي استفسار');
            },
          ),
          ValueListenableBuilder<String>(
            valueListenable: latestApkUrl,
            builder: (context, url, _) => url.isEmpty
                ? const SizedBox.shrink()
                : ListTile(
                    leading: const Icon(Icons.share_outlined, color: kPrimary),
                    title: const Text('شارك التطبيق'),
                    onTap: () {
                      navigator.pop();
                      Share.share('حمّل تطبيق $kStoreName:\n$url');
                    },
                  ),
          ),
          const SizedBox(height: 12),
          const _SocialLinks(),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kBrown),
    );
  }
}

class ProductVisual extends StatelessWidget {
  final Product product;
  final double radius;
  final double emojiSize;

  const ProductVisual({
    super.key,
    required this.product,
    this.radius = 16,
    this.emojiSize = 56,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Text(product.emoji, style: TextStyle(fontSize: emojiSize)),
    );
    final img = product.image;
    Widget child;
    if (img == null || img.isEmpty) {
      child = fallback;
    } else if (img.startsWith('http')) {
      child = Image.network(
        img,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => fallback,
      );
    } else {
      child = Image.asset(
        img,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => fallback,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(color: product.color, child: child),
    );
  }
}

class ProductCard extends StatelessWidget {
  final Product product;
  const ProductCard({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shadowColor: Colors.black26,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.all(4),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        onLongPress: () => showProductShare(context, product),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ProductDetailScreen(product: product)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // الصورة تملأ أعلى البطاقة كاملًا
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ProductVisual(product: product, radius: 0),
                  FavHeart(product: product),
                    if (!product.inStock)
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xB3FFFFFF),
                          borderRadius: BorderRadius.zero,
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'نفدت الكمية',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text(
                product.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: kBrown),
              ),
            ),
            if (product.stock != null && product.inStock)
              Text('المتوفر: ${product.stock}',
                  style: const TextStyle(fontSize: 11, color: kPrimary)),
            if (product.unit.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(product.unit, style: const TextStyle(fontSize: 12, color: kMuted)),
              ),
            RatingBadge(productId: product.id),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        dzd(product.price),
                        style: const TextStyle(
                            fontSize: 17, color: kPrimary, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _CardQuantity(product: product),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// زر الإضافة، ويتحول إلى عداد بعد إضافة المنتج
class _CardQuantity extends StatelessWidget {
  final Product product;
  const _CardQuantity({required this.product});

  Widget _round(IconData icon, String tip, VoidCallback? onTap) {
    return IconButton.filled(
      tooltip: tip,
      iconSize: 18,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      icon: Icon(icon),
      onPressed: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        var qty = 0;
        for (final l in cart.lines) {
          if (l.product.id == product.id) qty = l.qty;
        }
        final add = product.inStock ? () => cart.add(product) : null;
        if (qty == 0) return _round(Icons.add_shopping_cart, 'أضف إلى السلة', add);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _round(Icons.remove, 'إنقاص', () => cart.decrease(product)),
            SizedBox(
              width: 26,
              child: Text('$qty',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            _round(Icons.add, 'زيادة', add),
          ],
        );
      },
    );
  }
}

// ============================================================
//  الشاشة الرئيسية
// ============================================================
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([productsNotifier, categoriesNotifier]),
      builder: (context, _) => RefreshIndicator(
        onRefresh: refreshData,
        child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: storeIsOpen,
          builder: (context, open, _) {
            if (open) return const SizedBox.shrink();
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: const Row(
                children: [
                  Icon(Icons.store_mall_directory_outlined, color: Colors.red),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'نعتذر، المحل متوقف عن استقبال الطلبات مؤقتًا وسنعود قريبًا.',
                      style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        // الرسالة الفارغة تخفي الشريط
        ValueListenableBuilder<String>(
          valueListenable: welcomeMessage,
          builder: (context, text, _) => text.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _WelcomeTicker(text),
                ),
        ),
        // البانر (من لوحة الإدارة، أو الافتراضي)
        const _HeroBanners(),
        const _SweetOfDay(),
        const SizedBox(height: 22),

        // الأقسام
        const _SectionTitle('الأقسام'),
        const SizedBox(height: 12),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final c = categories[i];
              return InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  categoryFilter.value = c.name;
                  tabIndex.value = 1;
                },
                child: Container(
                  width: 92,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(c.emoji, style: const TextStyle(fontSize: 30)),
                      const SizedBox(height: 6),
                      Text(
                        c.name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: kBrown,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),

        const FavoritesSection(),
        const SizedBox(height: 4),
        Row(
          children: [
            _HomeAction(Icons.calculate_outlined, 'حاسبة المناسبات',
                () => const EventCalculatorScreen()),
            const SizedBox(width: 8),
            _HomeAction(Icons.inventory_2_outlined, 'علبة مشكلة', () => const BoxMixScreen()),
            const SizedBox(width: 8),
            _HomeAction(Icons.auto_awesome, 'المساعد الذكي', () => const SweetAssistantScreen()),
          ],
        ),
        const SizedBox(height: 14),
        const _OffersSection(),

        // منتجات مميزة
        const _SectionTitle('منتجات مميزة'),
        const SizedBox(height: 8),
        SizedBox(
          height: 250,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final p in products.take(6))
                SizedBox(width: 165, child: ProductCard(product: p)),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // طلبية خاصة
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: kPrimarySoft,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'طلبيات خاصة للأعراس والمناسبات 🎉',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kBrown),
              ),
              const SizedBox(height: 6),
              const Text(
                'أخبرنا بمناسبتك وعدد الأشخاص وسنجهّز لك ما يناسبك.',
                style: TextStyle(color: kMuted),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: kWhatsApp,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => openWhatsApp(
                  ScaffoldMessenger.of(context),
                  'السلام عليكم، أرغب في طلبية خاصة لمناسبة. هل يمكنكم مساعدتي؟',
                ),
                icon: const Icon(Icons.chat),
                label: const Text('تواصل عبر واتساب'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const _SocialLinks(),
      ],
    )));
  }
}

// ============================================================
//  شاشة المنتجات
// ============================================================
/// يوحّد الحروف العربية المتشابهة حتى يكون البحث أسهل
String _normalize(String text) => text
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي');

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  String _sort = 'default';
  Map<int, double> _scores = {};

  @override
  void initState() {
    super.initState();
    categoriesNotifier.addListener(_onCategories);
  }

  /// ترتيب يراعي متوسط التقييم وعدد المقيّمين معًا
  Future<void> _loadScores() async {
    try {
      final rows = await db.from('reviews').select('product_id,rating').eq('is_visible', true);
      final sum = <int, double>{};
      final count = <int, int>{};
      for (final r in rows) {
        final id = (r['product_id'] as num).toInt();
        sum[id] = (sum[id] ?? 0) + (r['rating'] as num).toDouble();
        count[id] = (count[id] ?? 0) + 1;
      }
      if (!mounted) return;
      setState(() {
        _scores = {for (final id in sum.keys) id: (sum[id]! + 9) / (count[id]! + 3)};
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تحميل التقييمات')),
        );
      }
    }
  }

  void _onCategories() {
    // إن حُذف القسم المختار نرجع إلى "الكل"
    if (categoryFilter.value != 'الكل' &&
        !categories.any((c) => c.name == categoryFilter.value)) {
      categoryFilter.value = 'الكل';
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    categoriesNotifier.removeListener(_onCategories);
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final names = ['الكل', ...categories.map((c) => c.name)];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (v) => setState(() => _query = v.trim()),
            decoration: InputDecoration(
              hintText: 'ابحث عن حلوى...'.tr,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: ValueListenableBuilder<String>(
            valueListenable: categoryFilter,
            builder: (context, selected, _) => ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final n in names)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(n),
                      selected: selected == n,
                      onSelected: (_) => categoryFilter.value = n,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _sort,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                icon: const Icon(Icons.sort, color: kPrimary),
                items: const [
                  DropdownMenuItem(value: 'default', child: Text('الترتيب الافتراضي')),
                  DropdownMenuItem(value: 'best', child: Text('⭐ أفضل الحلويات')),
                  DropdownMenuItem(value: 'cheap', child: Text('💰 السعر: من الأرخص')),
                  DropdownMenuItem(value: 'expensive', child: Text('💎 السعر: من الأغلى')),
                ],
                onChanged: (v) {
                  setState(() => _sort = v ?? 'default');
                  if (_sort == 'best') _loadScores();
                },
              ),
            ),
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: Listenable.merge([categoryFilter, productsNotifier]),
            builder: (context, _) {
              final selected = categoryFilter.value;
              final list = products.where((p) {
                final okCategory = selected == 'الكل' || p.category == selected;
                final okQuery = _query.isEmpty || _normalize(p.name).contains(_normalize(_query));
                return okCategory && okQuery;
              }).toList();
              if (_sort == 'cheap') list.sort((a, b) => a.price.compareTo(b.price));
              if (_sort == 'expensive') list.sort((a, b) => b.price.compareTo(a.price));
              if (_sort == 'best') {
                list.sort((a, b) => (_scores[b.id] ?? 0).compareTo(_scores[a.id] ?? 0));
              }
              if (list.isEmpty) {
                return const Center(
                  child: Text('لا توجد منتجات مطابقة', style: TextStyle(color: kMuted)),
                );
              }
              return RefreshIndicator(
                onRefresh: refreshData,
                child: GridView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 220,
                  childAspectRatio: 0.70,
                ),
                itemCount: list.length,
                itemBuilder: (_, i) => ProductCard(product: list[i]),
              ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ============================================================
//  تفاصيل المنتج
// ============================================================
class ProductDetailScreen extends StatefulWidget {
  final Product product;
  const ProductDetailScreen({super.key, required this.product});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  int _qty = 1;

  void _addToCart() {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    cart.add(widget.product, _qty);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text('تمت إضافة $_qty × ${widget.product.name} إلى السلة'),
        action: SnackBarAction(
          label: 'عرض السلة'.tr,
          onPressed: () {
            nav.popUntil((route) => route.isFirst);
            tabIndex.value = 2;
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return Scaffold(
      appBar: AppBar(
        title: Text(p.name),
        actions: [
          IconButton(
            tooltip: 'مشاركة'.tr,
            icon: const Icon(Icons.share_outlined),
            onPressed: () => showProductShare(context, p),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SizedBox(
            height: p.images.isEmpty ? 200 : 300,
            child: p.images.length > 1
                ? ProductGallery(product: p)
                : ProductVisual(product: p, radius: 26, emojiSize: 110),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Chip(
              label: Text(p.category),
              backgroundColor: kPrimarySoft,
              side: BorderSide.none,
            ),
          ),
          Text(
            p.name,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: kBrown),
          ),
          const SizedBox(height: 6),
          Text(
            '${dzd(p.price)}  ·  ${p.unit}${p.stock == null ? '' : '  ·  المتوفر: ${p.stock}'}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimary),
          ),
          const SizedBox(height: 14),
          Text(
            p.desc,
            style: const TextStyle(fontSize: 15, height: 1.6, color: kMuted),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              const Text(
                'الكمية',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kBrown),
              ),
              const Spacer(),
              IconButton.outlined(
                onPressed: (p.inStock && _qty > 1) ? () => setState(() => _qty--) : null,
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '$_qty',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton.outlined(
                onPressed: (p.inStock && _qty < 50) ? () => setState(() => _qty++) : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (products.any((o) => o.category == p.category && o.id != p.id)) ...[
            const _SectionTitle('قد يعجبك أيضًا'),
            const SizedBox(height: 8),
            SizedBox(
              height: 250,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final o in products
                      .where((o) => o.category == p.category && o.id != p.id)
                      .take(6))
                    SizedBox(width: 165, child: ProductCard(product: o)),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          ReviewsSection(product: p),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: p.inStock ? _addToCart : null,
            icon: const Icon(Icons.add_shopping_cart),
            label: Text(p.inStock
                ? 'أضف إلى السلة  •  ${dzd(p.price * _qty)}'
                : 'نفدت الكمية'),
          ),
        ),
      ),
    );
  }
}

// ============================================================
//  السلة
// ============================================================
class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إفراغ السلة'),
        content: const Text('هل تريد حذف جميع المنتجات من السلة؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف الكل'),
          ),
        ],
      ),
    );
    if (ok == true) cart.clear();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([cart, discount]),
      builder: (context, _) {
        if (cart.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🛒', style: TextStyle(fontSize: 64)),
                const SizedBox(height: 12),
                const Text(
                  'سلتك فارغة',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kBrown),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    categoryFilter.value = 'الكل';
                    tabIndex.value = 1;
                  },
                  child: const Text('تصفّح المنتجات'),
                ),
              ],
            ),
          );
        }

        final lines = cart.lines;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 0),
              child: Row(
                children: [
                  Text(
                    formatCartCount(cart.count),
                    style: const TextStyle(color: kMuted, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _confirmClear(context),
                    icon: const Icon(Icons.delete_sweep_outlined),
                    label: const Text('إفراغ السلة'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                itemCount: lines.length,
                itemBuilder: (_, i) => _CartLineTile(line: lines[i]),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(color: Color(0x1F000000), blurRadius: 12, offset: Offset(0, -2)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _DiscountBox(),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('المجموع', style: TextStyle(fontSize: 17, color: kBrown)),
                      const Spacer(),
                      Text(
                        dzd(payableSubtotal),
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                          color: kPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const CheckoutScreen()),
                    ),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('إتمام الطلب'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CartLineTile extends StatelessWidget {
  final CartLine line;
  const _CartLineTile({required this.line});

  @override
  Widget build(BuildContext context) {
    final p = line.product;
    return Card(
      elevation: 0,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            SizedBox(
              width: 70,
              height: 70,
              child: ProductVisual(product: p, radius: 14, emojiSize: 34),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold, color: kBrown),
                  ),
                  Text(
                    '${dzd(p.price)} ${p.unit}',
                    style: const TextStyle(fontSize: 12, color: kMuted),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      IconButton.outlined(
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () => cart.decrease(p),
                        icon: const Icon(Icons.remove),
                      ),
                      SizedBox(
                        width: 30,
                        child: Text(
                          '${line.qty}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton.outlined(
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () => cart.add(p),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'حذف'.tr,
                  onPressed: () {
                    final qty = cart.lines.firstWhere((l) => l.product.id == p.id).qty;
                    final messenger = ScaffoldMessenger.of(context);
                    cart.remove(p);
                    messenger.clearSnackBars();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('حُذف ${p.name}'),
                        action: SnackBarAction(label: 'تراجع'.tr, onPressed: () => cart.add(p, qty)),
                      ),
                    );
                  },
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
                Text(
                  dzd(line.total),
                  style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  تأكيد الطلب عبر واتساب
// ============================================================
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _notes = TextEditingController();
  DeliveryMethod _method = DeliveryMethod.pickup;
  bool _sending = false;
  DateTime? _neededDate;
  int? _wilaya = kJijel;
  int? _commune; // 0 = بلدية أخرى (غير مدرجة)
  bool _remembered = false; // بيانات الزبون محفوظة من طلب سابق
  String? _mapLink; // موقع الزبون للتوصيل
  bool _locating = false;

  Future<void> _getLocation() async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        say('فعّل خدمة الموقع (GPS) ثم حاول من جديد');
      } else {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          say('لم يُسمح للتطبيق بالوصول إلى الموقع');
        } else {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 20),
            ),
          );
          if (mounted) {
            setState(() => _mapLink =
                'https://maps.google.com/?q=${pos.latitude.toStringAsFixed(6)},${pos.longitude.toStringAsFixed(6)}');
          }
        }
      }
    } catch (_) {
      say('تعذّر تحديد الموقع، حاول من جديد');
    }
    if (mounted) setState(() => _locating = false);
  }

  @override
  void initState() {
    super.initState();
    _loadCustomer();
  }

  Future<void> _loadCustomer() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!mounted || _name.text.isNotEmpty || _phone.text.isNotEmpty) return;
      setState(() {
        _name.text = p.getString('customer_name') ?? '';
        _phone.text = p.getString('customer_phone') ?? '';
        _address.text = p.getString('customer_address') ?? '';
        _remembered = _name.text.isNotEmpty && _phone.text.isNotEmpty;
        final w = p.getInt('customer_wilaya');
        if (wilayasNotifier.value.any((x) => x.code == w)) {
          _wilaya = kJijel;
          final c = p.getInt('customer_commune');
          if (c == 0 || _communes.any((x) => x.id == c)) _commune = c;
        }
      });
    } catch (_) {}
  }

  Future<void> _saveCustomer() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('customer_name', _name.text.trim());
      await p.setString('customer_phone', _phone.text.trim());
      if (_isDelivery) {
        await p.setString('customer_address', _address.text.trim());
        if (_wilaya != null) await p.setInt('customer_wilaya', _wilaya!);
        if (_commune != null) await p.setInt('customer_commune', _commune!);
      }
    } catch (_) {}
  }

  bool get _isDelivery => _method == DeliveryMethod.delivery;
  bool get _needsZone => wilayasNotifier.value.isNotEmpty;
  List<Commune> get _communes =>
      communesNotifier.value.where((c) => c.wilayaCode == _wilaya).toList();
  int? get _communeId => (_commune == null || _commune == 0) ? null : _commune;
  int get _fee {
    if (!_isDelivery) return 0;
    if (_needsZone && _wilaya == null) return 0;
    return feeFor(_wilaya, _communeId);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day + prepDays.value);
    final d = await showDatePicker(
      context: context,
      locale: const Locale('fr'),
      initialDate: _neededDate == null || _neededDate!.isBefore(first) ? first : _neededDate!,
      firstDate: first,
      lastDate: DateTime(now.year, now.month, now.day + 90),
    );
    if (d != null && mounted) setState(() => _neededDate = d);
  }

  InputDecoration _dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  Future<void> _submit() async {
    if (!storeIsOpen.value) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('عذرًا، المحل متوقف عن استقبال الطلبات مؤقتًا.')),
      );
      return;
    }
    if (_isDelivery && minDeliveryAmount.value > 0 && payableSubtotal < minDeliveryAmount.value) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('الحد الأدنى للتوصيل هو ${dzd(minDeliveryAmount.value)}. يمكنك اختيار الاستلام من المحل أو إضافة منتجات أخرى.'),
        ),
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final neededDate = _neededDate;
    try {
      if (await heartbeat(_phone.text.trim())) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذّر تأكيد الطلب. يرجى التواصل مع المحل.')));
        setState(() => _sending = false);
        return;
      }
      final full = neededDate != null &&
          await db.rpc('day_is_full', params: {'d': isoDate(neededDate)}) == true;
      if (!mounted) return;
      if (full) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('هذا اليوم محجوز بالكامل، اختر تاريخًا آخر')),
        );
        return;
      }
    } catch (_) {
      // لم يُنفّذ ملف SQL بعد أو لا يوجد اتصال: نتابع
    }
    if (!mounted) return;
    final today = DateTime.now();
    if (neededDate != null && neededDate.isBefore(DateTime(today.year, today.month, today.day + prepDays.value))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('نحتاج ${prepDays.value} يوم على الأقل للتحضير، اختر تاريخًا آخر')),
      );
      return;
    }
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final soldOut = cart.lines
        .where((l) => products.any((x) => x.id == l.product.id && !x.inStock))
        .map((l) => l.product.name)
        .toList();
    if (soldOut.isNotEmpty) {
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(content: Text('نفدت الكمية: ${soldOut.join('، ')}. احذفه من السلة لإكمال الطلب.')),
      );
      return;
    }
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final address = _address.text.trim();
    final notes = _notes.text.trim();
    var fullAddress = address;
    if (_isDelivery && _needsZone) {
      final parts = <String>['ولاية ${wilayaName(_wilaya) ?? ''}'];
      final cn = communeName(_communeId);
      if (cn != null) parts.add('بلدية $cn');
      parts.add(address);
      fullAddress = parts.join('، ');
    }
    if (_isDelivery && _mapLink != null) fullAddress = '$fullAddress\n📍 $_mapLink';
    final code = 'SC-${DateTime.now().millisecondsSinceEpoch % 1000000}';

    // قيم محلية تُستعمل فقط إن تعذّر الوصول إلى الخادم
    final localSubtotal = cart.total;
    final localFee = _fee;
    final localDiscount = discount.applied ? discount.amount : 0;
    final localDiscountCode = discount.applied ? discount.code : '';

    setState(() => _sending = true);
    final res = await placeOrder(
      code: code,
      name: name,
      phone: phone,
      method: _method,
      address: fullAddress,
      notes: notes,
      wilayaCode: _isDelivery ? _wilaya : null,
      communeId: _isDelivery ? _communeId : null,
      neededDate: neededDate,
    );
    if (res != null && res['ok'] == false) {
      // رفض الخادم الطلب (مثلًا نفدت كمية منتج): لا نفتح واتساب
      messenger.clearSnackBars();
      messenger.showSnackBar(SnackBar(content: Text('${res['message']}')));
      if (mounted) setState(() => _sending = false);
      refreshData();
      return;
    }
    final saved = res != null;
    if (saved) await MyOrders.add(code, phone);
    final subtotal = (res?['subtotal'] as num?)?.toInt() ?? localSubtotal;
    final fee = (res?['delivery_fee'] as num?)?.toInt() ?? localFee;
    final disc = (res?['discount'] as num?)?.toInt() ?? localDiscount;
    final dcode = (res?['discount_code'] as String?) ?? localDiscountCode;
    final total = (res?['total'] as num?)?.toInt() ?? (subtotal - disc + fee);

    final message = buildOrderMessage(
      code: code,
      name: name,
      phone: phone,
      method: _method,
      address: fullAddress,
      notes: notes,
      neededDate: neededDate,
      subtotal: subtotal,
      fee: fee,
      discountAmount: disc,
      discountCode: dcode,
      total: total,
    );
    final ok = await openWhatsApp(messenger, message);
    if (!saved && !ok) {
      if (mounted) setState(() => _sending = false);
      return;
    }
    await _saveCustomer();
    cart.clear();
    discount.clear();
    nav.popUntil((route) => route.isFirst);
    tabIndex.value = 0;
    showDialog<void>(
      context: nav.context,
      builder: (ctx) => AlertDialog(
        content: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.celebration, size: 90, color: kPrimary),
              const SizedBox(height: 10),
              Text(saved ? 'تم تأكيد طلبك بنجاح' : 'أرسل الرسالة في واتساب لإتمام طلبك',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('حسنًا'))],
      ),
    );
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(saved
            ? 'تم تسجيل طلبك رقم $code'
            : 'تم فتح واتساب، اضغط على إرسال لإتمام طلبك'),
        action: saved
            ? SnackBarAction(
                label: 'تتبّع الطلب'.tr,
                onPressed: () => tabIndex.value = 3,
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lines = cart.lines;
    return Scaffold(
      appBar: AppBar(title: const Text('تأكيد الطلب')),
      // زر الإرسال ثابت أسفل الشاشة مع الإجمالي
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              backgroundColor: kWhatsApp,
              foregroundColor: Colors.white,
            ),
            onPressed: _sending ? null : _submit,
            icon: _sending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send),
            label: Text(_sending
                ? 'جارٍ الإرسال...'
                : (_isDelivery && _needsZone && _wilaya == null)
                    ? 'إرسال الطلب عبر واتساب'
                    : 'إرسال عبر واتساب  •  ${dzd(payableSubtotal + _fee)}'),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const _SectionTitle('طريقة الاستلام'),
            const SizedBox(height: 10),
            SegmentedButton<DeliveryMethod>(
              segments: const [
                ButtonSegment(
                  value: DeliveryMethod.pickup,
                  label: Text('من المحل'),
                  icon: Icon(Icons.storefront_outlined),
                ),
                ButtonSegment(
                  value: DeliveryMethod.delivery,
                  label: Text('توصيل'),
                  icon: Icon(Icons.delivery_dining_outlined),
                ),
              ],
              selected: {_method},
              onSelectionChanged: (s) => setState(() => _method = s.first),
            ),
            const SizedBox(height: 22),
            const _SectionTitle('بياناتك'),
            const SizedBox(height: 10),
            if (_remembered)
              Card(
                elevation: 0,
                color: Colors.white,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(Icons.verified_user_outlined, color: kPrimary),
                  title: Text(_name.text),
                  subtitle: Text('\u200E${_phone.text}\u200E'),
                  trailing: TextButton(
                    onPressed: () => setState(() => _remembered = false),
                    child: const Text('تعديل'),
                  ),
                ),
              )
            else ...[
            TextFormField(
              controller: _name,
              textInputAction: TextInputAction.next,
              decoration: _dec('الاسم الكامل', Icons.person_outline),
              validator: (v) =>
                  (v == null || v.trim().length < 2) ? 'أدخل اسمك'.tr : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: _dec('رقم الهاتف', Icons.phone_outlined).copyWith(hintText: '06XXXXXXXX'),
              validator: (v) {
                final digits = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                return RegExp(r'^(0|213|00213)[567][0-9]{8}$').hasMatch(digits)
                    ? null
                    : 'أدخل رقم هاتف محمول صحيح، مثال: 0661234567';
              },
            ),
            const SizedBox(height: 12),
            ],
            if (_method == DeliveryMethod.delivery) ...[
              if (_needsZone) ...[
                if (_wilaya != null && _communes.isNotEmpty) ...[
                  DropdownButtonFormField<int>(
                    key: ValueKey('commune-$_wilaya'),
                    value: _commune,
                    isExpanded: true,
                    menuMaxHeight: 360,
                    decoration: _dec('الحي (جيجل)', Icons.location_city_outlined),
                    items: [
                      for (final c in _communes)
                        DropdownMenuItem(value: c.id, child: Text(c.name)),
                      const DropdownMenuItem(value: 0, child: Text('حي آخر')),
                    ],
                    onChanged: (v) => setState(() => _commune = v),
                    validator: (v) => v == null ? 'اختر الحي'.tr : null,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
              TextFormField(
                controller: _address,
                textInputAction: TextInputAction.next,
                decoration: _dec('عنوان التوصيل', Icons.location_on_outlined),
                validator: (v) =>
                    (v == null || v.trim().length < 5) ? 'أدخل عنوان التوصيل'.tr : null,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _locating ? null : _getLocation,
                icon: Icon(_mapLink == null ? Icons.my_location : Icons.check_circle),
                label: Text(_locating
                    ? 'جارٍ تحديد الموقع...'
                    : _mapLink == null
                        ? '📍 أرسل موقعي (اختياري)'
                        : 'تم تحديد موقعك، اضغط للتحديث'),
              ),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              onPressed: _pickDate,
              icon: const Icon(Icons.event),
              label: Text(_neededDate == null
                  ? 'تاريخ الاستلام (اختياري)'
                  : 'تاريخ الاستلام: ${isoDate(_neededDate!)}'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              decoration: _dec('ملاحظات (اختياري)', Icons.edit_note),
            ),
            const SizedBox(height: 22),
            const _SectionTitle('ملخص الطلب'),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  for (final l in lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(child: Text('${l.product.name} × ${l.qty}')),
                          Text(dzd(l.total)),
                        ],
                      ),
                    ),
                  if (_method == DeliveryMethod.delivery)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          const Expanded(child: Text('رسوم التوصيل')),
                          Text(_needsZone && _wilaya == null ? 'اختر الولاية'.tr : dzd(_fee)),
                        ],
                      ),
                    ),
                  if (discount.applied)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'الخصم (${discount.code})',
                              style: const TextStyle(color: Color(0xFF2E7D32)),
                            ),
                          ),
                          Text(
                            '-${dzd(discount.amount)}',
                            style: const TextStyle(color: Color(0xFF2E7D32)),
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      const Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.bold)),
                      const Spacer(),
                      Text(
                        (_isDelivery && _needsZone && _wilaya == null)
                            ? '${dzd(payableSubtotal)} + التوصيل'
                            : dzd(payableSubtotal + _fee),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: kPrimary,
                        ),
                      ),
                    ],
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
//  معرض صور المنتج (عند وجود أكثر من صورة)
// ============================================================
class ProductGallery extends StatefulWidget {
  final Product product;
  const ProductGallery({super.key, required this.product});

  @override
  State<ProductGallery> createState() => _ProductGalleryState();
}

class _ProductGalleryState extends State<ProductGallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final imgs = widget.product.images;
    return Stack(
      children: [
        PageView.builder(
          itemCount: imgs.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (_, i) => ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: ColoredBox(
              color: widget.product.color,
              child: Image.network(
                imgs[i],
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                errorBuilder: (_, __, ___) => Center(
                  child: Text(widget.product.emoji, style: const TextStyle(fontSize: 110)),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 10,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < imgs.length; i++)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _page ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _page ? kPrimary : Colors.white,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================
//  العروض في الصفحة الرئيسية + خانة كود الخصم في السلة
// ============================================================
class _OffersSection extends StatelessWidget {
  const _OffersSection();

  String _codeSubtitle(Map<String, dynamic> o) {
    final code = '${o['code']}';
    var t = 'استخدم الكود: ‎$code‎';
    final ends = DateTime.tryParse('${o['ends_at'] ?? ''}')?.toLocal();
    if (ends != null) {
      t += '  (حتى ‎${ends.year}/${ends.month}/${ends.day}‎)';
    }
    return t;
  }

  String _offerTitle(Map<String, dynamic> o) {
    final customTitle = '${o['title'] ?? ''}'.trim();
    if (customTitle.isNotEmpty) return customTitle;
    final v = (o['value'] as num).toInt();
    final off = o['type'] == 'percent' ? '$v%' : dzd(v);
    return 'استفد من خصم $off الآن!';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: offersNotifier,
      builder: (context, offers, _) {
        if (offers.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionTitle('العروض والتخفيضات'),
            const SizedBox(height: 8),
            for (final o in offers)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: kPrimarySoft,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: ListTile(
                  leading: const Text('🎉', style: TextStyle(fontSize: 28)),
                  title: Text(
                    _offerTitle(o),
                    style: const TextStyle(fontWeight: FontWeight.bold, color: kBrown),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_codeSubtitle(o)),
                      _Countdown(end: DateTime.tryParse('${o['ends_at'] ?? ''}')),
                    ],
                  ),
                  trailing: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: '${o['code']}'));
                      final m = ScaffoldMessenger.of(context);
                      m.clearSnackBars();
                      m.showSnackBar(
                        SnackBar(
                          content: Text('تم نسخ الكود ${o['code']} بنجاح'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 15, color: kPrimary),
                    label: const Text(
                      'نسخ',
                      style: TextStyle(color: kPrimary, fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: kPrimary, width: 1.2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 14),
          ],
        );
      },
    );
  }
}

class _DiscountBox extends StatefulWidget {
  const _DiscountBox();

  @override
  State<_DiscountBox> createState() => _DiscountBoxState();
}

class _DiscountBoxState extends State<_DiscountBox> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: discount,
      builder: (context, _) {
        if (discount.applied) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.local_offer, color: Color(0xFF2E7D32), size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'الكود ${discount.code}: -${dzd(discount.amount)}',
                    style: const TextStyle(
                      color: Color(0xFF2E7D32),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    _controller.clear();
                    discount.clear();
                  },
                  child: const Text('إزالة'),
                ),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      hintText: 'كود الخصم'.tr,
                      isDense: true,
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
                  onPressed: discount.loading ? null : () => discount.apply(_controller.text),
                  child: discount.loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('تطبيق'),
                ),
              ],
            ),
            if (discount.message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  discount.message,
                  style: const TextStyle(fontSize: 12, color: Colors.red),
                ),
              ),
          ],
        );
      },
    );
  }
}


// ============================================================
//  بانر الصفحة الرئيسية (قابل للتحكم من لوحة الإدارة)
// ============================================================
class _HeroBanners extends StatefulWidget {
  const _HeroBanners();

  @override
  State<_HeroBanners> createState() => _HeroBannersState();
}

class _HeroBannersState extends State<_HeroBanners> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      final n = bannersNotifier.value.length;
      if (n < 2 || !_controller.hasClients) return;
      final cur = _page >= n ? 0 : _page;
      _controller.animateToPage(
        (cur + 1) % n,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: bannersNotifier,
      builder: (context, list, _) {
        if (list.isEmpty) return const HeroBannerCard();
        final cur = _page >= list.length ? 0 : _page;
        return Column(
          children: [
            SizedBox(
              height: 212,
              child: PageView.builder(
                controller: _controller,
                itemCount: list.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) => HeroBannerCard(banner: list[i]),
              ),
            ),
            if (list.length > 1) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < list.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == cur ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == cur ? kPrimary : Colors.black12,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

/// بطاقة البانر. بلا بيانات (banner == null) تظهر صورة البانر الافتراضية للمتجر.
class HeroBannerCard extends StatelessWidget {
  final Map<String, dynamic>? banner;
  final bool interactive;
  const HeroBannerCard({super.key, this.banner, this.interactive = true});

  @override
  Widget build(BuildContext context) {
    final b = banner;

    // عرض صورة البانر الجديدة افتراضياً عند عدم وجود بانرات مخصصة من Supabase
    if (b == null) {
      return GestureDetector(
        onTap: !interactive
            ? null
            : () {
                categoryFilter.value = 'الكل';
                tabIndex.value = 1;
              },
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1F000000),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: Image.asset(
              'assets/images/banner.jpg',
              width: double.infinity,
              fit: BoxFit.fitWidth,
              errorBuilder: (_, __, ___) => Container(
                height: 195,
                color: kPrimary,
                alignment: Alignment.center,
                child: const Text(
                  'أشهى الحلويات لكل مناسباتك',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // البانرات الديناميكية القادمة من لوحة الإدارة (Supabase)
    final colors = kBannerThemes[b['theme']] ?? kBannerThemes['pink']!;
    final title = '${b['title'] ?? ''}';
    final subtitle = '${b['subtitle'] ?? ''}'.trim();
    final rawEmoji = '${b['emoji'] ?? ''}'.trim();
    final emoji = rawEmoji.isEmpty ? '🎉' : rawEmoji;
    final buttonLabel = '${b['button_label'] ?? ''}'.trim();
    final category = '${b['category'] ?? ''}'.trim();
    final code = '${b['code'] ?? ''}'.trim();

    return Container(
      padding: const EdgeInsets.all(18),
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: colors,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    height: 1.3,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
                if (buttonLabel.isNotEmpty || code.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (buttonLabel.isNotEmpty)
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: kPrimary,
                          ),
                          onPressed: !interactive
                              ? () {}
                              : () {
                                  categoryFilter.value =
                                      category.isEmpty ? 'الكل' : category;
                                  tabIndex.value = 1;
                                },
                          child: Text(buttonLabel),
                        ),
                      if (code.isNotEmpty)
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: !interactive
                              ? null
                              : () {
                                  Clipboard.setData(ClipboardData(text: code));
                                  final m = ScaffoldMessenger.of(context);
                                  m.clearSnackBars();
                                  m.showSnackBar(
                                    SnackBar(content: Text('تم نسخ الكود $code')),
                                  );
                                },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.white70),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'الكود: \u200E$code\u200E',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.copy,
                                  size: 14,
                                  color: Colors.white70,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(emoji, style: const TextStyle(fontSize: 60)),
        ],
      ),
    );
  }
}

/// عدّ تنازلي حتى نهاية العرض
class _Countdown extends StatefulWidget {
  final DateTime? end;
  const _Countdown({required this.end});

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.end != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final end = widget.end;
    if (end == null) return const SizedBox.shrink();
    final left = end.difference(DateTime.now());
    String two(int n) => n.toString().padLeft(2, '0');
    final clock =
        '\u200E${two(left.inHours % 24)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}\u200E';
    return Text(
      left.isNegative
          ? 'انتهى العرض'
          : '⏳ ينتهي خلال ${left.inDays > 0 ? '${left.inDays} يوم و ' : ''}$clock',
      style: const TextStyle(color: kPrimary, fontWeight: FontWeight.bold),
    );
  }
}

/// خيارات مشاركة المنتج
void showProductShare(BuildContext context, Product p) {
  final link = latestApkUrl.value;
  final text = '${p.emoji} ${p.name}\n${dzd(p.price)} ${p.unit}\nمن $kStoreName'
      '${link.isEmpty ? '' : '\nحمّل التطبيق: $link'}';
  final messenger = ScaffoldMessenger.of(context);

  Future<void> shareWithImage() async {
    if (p.images.isNotEmpty) {
      try {
        final path = Uri.parse(p.images.first).pathSegments.last;
        final bytes = await db.storage.from('product-images').download(path);
        final ext = path.split('.').last.toLowerCase();
        final type = ext == 'png'
            ? 'image/png'
            : ext == 'webp'
                ? 'image/webp'
                : 'image/jpeg';
        await Share.shareXFiles([XFile.fromData(bytes, mimeType: type, name: path)], text: text);
        return;
      } catch (_) {}
    }
    await Share.share(text);
  }

  showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.image_outlined, color: kPrimary),
            title: const Text('مشاركة مع الصورة'),
            onTap: () {
              Navigator.pop(sheet);
              shareWithImage();
            },
          ),
          ListTile(
            leading: const Icon(Icons.chat, color: kWhatsApp),
            title: const Text('إرسال عبر واتساب'),
            onTap: () async {
              Navigator.pop(sheet);
              var ok = false;
              try {
                ok = await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'),
                    mode: LaunchMode.externalApplication);
              } catch (_) {}
              if (!ok) messenger.showSnackBar(const SnackBar(content: Text('تعذّر فتح واتساب')));
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy, color: kPrimary),
            title: const Text('نسخ التفاصيل'),
            onTap: () {
              Navigator.pop(sheet);
              Clipboard.setData(ClipboardData(text: text));
              messenger.showSnackBar(const SnackBar(content: Text('تم النسخ')));
            },
          ),
        ],
      ),
    ),
  );
}

/// منتج مختلف كل يوم من المتوفر
class _SweetOfDay extends StatelessWidget {
  const _SweetOfDay();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Product>>(
      valueListenable: productsNotifier,
      builder: (context, all, _) {
        final list = all.where((p) => p.inStock).toList();
        if (list.isEmpty) return const SizedBox.shrink();
        final now = DateTime.now();
        final p = list[(now.difference(DateTime(now.year)).inDays) % list.length];
        return Card(
          margin: const EdgeInsets.only(top: 16),
          color: kPrimarySoft,
          child: ListTile(
            leading: Text(p.emoji, style: const TextStyle(fontSize: 34)),
            title: const Text('✨ حلوى اليوم',
                style: TextStyle(fontWeight: FontWeight.bold, color: kPrimary)),
            subtitle: Text('${p.name} · ${dzd(p.price)}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => ProductDetailScreen(product: p))),
          ),
        );
      },
    );
  }
}
