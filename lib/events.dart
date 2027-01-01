import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart';

const String _eventBucket = 'event-images';

String _date(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void _say(BuildContext context, String m) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

// ---------- شاشة الزبون ----------
class EventOrderScreen extends StatefulWidget {
  const EventOrderScreen({super.key});
  @override
  State<EventOrderScreen> createState() => _EventOrderScreenState();
}

class _EventOrderScreenState extends State<EventOrderScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _persons = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _day;
  XFile? _image;
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _persons.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day + 2);
    final d = await showDatePicker(
      context: context,
      locale: const Locale('fr'),
      initialDate: _day ?? first,
      firstDate: first,
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (d != null && mounted) setState(() => _day = d);
  }

  Future<void> _pickImage() async {
    final f = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1280,
      imageQuality: 80,
    );
    if (f != null && mounted) setState(() => _image = f);
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    if (_day == null) {
      _say(context, 'اختر تاريخ المناسبة');
      return;
    }
    if (!cloudReady) {
      _say(context, 'تعذّر الاتصال. تحقق من الإنترنت.');
      return;
    }
    setState(() => _sending = true);
    try {
      String? path;
      if (_image != null) {
        path = 'e_${DateTime.now().microsecondsSinceEpoch}.jpg';
        await db.storage.from(_eventBucket).uploadBinary(
              path,
              await _image!.readAsBytes(),
              fileOptions: const FileOptions(contentType: 'image/jpeg'),
            );
      }
      await db.from('event_orders').insert({
        'customer_name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'event_date': _date(_day!),
        'persons': int.parse(_persons.text.trim()),
        'notes': _notes.text.trim(),
        'image_path': path,
      });
      final text = 'السلام عليكم، أرسلت طلب مناسبة\n'
          'الاسم: ${_name.text.trim()}\n'
          'التاريخ: ${_date(_day!)}\n'
          'عدد الأشخاص: ${_persons.text.trim()}';
      if (!mounted) return;
      _say(context, 'وصلنا طلبك، سنتصل بك لتحديد السعر');
      Navigator.of(context).pop();
      await launchUrl(
        Uri.parse('https://wa.me/$kWhatsAppNumber?text=${Uri.encodeComponent(text)}'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      if (mounted) {
        _say(context, 'تعذّر إرسال الطلب. حاول لاحقًا أو اتصل بالمحل.');
        setState(() => _sending = false);
      }
    }
  }

  Widget _field(TextEditingController c, String label,
          {TextInputType? type, String? Function(String)? check, int lines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          keyboardType: type,
          maxLines: lines,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          validator: check == null ? null : (v) => check((v ?? '').trim()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طلبية مناسبة')),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(_name, 'الاسم', check: (v) => v.length < 2 ? 'أدخل اسمك' : null),
              _field(_phone, 'رقم الهاتف',
                  type: TextInputType.phone,
                  check: (v) => RegExp(r'^0[0-9]{8,9}$').hasMatch(v) ? null : 'رقم غير صحيح'),
              _field(_persons, 'عدد الأشخاص', type: TextInputType.number, check: (v) {
                final n = int.tryParse(v) ?? 0;
                return n < 1 || n > 2000 ? 'أدخل عددًا صحيحًا' : null;
              }),
              OutlinedButton.icon(
                onPressed: _pickDay,
                icon: const Icon(Icons.event),
                label: Text(_day == null ? 'تاريخ المناسبة' : _date(_day!)),
              ),
              OutlinedButton.icon(
                onPressed: _pickImage,
                icon: const Icon(Icons.image_outlined),
                label: Text(_image == null ? 'صورة التصميم (اختياري)' : 'تم اختيار الصورة ✓'),
              ),
              const SizedBox(height: 12),
              _field(_notes, 'تفاصيل: النكهة، الألوان، الكتابة', lines: 3),
              FilledButton(
                onPressed: _sending ? null : _send,
                child: Text(_sending ? 'جارٍ الإرسال...' : 'إرسال الطلب'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- شاشة المدير ----------
const Map<String, String> _states = {
  'new': 'جديد',
  'priced': 'تم التسعير',
  'confirmed': 'مؤكد',
  'done': 'تم',
  'cancelled': 'ملغى',
};

class AdminEventsScreen extends StatefulWidget {
  const AdminEventsScreen({super.key});
  @override
  State<AdminEventsScreen> createState() => _AdminEventsScreenState();
}

class _AdminEventsScreenState extends State<AdminEventsScreen> {
  List<Map<String, dynamic>>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await db
          .from('event_orders')
          .select()
          .order('created_at', ascending: false)
          .limit(100);
      if (mounted) setState(() => _rows = List<Map<String, dynamic>>.from(r));
    } catch (_) {
      if (mounted) _say(context, 'تعذّر تحميل الطلبات');
    }
  }

  Future<void> _update(int id, Map<String, dynamic> values) async {
    try {
      await db.from('event_orders').update(values).eq('id', id);
      await _load();
    } catch (_) {
      if (mounted) _say(context, 'تعذّر الحفظ');
    }
  }

  Future<void> _setPrice(Map<String, dynamic> r) async {
    final c = TextEditingController(text: '${r['price'] ?? ''}');
    final price = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('السعر (دج)'),
        content: TextField(controller: c, keyboardType: TextInputType.number),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(int.tryParse(c.text.trim())),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (price != null) await _update(r['id'] as int, {'price': price, 'status': 'priced'});
  }

  Future<void> _showImage(String path) async {
    try {
      final url = await db.storage.from(_eventBucket).createSignedUrl(path, 3600);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(url))),
      );
    } catch (_) {
      if (mounted) _say(context, 'تعذّر فتح الصورة');
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: const Text('طلبيات المناسبات')),
      body: rows == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (rows.isEmpty) const Center(child: Text('لا توجد طلبات بعد')),
                  for (final r in rows)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${r['customer_name']} · ${r['phone']}',
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                            Text('التاريخ: ${r['event_date']} · الأشخاص: ${r['persons']}'),
                            if ('${r['notes']}'.isNotEmpty) Text('${r['notes']}'),
                            if (r['price'] != null) Text('السعر: ${dzd(r['price'] as int)}'),
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                DropdownButton<String>(
                                  value: r['status'] as String,
                                  items: [
                                    for (final e in _states.entries)
                                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                                  ],
                                  onChanged: (v) => _update(r['id'] as int, {'status': v}),
                                ),
                                TextButton(
                                    onPressed: () => _setPrice(r), child: const Text('السعر')),
                                if (r['image_path'] != null)
                                  TextButton(
                                    onPressed: () => _showImage(r['image_path'] as String),
                                    child: const Text('الصورة'),
                                  ),
                                TextButton(
                                  onPressed: () => launchUrl(
                                    Uri.parse('tel:${r['phone']}'),
                                  ),
                                  child: const Text('اتصال'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
