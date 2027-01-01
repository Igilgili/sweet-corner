import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'invoice_scanner_service.dart';

class PurchasesPage extends StatefulWidget {
  final String geminiApiKey;
  const PurchasesPage({super.key, required this.geminiApiKey});

  @override
  State<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends State<PurchasesPage> {
  final _supabase = Supabase.instance.client;
  final _picker = ImagePicker();
  bool _isScanning = false;
  bool _isLoading = true;
  List<Map<String, dynamic>> _materials = [];

  @override
  void initState() {
    super.initState();
    _loadMaterials();
  }

  Future<void> _loadMaterials() async {
    try {
      final data = await _supabase
          .from('raw_materials')
          .select()
          .order('updated_at', ascending: false);
      if (mounted) {
        setState(() {
          _materials = List<Map<String, dynamic>>.from(data);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحميل المواد الخام: $e')),
        );
      }
    }
  }

  Future<void> _chooseImageSource() async {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: const Text('إدخال فاتورة يدويًا'),
              onTap: () {
                Navigator.pop(ctx);
                _showReviewDialog([_blank()]);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('التقاط صورة وصل الشراء بالكاميرا'),
              onTap: () {
                Navigator.pop(ctx);
                _scanAndReview(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('اختيار صورة الفاتورة من المعرض'),
              onTap: () {
                Navigator.pop(ctx);
                _scanAndReview(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editPrice(Map<String, dynamic> m) async {
    var price = '${m['current_price']}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('سعر ${m['name']}'),
        content: TextFormField(
          initialValue: price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (v) => price = v,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    final value = double.tryParse(price.replaceAll(',', '.'));
    if (ok != true || value == null) return;
    try {
      await _supabase.from('raw_materials').update({
        'current_price': value,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', m['id']);
    } catch (_) {}
    await _loadMaterials();
  }

  ScannedItem _blank() =>
      ScannedItem(name: '', quantity: 1, unit: 'kg', unitPrice: 0, totalPrice: 0);

  /// توحيد الوحدات إلى كغ / لتر / قطعة
  void _normalize(ScannedItem item) {
    final u = item.unit.toLowerCase();
    if (u == 'g' || u == 'ml') {
      item.quantity /= 1000;
      item.unitPrice *= 1000;
      item.unit = u == 'g' ? 'kg' : 'L';
    }
  }

  Future<void> _scanAndReview(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, imageQuality: 75, maxWidth: 1600);
    if (picked == null) return;

    setState(() => _isScanning = true);
    try {
      final scanner = InvoiceScannerService();
      final items = await scanner.scanReceipt(File(picked.path));
      if (!mounted) return;
      if (items.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لم يتم استخراج أي مواد من الصورة.')),
        );
        return;
      }
      await _showReviewDialog(items);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ أثناء قراءة الفاتورة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  Future<void> _showReviewDialog(List<ScannedItem> items) async {
    final supplierController = TextEditingController(text: 'مورد عام');

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final double total = items.fold(0.0, (s, i) => s + i.totalPrice);
          return AlertDialog(
            title: const Text('مراجعة مواد الفاتورة'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: supplierController,
                    decoration: const InputDecoration(
                      labelText: 'اسم المورد / المحل',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => setDialogState(() => items.add(_blank())),
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة مادة'),
                  ),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: items.length,
                      itemBuilder: (_, idx) {
                        final item = items[idx];
                        return Card(
                          key: ObjectKey(item),
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        initialValue: item.name,
                                        decoration: const InputDecoration(labelText: 'اسم المادة'),
                                        onChanged: (v) => item.name = v.trim(),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                                      onPressed: () {
                                        setDialogState(() => items.removeAt(idx));
                                      },
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        initialValue: item.quantity.toString(),
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        decoration: InputDecoration(labelText: 'الكمية (${item.unit})'),
                                        onChanged: (v) {
                                          setDialogState(() {
                                            item.quantity = double.tryParse(v) ?? 1.0;
                                            item.totalPrice = item.quantity * item.unitPrice;
                                          });
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextFormField(
                                        initialValue: item.unitPrice.toString(),
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        decoration: const InputDecoration(labelText: 'سعر الوحدة (دج)'),
                                        onChanged: (v) {
                                          setDialogState(() {
                                            item.unitPrice = double.tryParse(v) ?? 0.0;
                                            item.totalPrice = item.quantity * item.unitPrice;
                                          });
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              Text(
                'الإجمالي: ${total.toStringAsFixed(0)} دج',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: items.isEmpty
                    ? null
                    : () async {
                        await _saveInvoiceAndSyncMaterials(
                          supplierController.text.trim(),
                          items,
                          total,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                child: const Text('حفظ وتحديث الأسعار'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _saveInvoiceAndSyncMaterials(
    String supplierName,
    List<ScannedItem> items,
    double total,
  ) async {
    try {
      items = items.where((i) => i.name.trim().isNotEmpty).toList();
      if (items.isEmpty) return;
      for (final item in items) {
        _normalize(item);
      }
      // 1. حفظ الفاتورة في سجل المشتريات
      await _supabase.from('purchase_invoices').insert({
        'supplier_name': supplierName.isEmpty ? 'مورد عام' : supplierName,
        'total_amount': total,
        'items_json': items.map((i) => i.toJson()).toList(),
      });

      // 2. تحديث أسعار ومخزون كل مادة في raw_materials تلقائياً
      for (final item in items) {
        final existing = await _supabase
            .from('raw_materials')
            .select()
            .eq('name', item.name.trim())
            .maybeSingle();

        if (existing != null) {
          final newStock = (existing['stock_qty'] as num).toDouble() + item.quantity;
          await _supabase.from('raw_materials').update({
            'current_price': item.unitPrice,
            'stock_qty': newStock,
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', existing['id']);
        } else {
          await _supabase.from('raw_materials').insert({
            'name': item.name.trim(),
            'unit': item.unit,
            'current_price': item.unitPrice,
            'stock_qty': item.quantity,
          });
        }
      }

      await _loadMaterials();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ الفاتورة وتحديث أسعار الحاسبة والوصفات بنجاح!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ أثناء الحفظ: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المشتريات والمواد الخام'),
        actions: [
          IconButton(
            tooltip: 'سجل الفواتير',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const _InvoiceHistory())),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadMaterials,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isScanning ? null : _chooseImageSource,
        icon: _isScanning
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.document_scanner),
        label: Text(_isScanning ? 'جاري القراءة...' : 'فاتورة جديدة'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _materials.isEmpty
              ? const Center(
                  child: Text('لا توجد مواد خام بعد. اضغط على "فاتورة جديدة" للبدء.'),
                )
              : ListView.builder(
                  itemCount: _materials.length,
                  itemBuilder: (_, i) {
                    final m = _materials[i];
                    return ListTile(
                      onTap: () => _editPrice(m),
                      leading: const CircleAvatar(child: Icon(Icons.inventory_2)),
                      title: Text(m['name'].toString()),
                      subtitle: Text('المتوفر: ${m['stock_qty']} ${m['unit']}'),
                      trailing: Text(
                        '${m['current_price']} دج/${m['unit']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

/// سجل فواتير الشراء المحفوظة
class _InvoiceHistory extends StatelessWidget {
  const _InvoiceHistory();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('سجل الفواتير')),
      body: FutureBuilder(
        future: Supabase.instance.client
            .from('purchase_invoices')
            .select()
            .order('created_at', ascending: false)
            .limit(200),
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('تعذّر التحميل'));
          final data = snap.data;
          if (data == null) return const Center(child: CircularProgressIndicator());
          if (data.isEmpty) return const Center(child: Text('لا توجد فواتير'));
          return ListView(
            children: [
              for (final f in data)
                ExpansionTile(
                  leading: const Icon(Icons.receipt_long),
                  title: Text('${f['supplier_name']} · ${f['total_amount']} دج'),
                  subtitle: Text('${f['created_at']}'.split('T').first),
                  children: [
                    for (final i in (f['items_json'] as List))
                      ListTile(
                        dense: true,
                        title: Text('${(i as Map)['name']}'),
                        trailing: Text('${i['quantity']} ${i['unit']} × ${i['unit_price']}'),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
