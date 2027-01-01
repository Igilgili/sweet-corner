import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Widget جاهز للدمج داخل lib/baker_calculator.dart
/// يجلب المواد الخام وأسعارها المحدثة تلقائياً من جدول raw_materials في Supabase.
class RawMaterialPicker extends StatefulWidget {
  final void Function(String name, double unitPrice, String unit) onSelected;

  const RawMaterialPicker({super.key, required this.onSelected});

  @override
  State<RawMaterialPicker> createState() => _RawMaterialPickerState();
}

class _RawMaterialPickerState extends State<RawMaterialPicker> {
  List<Map<String, dynamic>> _materials = [];
  String? _selectedId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetchMaterials();
  }

  Future<void> _fetchMaterials() async {
    try {
      final data = await Supabase.instance.client
          .from('raw_materials')
          .select()
          .order('name');
      if (mounted) {
        setState(() {
          _materials = List<Map<String, dynamic>>.from(data);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(),
      );
    }

    if (_materials.isEmpty) {
      return const SizedBox.shrink();
    }

    return DropdownButtonFormField<String>(
      value: _selectedId,
      decoration: const InputDecoration(
        labelText: 'اختر مادة خام من المشتريات (لتعبئة السعر تلقائياً)',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.inventory_2_outlined),
      ),
      items: _materials.map((m) {
        final id = m['id'].toString();
        final name = m['name'].toString();
        final price = (m['current_price'] as num).toDouble();
        final unit = m['unit'].toString();
        return DropdownMenuItem<String>(
          value: id,
          child: Text('$name — ${price.toStringAsFixed(0)} دج / $unit'),
        );
      }).toList(),
      onChanged: (value) {
        if (value == null) return;
        setState(() => _selectedId = value);
        final selected = _materials.firstWhere((m) => m['id'].toString() == value);
        widget.onSelected(
          selected['name'].toString(),
          (selected['current_price'] as num).toDouble(),
          selected['unit'].toString(),
        );
      },
    );
  }
}
