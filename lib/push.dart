import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'main.dart';
import 'tracking.dart';

// لعرض الإشعار أثناء فتح التطبيق
final GlobalKey<ScaffoldMessengerState> pushMessengerKey = GlobalKey<ScaffoldMessengerState>();

// يتغير عند وصول إشعار ليتحدث الجرس
final ValueNotifier<int> pushTick = ValueNotifier<int>(0);

const FirebaseOptions _options = FirebaseOptions(
  apiKey: 'AIzaSyCRgrms369dMUI9EDoTeWdktfifyiaeeV0',
  appId: '1:106749007621:android:b3abe288f230642357896c',
  messagingSenderId: '106749007621',
  projectId: 'sweet-corner-2e58f',
);

Future<void>? _ready;
bool _isAdmin = false;

Future<void> _init() => _ready ??= () async {
      try {
        if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: _options);
        final fm = FirebaseMessaging.instance;
        await fm.requestPermission();
        FirebaseMessaging.onMessage.listen((m) {
          pushTick.value++;
          final n = m.notification;
          if (n == null) return;
          pushMessengerKey.currentState?.showSnackBar(
            SnackBar(content: Text('${n.title ?? ''}\n${n.body ?? ''}')),
          );
        });
        fm.onTokenRefresh.listen((_) {
          if (_isAdmin) registerAdminPush();
          initCustomerPush();
        });
      } catch (e) {
        _ready = null;
        rethrow;
      }
    }();

/// ربط طلبية بهذا الهاتف لتصله تحديثات حالتها
Future<void> linkOrder(String code, String phone) async {
  if (!cloudReady) return;
  try {
    await _init();
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return;
    await db.rpc('link_order_device',
        params: {'p_code': code, 'p_phone': phone, 'p_token': token});
  } catch (e) {
    debugPrint('push: $e');
  }
}

/// الزبون: الاشتراك في إعلانات المحل وربط الطلبيات المحفوظة
Future<void> initCustomerPush() async {
  try {
    await _init();
    await FirebaseMessaging.instance.subscribeToTopic('news');
    for (final o in await MyOrders.load()) {
      await linkOrder(o.code, o.phone);
    }
  } catch (e) {
    debugPrint('push: $e');
  }
}

/// يُستدعى بعد دخول المدير
Future<void> registerAdminPush() async {
  _isAdmin = true;
  try {
    await _init();
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) await db.from('admin_devices').upsert({'token': token});
  } catch (e) {
    debugPrint('push: $e');
  }
}

/// عند خروج المدير
Future<void> unregisterAdminPush() async {
  _isAdmin = false;
  try {
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) await db.from('admin_devices').delete().eq('token', token);
  } catch (_) {}
}

/// ربط محادثة الزبون بهذا الهاتف ليصله رد الإدارة
Future<void> linkSupport(String thread) async {
  if (!cloudReady) return;
  try {
    await _init();
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return;
    await db.rpc('support_register', params: {'p_thread': thread, 'p_token': token});
  } catch (e) {
    debugPrint('push: $e');
  }
}
