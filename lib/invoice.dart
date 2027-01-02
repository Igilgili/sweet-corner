import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'main.dart';

// ============================================================
//  فاتورة PDF للطلب (عربية RTL)
//  الخط: Cairo يُحمَّل من Google Fonts عند أول استعمال (يحتاج اتصالًا بالإنترنت)
// ============================================================

pw.Font? _regular;
pw.Font? _bold;

Future<void> _loadFonts() async {
  _regular ??= await PdfGoogleFonts.amiriRegular();
  _bold ??= await PdfGoogleFonts.amiriBold();
}

/// يحذف الرموز التعبيرية وعلامات الاتجاه لأن الخط لا يرسمها
String _clean(Object? v) => '${v ?? ''}'
    .replaceAll(
        RegExp(r'[^\u0009\u000A\u0020-\u024F\u0600-\u06FF\u0750-\u077F\u2013-\u2019]'), '')
    .trim();

String _d2(int n) => n.toString().padLeft(2, '0');

String _invoiceDate(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  return '${d.year}/${_d2(d.month)}/${_d2(d.day)}  ${_d2(d.hour)}:${_d2(d.minute)}';
}

Future<Uint8List> buildInvoicePdf(Map<String, dynamic> o) async {
  await _loadFonts();
  pw.MemoryImage? logo;
  try {
    final data = await rootBundle.load('assets/images/logo.png');
    logo = pw.MemoryImage(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
  } catch (_) {}

  const pink = PdfColor.fromInt(0xFFC2185B);
  const soft = PdfColor.fromInt(0xFFFCE4EC);
  const brown = PdfColor.fromInt(0xFF4E342E);
  const muted = PdfColor.fromInt(0xFF8D6E63);
  const line = PdfColor.fromInt(0xFFE0D6D2);
  const green = PdfColor.fromInt(0xFF2E7D32);

  final items = ((o['items'] as List?) ?? const [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
  final isDelivery = o['delivery_method'] == 'delivery';
  final address = _clean(o['address']);
  final notes = _clean(o['notes']);
  final discount = ((o['discount_amount'] ?? 0) as num).toInt();
  final code = '${o['code']}';

  pw.Widget label(String t) => pw.Text(
        t,
        style: const pw.TextStyle(fontSize: 10, color: muted),
      );

  pw.Widget ltr(String t, {double size = 11, PdfColor? color, bool bold = false}) => pw.Text(
        t,
        textDirection: pw.TextDirection.ltr,
        style: pw.TextStyle(
          fontSize: size,
          color: color ?? brown,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      );

  pw.Widget totalRow(String k, String v,
      {PdfColor? color, bool bold = false, double size = 11}) {
    final style = pw.TextStyle(
      fontSize: size,
      color: color ?? brown,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [pw.Text(k, style: style), pw.Text(v, style: style)],
      ),
    );
  }

  pw.Widget cell(String t,
      {required double width, bool bold = false, bool center = false, bool flex = false}) {
    final text = pw.Text(
      t,
      textAlign: center ? pw.TextAlign.center : pw.TextAlign.start,
      style: pw.TextStyle(
        fontSize: 11,
        color: brown,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    );
    return flex ? pw.Expanded(child: text) : pw.SizedBox(width: width, child: text);
  }

  pw.Widget itemRow(String name, String qty, String price, String total,
      {bool header = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 8),
      decoration: pw.BoxDecoration(
        color: header ? soft : null,
        border: header
            ? null
            : const pw.Border(bottom: pw.BorderSide(color: line, width: 0.6)),
      ),
      child: pw.Row(
        children: [
          cell(name, width: 0, bold: header, flex: true),
          cell(qty, width: 44, bold: header, center: true),
          cell(price, width: 74, bold: header),
          cell(total, width: 84, bold: header),
        ],
      ),
    );
  }

  final doc = pw.Document(author: 'Sweet Corner', title: 'Invoice $code');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: _regular!, bold: _bold!),
      build: (ctx) => [
        // الترويسة
        pw.Container(
          padding: const pw.EdgeInsets.all(18),
          decoration: const pw.BoxDecoration(
            color: pink,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(12)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              if (logo != null)
                pw.Container(
                  width: 56,
                  height: 56,
                  padding: const pw.EdgeInsets.all(4),
                  decoration: const pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
                  ),
                  child: pw.Image(logo, fit: pw.BoxFit.contain),
                ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    kStoreName,
                    style: pw.TextStyle(
                      fontSize: 22,
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'فاتورة',
                    style: const pw.TextStyle(fontSize: 12, color: PdfColors.white),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'رقم الطلب',
                    style: const pw.TextStyle(fontSize: 10, color: PdfColors.white),
                  ),
                  ltr(code, size: 14, color: PdfColors.white, bold: true),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 16),

        // بيانات الزبون والطلب
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  label('الزبون'),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    _clean(o['customer_name']),
                    style: pw.TextStyle(
                      fontSize: 13,
                      color: brown,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  ltr('${o['phone']}'),
                ],
              ),
            ),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  label('تاريخ الطلب'),
                  pw.SizedBox(height: 2),
                  ltr(_invoiceDate(o['created_at'] as String?)),
                  pw.SizedBox(height: 6),
                  label('طريقة الاستلام'),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    isDelivery ? 'توصيل' : 'استلام من المحل',
                    style: const pw.TextStyle(fontSize: 11, color: brown),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (isDelivery && address.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          label('العنوان'),
          pw.SizedBox(height: 2),
          pw.Text(address, style: const pw.TextStyle(fontSize: 11, color: brown)),
        ],
        if (notes.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          label('ملاحظات'),
          pw.SizedBox(height: 2),
          pw.Text(notes, style: const pw.TextStyle(fontSize: 11, color: brown)),
        ],
        pw.SizedBox(height: 18),

        // المنتجات
        itemRow('المنتج', 'الكمية', 'السعر', 'المجموع', header: true),
        for (final it in items)
          itemRow(
            _clean(it['name']),
            '${it['qty']}',
            dzd((it['price'] as num).toInt()),
            dzd(((it['price'] as num) * (it['qty'] as num)).toInt()),
          ),
        pw.SizedBox(height: 14),

        // المجاميع
        pw.Align(
          alignment: pw.Alignment.centerLeft,
          child: pw.SizedBox(
            width: 230,
            child: pw.Column(
              children: [
                totalRow('المجموع الفرعي', dzd((o['subtotal'] as num).toInt())),
                if (discount > 0)
                  totalRow(
                    'الخصم${'${o['discount_code'] ?? ''}'.isEmpty ? '' : ' (${o['discount_code']})'}',
                    '-${dzd(discount)}',
                    color: green,
                  ),
                if (isDelivery)
                  totalRow('رسوم التوصيل', dzd((o['delivery_fee'] as num).toInt())),
                pw.Divider(color: line, thickness: 0.8),
                totalRow(
                  'الإجمالي',
                  dzd((o['total'] as num).toInt()),
                  color: pink,
                  bold: true,
                  size: 14,
                ),
                if (((o['deposit'] ?? 0) as num) > 0) ...[
                  totalRow('التسبيق', '-${dzd((o['deposit'] as num).toInt())}', color: green),
                  totalRow(
                    'المبلغ المستحق',
                    dzd(((o['total'] as num) - (o['deposit'] as num)).toInt()),
                    color: pink,
                    bold: true,
                    size: 14,
                  ),
                ],
              ],
            ),
          ),
        ),
        pw.SizedBox(height: 30),
        pw.Center(
          child: pw.Text(
            'شكرًا لثقتكم بنا',
            style: pw.TextStyle(
              fontSize: 13,
              color: pink,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Center(child: ltr('WhatsApp: +$kWhatsAppNumber', size: 10, color: muted)),
      ],
    ),
  );
  return doc.save();
}

/// معاينة وطباعة أو حفظ PDF من نافذة النظام
Future<void> printInvoice(Map<String, dynamic> order) async {
  final bytes = await buildInvoicePdf(order);
  await Printing.layoutPdf(
    onLayout: (_) async => bytes,
    name: 'invoice-${order['code']}.pdf',
  );
}

/// مشاركة ملف PDF (واتساب، بريد، ...)
Future<void> shareInvoice(Map<String, dynamic> order) async {
  final bytes = await buildInvoicePdf(order);
  await Printing.sharePdf(bytes: bytes, filename: 'invoice-${order['code']}.pdf');
}
