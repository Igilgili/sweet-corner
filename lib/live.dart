import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'main.dart';

// ============================================================
//  ميزات جديدة:
//  1) تحديث تلقائي للمنتجات والأقسام والعروض والتوصيل (دوريًا + عند العودة للتطبيق + لحظيًا)
//  2) حفظ السلة حتى لو أُغلق التطبيق
//  3) المفضلة (قلب على كل منتج + قسم "مفضلتي" في الرئيسية)
// ============================================================

class LiveSync with WidgetsBindingObserver {
  LiveSync._();
  static final LiveSync _instance = LiveSync._();

  static Timer? _timer;
  static Timer? _debounce;
  static bool _started = false;
  static bool _busy = false;

  /// يُستدعى مرة واحدة من main()
  static Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(_instance);
    await favorites.load();
    await _reload();
    await CartStore.restore();
    CartStore.listen();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _reload());
    _subscribe();
  }

  static Future<void> _reload() async {
    if (_busy) return;
    _busy = true;
    try {
      await refreshData();
    } catch (_) {
      // نتجاهل: المحاولة القادمة بعد قليل
    }
    _busy = false;
  }

  /// تحديث لحظي: يعمل إذا فعّلتَ Realtime للجداول في Supabase، وإلا يكفي التحديث الدوري
  static void _subscribe() {
    if (!cloudReady) return;
    try {
      final channel = db.channel('sweet-corner-live');
      for (final table in const [
        'products',
        'categories',
        'home_banners',
        'discounts',
        'delivery_wilayas',
        'delivery_communes',
        'settings',
      ]) {
        channel.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          callback: (payload) => _soon(),
        );
      }
      channel.subscribe();
    } catch (_) {
      // بلا تحديث لحظي: يبقى التحديث الدوري
    }
  }

  static void _soon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _reload);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }
}

// ============================================================
//  حفظ السلة
// ============================================================
class CartStore {
  static const String _key = 'cart_v1';

  static Future<void> restore() async {
    if (!cart.isEmpty) return;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null || raw.isEmpty) return;
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      for (final e in map.entries) {
        final id = int.tryParse(e.key);
        final qty = (e.value as num).toInt();
        if (id == null || qty <= 0) continue;
        for (final pr in products) {
          if (pr.id == id) {
            if (pr.inStock) cart.add(pr, qty);
            break;
          }
        }
      }
    } catch (_) {
      // سلة تالفة: نبدأ بسلة فارغة
    }
  }

  static void listen() => cart.addListener(_save);

  static Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      final map = <String, int>{
        for (final l in cart.lines) '${l.product.id}': l.qty,
      };
      await p.setString(_key, jsonEncode(map));
    } catch (_) {}
  }
}

// ============================================================
//  المفضلة
// ============================================================
class Favorites extends ChangeNotifier {
  static const String _key = 'favorites_v1';
  final Set<int> _ids = {};

  bool has(int id) => _ids.contains(id);

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final list = p.getStringList(_key) ?? [];
      _ids
        ..clear()
        ..addAll(list.map(int.tryParse).whereType<int>());
      notifyListeners();
    } catch (_) {}
  }

  Future<void> toggle(int id) async {
    if (!_ids.remove(id)) _ids.add(id);
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_key, _ids.map((e) => '$e').toList());
    } catch (_) {}
  }
}

final Favorites favorites = Favorites();

/// قلب المفضلة: يوضع مباشرة داخل Stack على صورة المنتج
class FavHeart extends StatelessWidget {
  final Product product;
  const FavHeart({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    return PositionedDirectional(
      top: 4,
      start: 4,
      child: ListenableBuilder(
        listenable: favorites,
        builder: (context, _) {
          final on = favorites.has(product.id);
          return Material(
            color: const Color(0xCCFFFFFF),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => favorites.toggle(product.id),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  on ? Icons.favorite : Icons.favorite_border,
                  size: 20,
                  color: on ? kPrimary : kMuted,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// قسم "مفضلتي" في الصفحة الرئيسية (يختفي إن لم توجد مفضلة)
class FavoritesSection extends StatelessWidget {
  const FavoritesSection({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([favorites, productsNotifier]),
      builder: (context, _) {
        final list = products.where((p) => favorites.has(p.id)).toList();
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'مفضلتي ❤️',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kBrown),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 230,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final p in list)
                    SizedBox(width: 165, child: ProductCard(product: p)),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],
        );
      },
    );
  }
}
