import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'main.dart';

// لعرض الإشعار أثناء فتح التطبيق
final GlobalKey<ScaffoldMessengerState> pushMessengerKey = GlobalKey<ScaffoldMessengerState>();

const FirebaseOptions _options = FirebaseOptions(
  apiKey: 'AIzaSyCRgrms369dMUI9EDoTeWdktfifyiaeeV0',
  appId: '1:106749007621:android:b3abe288f230642357896c',
  messagingSenderId: '106749007621',
  projectId: 'sweet-corner-2e58f',
);

bool _listening = false;

Future<void> _save(String token) async {
  await db.from('admin_devices').upsert({'token': token});
}

/// يُستدعى بعد دخول المدير: يسجّل هذا الهاتف لاستقبال الإشعارات
Future<void> registerAdminPush() async {
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: _options);
    final fm = FirebaseMessaging.instance;
    await fm.requestPermission();
    final token = await fm.getToken();
    if (token != null) await _save(token);
    if (_listening) return;
    _listening = true;
    fm.onTokenRefresh.listen((t) => _save(t).catchError((_) {}));
    FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n == null) return;
      pushMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('${n.title ?? ''}\n${n.body ?? ''}')),
      );
    });
  } catch (e) {
    debugPrint('push: $e');
  }
}

/// عند خروج المدير: يتوقف هذا الهاتف عن استقبال الإشعارات
Future<void> unregisterAdminPush() async {
  try {
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) await db.from('admin_devices').delete().eq('token', token);
  } catch (_) {}
}
