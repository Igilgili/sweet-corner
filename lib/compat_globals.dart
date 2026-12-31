import 'package:flutter/foundation.dart';

/// رقم الإصدار الحالي للتطبيق (مطابق لـ pubspec.yaml)
const String currentAppVersion = '1.2.1';

/// عدد أيام التحضير الافتراضي للطلبات
final ValueNotifier<int> prepDays = ValueNotifier<int>(2);

/// رسالة الترحيب في الصفحة الرئيسية
final ValueNotifier<String> welcomeMessage = ValueNotifier<String>('');

/// ربط محادثة الدعم (توافق مع استدعاءات support_chat.dart)
void linkSupport(dynamic thread) {}
