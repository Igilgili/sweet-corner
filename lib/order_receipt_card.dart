import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class ReceiptOrderItem {
  final String name;
  final double quantity;
  final String unit;
  final double unitPrice;

  const ReceiptOrderItem({
    required this.name,
    required this.quantity,
    this.unit = 'حبة',
    required this.unitPrice,
  });

  double get total => quantity * unitPrice;
}

class OrderReceiptPage extends StatefulWidget {
  final String customerName;
  final String orderNumber;
  final String deliveryDate;
  final List<ReceiptOrderItem> items;
  final double depositPaid; // العربون المدفوع

  const OrderReceiptPage({
    super.key,
    required this.customerName,
    required this.orderNumber,
    required this.deliveryDate,
    required this.items,
    this.depositPaid = 0,
  });

  @override
  State<OrderReceiptPage> createState() => _OrderReceiptPageState();
}

class _OrderReceiptPageState extends State<OrderReceiptPage> {
  final GlobalKey _cardKey = GlobalKey();
  bool _isSharing = false;

  double get _grandTotal =>
      widget.items.fold(0, (sum, item) => sum + item.total);

  double get _remaining => (_grandTotal - widget.depositPaid).clamp(0, _grandTotal);

  Future<void> _shareAsImage() async {
    setState(() => _isSharing = true);
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;

      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final Uint8List pngBytes = byteData.buffer.asUint8List();
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/receipt_${widget.orderNumber}.png');
      await file.writeAsBytes(pngBytes);

      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'فاتورة طلبية #${widget.orderNumber} من ركن الحلويات 🍰',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر مشاركة الصورة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF9C2F5A);
    const softBg = Color(0xFFFFF5F8);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F1F3),
        appBar: AppBar(
          title: const Text('بطاقة فاتورة الزبون'),
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              RepaintBoundary(
                key: _cardKey,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: primaryColor.withOpacity(0.18)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      // الترويسة
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            vertical: 22, horizontal: 20),
                        decoration: const BoxDecoration(
                          color: primaryColor,
                          borderRadius:
                              BorderRadius.vertical(top: Radius.circular(20)),
                        ),
                        child: Column(
                          children: const [
                            Icon(Icons.cake_rounded,
                                color: Colors.white, size: 38),
                            SizedBox(height: 8),
                            Text(
                              'ركن الحلويات | Sweet Corner',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'وصل تأكيد طلبية',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // بيانات الزبون والطلب
                      Container(
                        width: double.infinity,
                        color: softBg,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 14),
                        child: Column(
                          children: [
                            _infoRow('الزبون:', widget.customerName),
                            const SizedBox(height: 6),
                            _infoRow('رقم الطلب:', '#${widget.orderNumber}'),
                            const SizedBox(height: 6),
                            _infoRow('تاريخ التسليم:', widget.deliveryDate),
                          ],
                        ),
                      ),

                      // قائمة الأصناف
                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          children: [
                            Row(
                              children: const [
                                Expanded(
                                  flex: 4,
                                  child: Text('الصنف',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: Colors.black54)),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text('الكمية',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: Colors.black54)),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text('المجموع',
                                      textAlign: TextAlign.left,
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: Colors.black54)),
                                ),
                              ],
                            ),
                            const Divider(height: 18),
                            ...widget.items.map(
                              (item) => Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 6),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 4,
                                      child: Text(item.name,
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600)),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        '${item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 1)} ${item.unit}',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        '${item.total.toStringAsFixed(0)} دج',
                                        textAlign: TextAlign.left,
                                        style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Divider(height: 24, thickness: 1.2),

                            // الإجمالي والعربون
                            _totalRow(
                              'الإجمالي الكلي',
                              '${_grandTotal.toStringAsFixed(0)} دج',
                              isBold: true,
                              color: primaryColor,
                            ),
                            if (widget.depositPaid > 0) ...[
                              const SizedBox(height: 6),
                              _totalRow(
                                'العربون المدفوع',
                                '${widget.depositPaid.toStringAsFixed(0)} دج',
                                color: Colors.green.shade700,
                              ),
                              const SizedBox(height: 6),
                              _totalRow(
                                'المتبقي عند الاستلام',
                                '${_remaining.toStringAsFixed(0)} دج',
                                isBold: true,
                                color: Colors.red.shade700,
                              ),
                            ],
                          ],
                        ),
                      ),

                      // التذييل
                      Padding(
                        padding: const EdgeInsets.only(
                            bottom: 18, left: 16, right: 16),
                        child: Text(
                          'شكراً لاختياركم ركن الحلويات 💗\nنتمنى لكم مناسبة سعيدة وصحة وهنا!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12.5,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // زر المشاركة
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isSharing ? null : _shareAsImage,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _isSharing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.share_rounded),
                  label: Text(
                    _isSharing
                        ? 'جاري تجهيز الصورة...'
                        : 'مشاركة البطاقة كصورة (واتساب / تيليجرام)',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: const TextStyle(color: Colors.black54, fontSize: 13.5)),
        Text(value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }

  Widget _totalRow(String label, String value,
      {bool isBold = false, Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isBold ? 15.5 : 13.5,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: color ?? Colors.black87,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 16 : 14,
            fontWeight: FontWeight.bold,
            color: color ?? Colors.black87,
          ),
        ),
      ],
    );
  }
}
