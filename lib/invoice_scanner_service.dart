import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class ScannedItem {
  String name;
  double quantity;
  String unit; // kg, g, L, ml, pcs
  double unitPrice;
  double totalPrice;

  ScannedItem({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    required this.totalPrice,
  });

  factory ScannedItem.fromJson(Map<String, dynamic> json) {
    final qty = (json['quantity'] as num?)?.toDouble() ?? 1.0;
    final unitPrice = (json['unit_price'] as num?)?.toDouble() ?? 0.0;
    final total = (json['total_price'] as num?)?.toDouble() ?? (qty * unitPrice);

    return ScannedItem(
      name: (json['name'] ?? '').toString().trim(),
      quantity: qty <= 0 ? 1.0 : qty,
      unit: (json['unit'] ?? 'pcs').toString(),
      unitPrice: unitPrice,
      totalPrice: total,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'quantity': quantity,
        'unit': unit,
        'unit_price': unitPrice,
        'total_price': totalPrice,
      };
}

class InvoiceScannerService {
  /// يُفضل تمرير المفتاح عبر --dart-define=GEMINI_API_KEY=...
  /// أو نقل هذا الاستدعاء إلى Supabase Edge Function لحماية المفتاح.
  final String apiKey;

  InvoiceScannerService(this.apiKey);

  Future<List<ScannedItem>> scanReceipt(File imageFile) async {
    final bytes = await imageFile.readAsBytes();
    final base64Image = base64Encode(bytes);

    final url = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$apiKey',
    );

    const prompt = '''
أنت مساعد محاسبة ذكي لتطبيق حلويات في الجزائر.
اقرأ صورة وصل الشراء (الفاتورة) واستخرج جميع المواد المشتراة.
أرجع النتيجة بصيغة JSON Array فقط بدون أي نص إضافي أو علامات markdown.
كل عنصر يجب أن يحتوي على الحقول التالية فقط:
- "name": اسم المادة بالعربية أو الفرنسية كما ورد
- "quantity": الكمية (رقم عشري، إذا لم تُذكر اجعلها 1)
- "unit": الوحدة (kg, g, L, ml, pcs)
- "unit_price": سعر الوحدة بالدينار الجزائري (رقم)
- "total_price": السعر الإجمالي لهذا السطر بالدينار الجزائري (رقم)
''';

    final response = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': prompt},
              {
                'inline_data': {
                  'mime_type': 'image/jpeg',
                  'data': base64Image,
                }
              }
            ]
          }
        ],
        'generationConfig': {
          'response_mime_type': 'application/json',
          'temperature': 0.1,
        }
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('فشل تحليل الفاتورة (${response.statusCode}): ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = data['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) {
      throw Exception('لم يتم العثور على نص مقروء في الصورة.');
    }

    final text = candidates[0]['content']['parts'][0]['text'] as String;
    final List<dynamic> jsonList = jsonDecode(text) as List<dynamic>;

    return jsonList
        .map((e) => ScannedItem.fromJson(e as Map<String, dynamic>))
        .where((item) => item.name.isNotEmpty)
        .toList();
  }
}
