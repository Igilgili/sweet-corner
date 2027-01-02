import 'package:flutter/material.dart' as m;
import 'package:shared_preferences/shared_preferences.dart';

// العربية هي الأصل، والفرنسية من القاموس أدناه

final m.ValueNotifier<String> appLang = m.ValueNotifier<String>('ar');

Future<void> loadLang() async {
  try {
    final p = await SharedPreferences.getInstance();
    appLang.value = p.getString('lang') ?? 'ar';
  } catch (_) {}
}

Future<void> toggleLang() async {
  appLang.value = appLang.value == 'ar' ? 'fr' : 'ar';
  m.WidgetsBinding.instance.addPostFrameCallback((_) {
    void visit(m.Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    m.WidgetsBinding.instance.rootElement?.visitChildren(visit);
  });
  try {
    final p = await SharedPreferences.getInstance();
    await p.setString('lang', appLang.value);
  } catch (_) {}
}

extension Translate on String {
  String get tr {
    if (appLang.value != 'fr') return this;
    final exact = _fr[this];
    if (exact != null) return exact;
    for (final e in _prefixes.entries) {
      if (startsWith(e.key)) return e.value + substring(e.key.length);
    }
    return this;
  }
}

/// بديل Text يترجم النص تلقائيًا
class Text extends m.StatelessWidget {
  final String data;
  final m.TextStyle? style;
  final m.TextAlign? textAlign;
  final int? maxLines;
  final m.TextOverflow? overflow;
  const Text(this.data, {super.key, this.style, this.textAlign, this.maxLines, this.overflow});

  @override
  m.Widget build(m.BuildContext context) =>
      m.Text(data.tr, style: style, textAlign: textAlign, maxLines: maxLines, overflow: overflow);
}

const Map<String, String> _prefixes = {
  'الإصدار ': 'Version ',
  'المتوفر: ': 'Disponible : ',
  'تاريخ الاستلام: ': 'Date de retrait : ',
  'الحد الأدنى للتوصيل هو ': 'Minimum pour la livraison : ',
};

const Map<String, String> _fr = {
  'الحي (جيجل)': 'Quartier (Jijel)', 'حي آخر': 'Autre quartier', 'اختر الحي': 'Choisissez le quartier',
  'تعذّر تأكيد الطلب. يرجى التواصل مع المحل.': 'Commande impossible, contactez la boutique.',
  'التسبيق': 'Acompte', 'المبلغ المستحق': 'Reste à payer',
  '✨ حلوى اليوم': '✨ La douceur du jour',
  'تم تأكيد طلبك بنجاح': 'Commande confirmée', 'حسنًا': 'OK',
  'أرسل الرسالة في واتساب لإتمام طلبك': 'Envoyez le message WhatsApp pour finaliser',
  'موقعنا': 'Notre adresse', 'تأكيد استلام الطلب': 'Confirmer la réception',
  'شكرًا لك! تم تأكيد الاستلام': 'Merci, réception confirmée !', 'نسخ رقم الطلب': 'Copier le numéro',
  'ركن الحلويات': 'Sweet Corner', 'الكل': 'Tout', 'تقليدية': 'Traditionnel', 'عصرية': 'Moderne',
  'كيك وتارت': 'Gâteaux et tartes', 'مناسبات': 'Événements', 'مرطبات': 'Boissons',
  'السلة فارغة': 'Panier vide', 'قطعة واحدة': '1 article', 'قطعتان': '2 articles',
  'تطبيق الخصم يحتاج اتصالًا بالإنترنت': 'La remise nécessite une connexion',
  'تعذّر التحقق من الكود. تحقق من الاتصال.': 'Code non vérifié. Vérifiez la connexion.',
  'تعذّر فتح واتساب. تأكد من تثبيته على الهاتف.': 'Impossible d’ouvrir WhatsApp.',
  'استلام من المحل': 'Retrait en boutique', 'المنتجات': 'Produits', 'سلة المشتريات': 'Panier',
  'طلباتي': 'Mes commandes', 'طلبية مناسبة': 'Commande événement', 'الرئيسية': 'Accueil',
  'السلة': 'Panier', 'فيسبوك': 'Facebook', 'تيك توك': 'TikTok', 'إنستغرام': 'Instagram',
  'تعذّر فتح الرابط': 'Lien inaccessible', 'تابعنا': 'Suivez-nous',
  'حاسبة المناسبات': 'Calculateur d’événements', 'علبة مشكلة': 'Boîte assortie',
  'المساعد الذكي': 'Assistant', 'دردشة مع الإدارة': 'Discuter avec nous',
  'بطاقة الولاء': 'Carte de fidélité', 'تواصل عبر واتساب': 'Contacter sur WhatsApp',
  'شارك التطبيق': 'Partager l’application', 'نفدت الكمية': 'Épuisé',
  'أضف إلى السلة': 'Ajouter au panier', 'إنقاص': 'Diminuer', 'زيادة': 'Augmenter',
  'نعتذر، المحل متوقف عن استقبال الطلبات مؤقتًا وسنعود قريبًا.':
      'Les commandes sont suspendues temporairement.',
  'الأقسام': 'Catégories', 'منتجات مميزة': 'Produits vedettes',
  'طلبيات خاصة للأعراس والمناسبات 🎉': 'Commandes pour mariages et fêtes 🎉',
  'أخبرنا بمناسبتك وعدد الأشخاص وسنجهّز لك ما يناسبك.':
      'Dites-nous l’occasion et le nombre de personnes.',
  'تعذّر تحميل التقييمات': 'Avis indisponibles', 'ابحث عن حلوى...': 'Rechercher une douceur...',
  'الترتيب الافتراضي': 'Tri par défaut', '⭐ أفضل الحلويات': '⭐ Les meilleurs',
  '💰 السعر: من الأرخص': '💰 Prix croissant', '💎 السعر: من الأغلى': '💎 Prix décroissant',
  'لا توجد منتجات مطابقة': 'Aucun produit trouvé', 'عرض السلة': 'Voir le panier',
  'مشاركة': 'Partager', 'الكمية': 'Quantité', 'قد يعجبك أيضًا': 'Vous aimerez aussi',
  'إفراغ السلة': 'Vider le panier',
  'هل تريد حذف جميع المنتجات من السلة؟': 'Supprimer tous les articles ?', 'إلغاء': 'Annuler',
  'حذف الكل': 'Tout supprimer', 'سلتك فارغة': 'Votre panier est vide',
  'تصفّح المنتجات': 'Voir les produits', 'المجموع': 'Total', 'إتمام الطلب': 'Commander',
  'حذف': 'Supprimer', 'تراجع': 'Annuler',
  'فعّل خدمة الموقع (GPS) ثم حاول من جديد': 'Activez le GPS puis réessayez',
  'لم يُسمح للتطبيق بالوصول إلى الموقع': 'Accès à la position refusé',
  'تعذّر تحديد الموقع، حاول من جديد': 'Position introuvable, réessayez',
  'عذرًا، المحل متوقف عن استقبال الطلبات مؤقتًا.': 'Commandes suspendues temporairement.',
  'هذا اليوم محجوز بالكامل، اختر تاريخًا آخر': 'Jour complet, choisissez une autre date',
  'تم فتح واتساب، اضغط على إرسال لإتمام طلبك': 'WhatsApp ouvert, appuyez sur envoyer',
  'تتبّع الطلب': 'Suivre la commande', 'تأكيد الطلب': 'Confirmer la commande',
  'جارٍ الإرسال...': 'Envoi...', 'إرسال الطلب عبر واتساب': 'Envoyer via WhatsApp',
  'طريقة الاستلام': 'Mode de réception', 'من المحل': 'En boutique', 'توصيل': 'Livraison',
  'بياناتك': 'Vos informations', 'تعديل': 'Modifier', 'الاسم الكامل': 'Nom complet',
  'أدخل اسمك': 'Saisissez votre nom', 'رقم الهاتف': 'Téléphone',
  'أدخل رقم هاتف محمول صحيح، مثال: 0661234567': 'Numéro invalide, ex. 0661234567',
  'الولاية': 'Wilaya', 'اختر الولاية': 'Choisissez la wilaya', 'البلدية': 'Commune',
  'بلدية أخرى': 'Autre commune', 'اختر البلدية': 'Choisissez la commune',
  'عنوان التوصيل': 'Adresse de livraison', 'أدخل عنوان التوصيل': 'Saisissez l’adresse',
  'جارٍ تحديد الموقع...': 'Localisation...',
  '📍 أرسل موقعي (اختياري)': '📍 Envoyer ma position (facultatif)',
  'تم تحديد موقعك، اضغط للتحديث': 'Position enregistrée, toucher pour actualiser',
  'ملاحظات (اختياري)': 'Remarques (facultatif)', 'ملخص الطلب': 'Récapitulatif',
  'رسوم التوصيل': 'Frais de livraison', 'الإجمالي': 'Total à payer',
  'العروض والتخفيضات': 'Offres et remises', 'نسخ': 'Copier', 'إزالة': 'Retirer',
  'كود الخصم': 'Code promo', 'تطبيق': 'Appliquer',
  'أشهى الحلويات لكل مناسباتك': 'Des douceurs pour chaque occasion',
  'انتهى العرض': 'Offre terminée', 'مشاركة مع الصورة': 'Partager avec image',
  'إرسال عبر واتساب': 'Envoyer sur WhatsApp', 'تعذّر فتح واتساب': 'Impossible d’ouvrir WhatsApp',
  'نسخ التفاصيل': 'Copier les détails', 'تم النسخ': 'Copié',
  'تاريخ الاستلام (اختياري)': 'Date de retrait (facultatif)',
  // التتبع
  'تم استلام الطلب': 'Commande reçue', 'قيد التحضير': 'En préparation', 'جاهز': 'Prête',
  'تم التسليم': 'Livrée', 'ملغى': 'Annulée',
  'منتجات هذا الطلب غير متوفرة حاليًا': 'Produits indisponibles actuellement',
  'تمت إضافة منتجات الطلب إلى السلة': 'Produits ajoutés au panier',
  'تتبّع طلب': 'Suivre une commande', 'رقم الطلب (مثل SC-123456)': 'Numéro (ex. SC-123456)',
  'رقم الهاتف المستعمل في الطلب': 'Téléphone utilisé', 'تتبّع': 'Suivre',
  'تعذّر الاتصال. تحقق من الإنترنت.': 'Connexion impossible.',
  'لم نجد الطلب': 'Commande introuvable', 'تتبّع طلب برقمه': 'Suivre par numéro',
  'لا توجد طلبات محفوظة على هذا الهاتف.\nبعد إرسال طلب سيظهر هنا، ويمكنك أيضًا تتبّع طلب برقمه.':
      'Aucune commande sur ce téléphone.',
  'جارٍ تحديث الحالة...': 'Actualisation...', 'أعد الطلب': 'Recommander',
  'تعذّر الاتصال. سنعيد المحاولة تلقائيًا.': 'Connexion perdue, nouvel essai automatique.',
  'عزيزي الزبون': 'Cher client',
  'تعذّر إنشاء الفاتورة. تحقق من الاتصال بالإنترنت.': 'Facture impossible, vérifiez la connexion.',
  'فاتورتي PDF': 'Ma facture PDF', 'تواصل مع المحل عبر واتساب': 'Contacter la boutique',
  'إزالة من طلباتي': 'Retirer de mes commandes', 'حالة الطلب': 'État de la commande',
  'تفاصيل الطلب': 'Détails', 'المجموع الفرعي': 'Sous-total',
  '❌ تم إلغاء هذا الطلب': '❌ Commande annulée', 'تم الاستلام': 'Reçue',
  'جاهز للتوصيل': 'Prête à livrer', 'جاهز للاستلام': 'Prête au retrait',
  'تم التوصيل': 'Livrée',
  'وصلنا طلبك، وسنبدأ تحضيره قريبًا.': 'Commande reçue, préparation bientôt.',
  'حلوياتك تُحضّر الآن 👩‍🍳': 'Vos douceurs sont en préparation 👩‍🍳',
  'طلبك جاهز وسيخرج للتوصيل.': 'Prête, départ en livraison.',
  'طلبك جاهز، تفضل لاستلامه.': 'Votre commande vous attend.',
  'تم تسليم طلبك، بالصحة والعافية 🎉': 'Commande livrée, bon appétit 🎉',
};
