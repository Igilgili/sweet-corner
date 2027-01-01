import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import 'package:flutter/services.dart';

import 'main.dart';

/// شريط تفاعلي لمتابعة حالة الطلب
class OrderProgressBar extends StatefulWidget {
  final String status;
  final bool isDelivery;
  final bool compact;
  const OrderProgressBar({
    super.key,
    required this.status,
    this.isDelivery = false,
    this.compact = false,
  });

  @override
  State<OrderProgressBar> createState() => _OrderProgressState();
}

class _OrderProgressState extends State<OrderProgressBar> with SingleTickerProviderStateMixin {
  static const _keys = ['new', 'preparing', 'ready', 'delivered'];
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
        ..repeat(reverse: true);
  int? _selected;

  @override
  void didUpdateWidget(OrderProgressBar old) {
    super.didUpdateWidget(old);
    if (old.status != widget.status) {
      _selected = null;
      HapticFeedback.mediumImpact();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.status == 'cancelled') {
      return const Text('❌ تم إلغاء هذا الطلب',
          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold));
    }
    final found = _keys.indexOf(widget.status);
    final current = found < 0 ? 0 : found;
    final target = current / (_keys.length - 1);

    final line = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: target),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeInOut,
      builder: (_, v, __) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(
          value: v,
          minHeight: widget.compact ? 5 : 8,
          color: kPrimary,
          backgroundColor: kPrimarySoft,
        ),
      ),
    );
    if (widget.compact) {
      return Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: line);
    }

    final labels = [
      'تم الاستلام',
      'قيد التحضير',
      widget.isDelivery ? 'جاهز للتوصيل' : 'جاهز للاستلام',
      widget.isDelivery ? 'تم التوصيل' : 'تم التسليم',
    ];
    final details = [
      'وصلنا طلبك، وسنبدأ تحضيره قريبًا.',
      'حلوياتك تُحضّر الآن 👩‍🍳',
      widget.isDelivery ? 'طلبك جاهز وسيخرج للتوصيل.' : 'طلبك جاهز، تفضل لاستلامه.',
      'تم تسليم طلبك، بالصحة والعافية 🎉',
    ];
    const icons = [Icons.receipt_long, Icons.cake, Icons.inventory_2, Icons.check_circle];
    final shown = _selected ?? current;

    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 28), child: line),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < _keys.length; i++)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selected = i);
                    },
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 1, end: i == current && current < 3 ? 1.18 : 1)
                          .animate(_pulse),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i <= current ? kPrimary : Colors.white,
                          border: Border.all(
                              color: i == shown ? kBrown : kPrimary, width: i == shown ? 3 : 1.5),
                        ),
                        child: Icon(icons[i], color: i <= current ? Colors.white : kPrimary),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text('${labels[shown]} · ${(target * 100).round()}%',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kBrown)),
        const SizedBox(height: 4),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Text(details[shown],
              key: ValueKey(shown),
              textAlign: TextAlign.center,
              style: const TextStyle(color: kMuted)),
        ),
      ],
    );
  }
}
