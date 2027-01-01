import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';

// ============================================================
//  التقييمات والتعليقات على المنتجات
// ============================================================
const Color _gold = Color(0xFFFFB300);

class ProductRating {
  final double avg;
  final int count;
  const ProductRating(this.avg, this.count);
}

/// متوسط تقييم كل منتج (مفتاحه رقم المنتج)
final ValueNotifier<Map<int, ProductRating>> ratingsNotifier =
    ValueNotifier<Map<int, ProductRating>>({});

Future<void> loadRatings() async {
  if (!cloudReady) return;
  try {
    final rows = await db.from('product_ratings').select();
    final map = <int, ProductRating>{};
    for (final r in List<Map<String, dynamic>>.from(rows)) {
      map[(r['product_id'] as num).toInt()] = ProductRating(
        double.tryParse('${r['avg_rating']}') ?? 0,
        (r['review_count'] as num).toInt(),
      );
    }
    ratingsNotifier.value = map;
  } catch (_) {
    // لا تقييمات إن لم يكن ملف reviews.sql منفَّذًا بعد
  }
}

/// معرّف عشوائي لهذا الهاتف: يسمح بتقييم واحد لكل منتج ويمكّن من تعديله لاحقًا
Future<String> deviceId() async {
  final p = await SharedPreferences.getInstance();
  var id = p.getString('device_id');
  if (id == null || id.length < 8) {
    final rnd = Random();
    id = '${DateTime.now().microsecondsSinceEpoch}-${rnd.nextInt(1 << 30)}-${rnd.nextInt(1 << 30)}';
    await p.setString('device_id', id);
  }
  return id;
}

String _two(int n) => n.toString().padLeft(2, '0');

String _fmtDay(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  return '\u200E${d.year}/${_two(d.month)}/${_two(d.day)}\u200E';
}

class StarsRow extends StatelessWidget {
  final double rating;
  final double size;
  const StarsRow({super.key, required this.rating, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            rating >= i
                ? Icons.star
                : (rating >= i - 0.5 ? Icons.star_half : Icons.star_border),
            color: _gold,
            size: size,
          ),
      ],
    );
  }
}

/// نجمة ومتوسط صغير تحت اسم المنتج في البطاقات
class RatingBadge extends StatelessWidget {
  final int productId;
  const RatingBadge({super.key, required this.productId});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<int, ProductRating>>(
      valueListenable: ratingsNotifier,
      builder: (context, map, _) {
        final r = map[productId];
        if (r == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              const Icon(Icons.star, color: _gold, size: 14),
              const SizedBox(width: 4),
              Text(
                '\u200E${r.avg.toStringAsFixed(1)}\u200E (\u200E${r.count}\u200E)',
                style: const TextStyle(fontSize: 12, color: kMuted),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================
//  قسم التقييمات داخل صفحة المنتج
// ============================================================
class ReviewsSection extends StatefulWidget {
  final Product product;
  const ReviewsSection({super.key, required this.product});

  @override
  State<ReviewsSection> createState() => _ReviewsSectionState();
}

class _ReviewsSectionState extends State<ReviewsSection> {
  List<Map<String, dynamic>> _reviews = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!cloudReady) {
      setState(() => _loading = false);
      return;
    }
    try {
      final rows = await db
          .from('reviews')
          .select('id,author_name,rating,comment,created_at')
          .eq('product_id', widget.product.id)
          .eq('is_visible', true)
          .order('created_at', ascending: false)
          .limit(50);
      _reviews = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      // الجدول غير جاهز أو لا اتصال
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _write() async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ReviewForm(product: widget.product),
    );
    if (done == true) {
      await _load();
      await loadRatings();
      if (mounted) {
        final m = ScaffoldMessenger.of(context);
        m.clearSnackBars();
        m.showSnackBar(const SnackBar(content: Text('شكرًا لتقييمك')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!cloudReady) return const SizedBox.shrink();
    final summary = ratingsNotifier.value[widget.product.id];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        Row(
          children: [
            const Expanded(
              child: Text(
                'التقييمات والتعليقات',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kBrown),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: _write,
              icon: const Icon(Icons.rate_review_outlined, size: 18),
              label: const Text('قيّم المنتج'),
            ),
          ],
        ),
        if (summary != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '\u200E${summary.avg.toStringAsFixed(1)}\u200E',
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: kBrown),
              ),
              const SizedBox(width: 10),
              StarsRow(rating: summary.avg, size: 22),
              const SizedBox(width: 8),
              Text('(${summary.count})', style: const TextStyle(color: kMuted)),
            ],
          ),
        ],
        const SizedBox(height: 10),
        if (_loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else if (_reviews.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'لا توجد تقييمات بعد. كن أول من يقيّم هذا المنتج.',
              style: TextStyle(color: kMuted),
            ),
          )
        else
          for (final r in _reviews)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${r['author_name']}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Text(
                        _fmtDay(r['created_at'] as String?),
                        style: const TextStyle(fontSize: 12, color: kMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  StarsRow(rating: (r['rating'] as num).toDouble(), size: 16),
                  if (('${r['comment'] ?? ''}').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text('${r['comment']}', style: const TextStyle(height: 1.5)),
                  ],
                ],
              ),
            ),
      ],
    );
  }
}

// ============================================================
//  نموذج كتابة التقييم
// ============================================================
class _ReviewForm extends StatefulWidget {
  final Product product;
  const _ReviewForm({required this.product});

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _comment = TextEditingController();
  int _rating = 0;
  bool _busy = false;
  bool _prefilling = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void dispose() {
    _name.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _prefill() async {
    try {
      final p = await SharedPreferences.getInstance();
      _name.text = p.getString('reviewer_name') ?? '';
      final id = await deviceId();
      final r = await db.rpc('my_review', params: {
        'p_product_id': widget.product.id,
        'p_device': id,
      });
      final m = Map<String, dynamic>.from(r as Map);
      if (m['found'] == true) {
        _rating = (m['rating'] as num).toInt();
        _comment.text = (m['comment'] ?? '') as String;
        _name.text = (m['author_name'] ?? _name.text) as String;
      }
    } catch (_) {
      // نموذج فارغ إن تعذّر جلب التقييم السابق
    }
    if (mounted) setState(() => _prefilling = false);
  }

  Future<void> _submit() async {
    if (_rating == 0) {
      setState(() => _error = 'اختر عدد النجوم');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await deviceId();
      final r = await db.rpc('add_review', params: {
        'p_product_id': widget.product.id,
        'p_name': _name.text.trim(),
        'p_rating': _rating,
        'p_comment': _comment.text.trim(),
        'p_device': id,
      });
      final m = Map<String, dynamic>.from(r as Map);
      if (m['ok'] == true) {
        final p = await SharedPreferences.getInstance();
        await p.setString('reviewer_name', _name.text.trim());
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      _error = (m['message'] ?? 'تعذّر الإرسال') as String;
    } catch (_) {
      _error = 'تعذّر الإرسال. تحقق من الاتصال.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'قيّم ${widget.product.name}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kBrown),
            ),
            const SizedBox(height: 12),
            if (_prefilling)
              const Center(child: CircularProgressIndicator(strokeWidth: 2))
            else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      iconSize: 38,
                      onPressed: () => setState(() => _rating = i),
                      icon: Icon(
                        i <= _rating ? Icons.star : Icons.star_border,
                        color: _gold,
                      ),
                    ),
                ],
              ),
              TextField(
                controller: _name,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: 'اسمك',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              TextField(
                controller: _comment,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'تعليقك (اختياري)',
                  prefixIcon: Icon(Icons.chat_bubble_outline),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('إرسال التقييم'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
