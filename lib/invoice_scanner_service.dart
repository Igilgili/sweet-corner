import 'dart:convert';
import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  /// لم يعد هناك حاجة لتمرير GEMINI_API_KEY داخل التطبيق.
  InvoiceScannerService([String? _]);

  Future<List<ScannedItem>> scanReceipt(File imageFile) async {
    final bytes = await imageFile.readAsBytes();
    final base64Image = base64Encode(bytes);

    final res = await Supabase.instance.client.functions.invoke(
      'scan-invoice',
      body: {
        'imageBase64': base64Image,
        'mimeType': 'image/jpeg',
      },
    );

    if (res.status != 200) {
      throw Exception('فشل تحليل الفاتورة (${res.status}): ${res.data}');
    }

    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error']);
    }

    final List<dynamic> jsonList = (data['items'] as List<dynamic>?) ?? [];

    return jsonList
        .map((e) => ScannedItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .where((item) => item.name.isNotEmpty)
        .toList();
  }
}
