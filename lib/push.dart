import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'admin_chat.dart';
import 'main.dart';
import 'support_chat.dart';
import 'tracking.dart';

// لعرض الإشعار أثناء فتح التطبيق
final GlobalKey<ScaffoldMessengerState> pushMessengerKey = GlobalKey<ScaffoldMessengerState>();

// لفتح الشاشة المناسبة عند الضغط على الإشعار
final GlobalKey<NavigatorState> pushNavigatorKey = GlobalKey<NavigatorState>();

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
        FirebaseMessaging.onMessageOpenedApp.listen(_openFromPush);
        fm.getInitialMessage().then((m) {
          if (m != null) _openFromPush(m);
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

Future<void> _openFromPush(RemoteMessage m) async {
  final type = m.data['type'];
  Widget? page;
  try {
    if (type == 'support_customer') {
      page = const SupportChatScreen();
    } else if (type == 'admin_chat' || type == 'support_admin') {
      // شاشات المدير لا تُفتح إلا لمدير مسجل دخوله
      if (await db.rpc('is_admin') != true) return;
      page = type == 'admin_chat' ? const AdminChatScreen() : const SupportInboxScreen();
    }
    if (page == null) return;
    // انتظار جاهزية الواجهة عند فتح التطبيق من الإشعار
    for (var i = 0; i < 20 && pushNavigatorKey.currentState == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final target = page;
    pushNavigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => target));
  } catch (e) {
    debugPrint('push: $e');
  }
}
