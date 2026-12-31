import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'main.dart';

// ============================================================
//  baker_calculator.dart — حاسبة ركن الحلويات (مطبخك بين يديك)
//  4 أدوات احترافية متكاملة:
//  1) حاسبة المقادير والوحدات (تحويل الوزن والسوائل + الكأس والملعقة للغرام حسب المادة)
//  2) حاسبة التكلفة (جدول DataTable + نسبة هدر + أتعاب وغاز وتغليف + حفظ في Supabase + Excel CSV)
//  3) تحويل الوصفات (تغيير عدد القطع + تغيير حجم القالب الدائري/المستطيل)
//  4) حاسبة الأرباح (هامش الربح، سعر الجملة، تقريب السعر، حساب عكسي، بالحبة/العلبة/الكيلو)
// ============================================================

class PresetIngredient {
  final String category;
  final String name;
  final String unit;
  final double defaultPackPrice;
  final double defaultPackQty;
  final String packUnit;
  final double? gramsPerCup; // وزن 1 كأس (240 مل) بالغرام لهذه المادة
  final double? gramsPerTbsp; // وزن 1 ملعقة كبيرة بالغرام

  const PresetIngredient({
    required this.category,
    required this.name,
    required this.unit,
    required this.defaultPackPrice,
    required this.defaultPackQty,
    String? packUnit,
    this.gramsPerCup,
    this.gramsPerTbsp,
  }) : packUnit = packUnit ?? unit;
}

const List<String> kIngredientCategories = [
  'الكل',
  'الدقيق والسميد',
  'الدهون والألبان والبيض',
  'السكريات والعسل',
  'المكسرات والفواكه الجافة',
  'الشوكولاتة والحشوات',
  'النكهات والعطورات',
  'الملونات الغذائية',
  'المواد الحافظة والمحسنات',
  'العجائن والتزيين',
  'الفواكه الطازجة',
  'مواد التغليف',
  'مصاريف التشغيل',
];

const List<String> kCalcUnits = ['غ', 'كغ', 'مل', 'لتر', 'كأس', 'ملعقة كبيرة', 'حبة', 'قطرة', 'علبة'];

double _unitFactor(String unit) {
  switch (unit) {
    case 'كغ':
    case 'لتر':
      return 1000.0;
    case 'كأس':
      return 240.0;
    case 'ملعقة كبيرة':
      return 15.0;
    case 'غ':
    case 'مل':
    default:
      return 1.0;
  }
}

bool _isWeight(String unit) => unit == 'غ' || unit == 'كغ';
bool _isVolume(String unit) => unit == 'مل' || unit == 'لتر' || unit == 'كأس' || unit == 'ملعقة كبيرة';

double convertUnitQty(double qty, String fromUnit, String toUnit) {
  if (fromUnit == toUnit) return qty;
  if ((_isWeight(fromUnit) && _isWeight(toUnit)) ||
      (_isVolume(fromUnit) && _isVolume(toUnit))) {
    return qty * (_unitFactor(fromUnit) / _unitFactor(toUnit));
  }
  return qty;
}

double roundPrice(double value, int step) {
  if (step <= 1) return value;
  return (value / step).round() * step.toDouble();
}

const List<PresetIngredient> kPresetIngredients = [
  // 1. الدقيق والسميد والحبوب
  PresetIngredient(category: 'الدقيق والسميد', name: 'فرينة T45 / حلويات', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 150, defaultPackQty: 1, gramsPerCup: 125, gramsPerTbsp: 10),
  PresetIngredient(category: 'الدقيق والسميد', name: 'فرينة T55', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 90, defaultPackQty: 1, gramsPerCup: 125, gramsPerTbsp: 10),
  PresetIngredient(category: 'الدقيق والسميد', name: 'سميد رقيق', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 100, defaultPackQty: 1, gramsPerCup: 165, gramsPerTbsp: 12),
  PresetIngredient(category: 'الدقيق والسميد', name: 'سميد متوسط', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 100, defaultPackQty: 1, gramsPerCup: 170, gramsPerTbsp: 13),
  PresetIngredient(category: 'الدقيق والسميد', name: 'سميد خشن (قلب اللوز)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 110, defaultPackQty: 1, gramsPerCup: 175, gramsPerTbsp: 14),
  PresetIngredient(category: 'الدقيق والسميد', name: 'نشاء الذرة (مايزينا)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 300, defaultPackQty: 1, gramsPerCup: 120, gramsPerTbsp: 10),
  PresetIngredient(category: 'الدقيق والسميد', name: 'دقيق اللوز', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2800, defaultPackQty: 1, gramsPerCup: 100, gramsPerTbsp: 8),
  PresetIngredient(category: 'الدقيق والسميد', name: 'دقيق الأرز', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 350, defaultPackQty: 1, gramsPerCup: 160, gramsPerTbsp: 12),
  PresetIngredient(category: 'الدقيق والسميد', name: 'شوفان', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 400, defaultPackQty: 1, gramsPerCup: 90, gramsPerTbsp: 7),
  PresetIngredient(category: 'الدقيق والسميد', name: 'خميرة خبز جافة', unit: 'غ', packUnit: 'غ', defaultPackPrice: 250, defaultPackQty: 125, gramsPerTbsp: 10),
  PresetIngredient(category: 'الدقيق والسميد', name: 'خميرة كيميائية (بيكنج باودر)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 25, defaultPackQty: 10, gramsPerTbsp: 12),
  PresetIngredient(category: 'الدقيق والسميد', name: 'بيكربونات الصوديوم', unit: 'غ', packUnit: 'غ', defaultPackPrice: 100, defaultPackQty: 100, gramsPerTbsp: 14),

  // 2. الدهون والألبان والبيض والماء
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'ماء (شرب / مقطر للتحضير)', unit: 'مل', packUnit: 'لتر', defaultPackPrice: 0, defaultPackQty: 1, gramsPerCup: 240, gramsPerTbsp: 15),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'ماء معدني / قارورة', unit: 'مل', packUnit: 'لتر', defaultPackPrice: 30, defaultPackQty: 1, gramsPerCup: 240, gramsPerTbsp: 15),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'بيض كامل', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 20, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'صفار بيض', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 15, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'بياض بيض', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 10, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'زبدة طبيعية', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1800, defaultPackQty: 1, gramsPerCup: 225, gramsPerTbsp: 15),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'مارغرين توريق (فيوتاج)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 480, defaultPackQty: 500, gramsPerCup: 225, gramsPerTbsp: 15),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'مارغرين حلويات (أوبلين/صول)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 380, defaultPackQty: 500, gramsPerCup: 225, gramsPerTbsp: 15),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'سمن (مدينة / نباتي)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 650, defaultPackQty: 500, gramsPerCup: 210, gramsPerTbsp: 14),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'زيت نباتي', unit: 'مل', packUnit: 'لتر', defaultPackPrice: 150, defaultPackQty: 1, gramsPerCup: 220, gramsPerTbsp: 14),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'زيت جوز الهند', unit: 'مل', packUnit: 'مل', defaultPackPrice: 800, defaultPackQty: 500, gramsPerCup: 220, gramsPerTbsp: 14),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب سائل', unit: 'مل', packUnit: 'لتر', defaultPackPrice: 120, defaultPackQty: 1, gramsPerCup: 240, gramsPerTbsp: 15),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب بودرة (لحظة)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 650, defaultPackQty: 500, gramsPerCup: 110, gramsPerTbsp: 8),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'كريمة سائلة (هوبلا/فريش)', unit: 'مل', packUnit: 'لتر', defaultPackPrice: 750, defaultPackQty: 1, gramsPerCup: 240, gramsPerTbsp: 15),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'بودرة شانتيي', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1200, defaultPackQty: 1, gramsPerCup: 120, gramsPerTbsp: 10),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'جبن ماسكاربون', unit: 'غ', packUnit: 'غ', defaultPackPrice: 950, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'جبن كريمي للحلويات', unit: 'غ', packUnit: 'غ', defaultPackPrice: 600, defaultPackQty: 400),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب مكثف محلى (نيسلي)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 480, defaultPackQty: 397, gramsPerCup: 305, gramsPerTbsp: 20),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب مكثف كراميل', unit: 'غ', packUnit: 'غ', defaultPackPrice: 550, defaultPackQty: 397, gramsPerCup: 310, gramsPerTbsp: 20),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'ياغورت طبيعي / رايب', unit: 'غ', packUnit: 'غ', defaultPackPrice: 50, defaultPackQty: 100, gramsPerCup: 245, gramsPerTbsp: 15),

  // 3. السكريات والعسل والشرابات
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر أبيض خشن', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 95, defaultPackQty: 1, gramsPerCup: 200, gramsPerTbsp: 15),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر ناعم (قلاصي)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 200, defaultPackQty: 1, gramsPerCup: 120, gramsPerTbsp: 10),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر بني (كاسوناد)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 450, defaultPackQty: 1, gramsPerCup: 210, gramsPerTbsp: 15),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر فانيلا', unit: 'غ', packUnit: 'غ', defaultPackPrice: 20, defaultPackQty: 10),
  PresetIngredient(category: 'السكريات والعسل', name: 'عسل طبيعي', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 3500, defaultPackQty: 1, gramsPerCup: 330, gramsPerTbsp: 21),
  PresetIngredient(category: 'السكريات والعسل', name: 'عسل صناعي (المرجان)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 450, defaultPackQty: 1, gramsPerCup: 330, gramsPerTbsp: 21),
  PresetIngredient(category: 'السكريات والعسل', name: 'جلوكوز سائل', unit: 'غ', packUnit: 'غ', defaultPackPrice: 400, defaultPackQty: 500, gramsPerCup: 340, gramsPerTbsp: 22),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر إنفيرت / تريمولين', unit: 'غ', packUnit: 'غ', defaultPackPrice: 600, defaultPackQty: 500),
  PresetIngredient(category: 'السكريات والعسل', name: 'شراب (سيرو) نكهات', unit: 'مل', packUnit: 'مل', defaultPackPrice: 450, defaultPackQty: 500, gramsPerCup: 280, gramsPerTbsp: 18),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر لؤلؤي للتزيين', unit: 'غ', packUnit: 'غ', defaultPackPrice: 500, defaultPackQty: 250),

  // 4. المكسرات والفواكه الجافة
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز بقشوره', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1800, defaultPackQty: 1, gramsPerCup: 145),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز مقشر (أبيض)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2400, defaultPackQty: 1, gramsPerCup: 140),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز شرائح (إيفيلي)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2600, defaultPackQty: 1, gramsPerCup: 95),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز كونكاسي', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2500, defaultPackQty: 1, gramsPerCup: 120),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'جوز (قرعاع)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2200, defaultPackQty: 1, gramsPerCup: 115),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'فستق (بيستاش)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 5500, defaultPackQty: 1, gramsPerCup: 125),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'بندق (نوازيت)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 3200, defaultPackQty: 1, gramsPerCup: 135),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'كاوكاو مقشر / محمص', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 650, defaultPackQty: 1, gramsPerCup: 145),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'جوز الهند (نواد كوكو)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 900, defaultPackQty: 1, gramsPerCup: 85),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'جلجلان (سمسم)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 800, defaultPackQty: 1, gramsPerCup: 145),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'غرس / تمر', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 500, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'زبيب', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 900, defaultPackQty: 1, gramsPerCup: 150),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'تين مجفف', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1400, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'مشمش مجفف', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1600, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'فواكه مسكرة (كومفي)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 900, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'كرز معسل (سوريز كونفيت)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1400, defaultPackQty: 1),

  // 5. الشوكولاتة والكاكاو والحشوات
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة سوداء (70%/55%)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1600, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة بالحليب', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1400, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة بيضاء', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1500, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة غلاصاج (دادا/أومباسادور)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 650, defaultPackQty: 500),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'حبيبات شوكولاتة (بيبيت)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1200, defaultPackQty: 1, gramsPerCup: 170),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كاكاو مر', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1400, defaultPackQty: 1, gramsPerCup: 100, gramsPerTbsp: 8),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كاكاو محلى', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 800, defaultPackQty: 1, gramsPerCup: 120, gramsPerTbsp: 10),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'براليني (لوز / بندق)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2800, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كريمة البندق (نوتيلا/أوبتيلا)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 950, defaultPackQty: 750),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'زبدة الفول السوداني', unit: 'غ', packUnit: 'غ', defaultPackPrice: 600, defaultPackQty: 500),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كريمة الفستق', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 3800, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كريمة اللوتس (سبيكولوس)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 1400, defaultPackQty: 400),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'مربى (مشمش / فراولة)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 350, defaultPackQty: 500),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'فويتين (Feuilletine)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1800, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كنافة محمصة (قطايف)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 700, defaultPackQty: 500),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'بسكويت مطحون (ماكاو/لوتس)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 500, defaultPackQty: 500),

  // 6. النكهات والعطورات
  PresetIngredient(category: 'النكهات والعطورات', name: 'فانيليا سائلة', unit: 'مل', packUnit: 'مل', defaultPackPrice: 250, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'فانيليا بودرة', unit: 'غ', packUnit: 'غ', defaultPackPrice: 200, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'ماء الزهر (مقطر)', unit: 'مل', packUnit: 'مل', defaultPackPrice: 180, defaultPackQty: 500, gramsPerCup: 240, gramsPerTbsp: 15),
  PresetIngredient(category: 'النكهات والعطورات', name: 'ماء الورد', unit: 'مل', packUnit: 'مل', defaultPackPrice: 200, defaultPackQty: 500, gramsPerCup: 240, gramsPerTbsp: 15),
  PresetIngredient(category: 'النكهات والعطورات', name: 'روح اللوز المر', unit: 'قطرة', packUnit: 'قطرة', defaultPackPrice: 200, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة البندق (Arôme)', unit: 'مل', packUnit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة الكراميل', unit: 'مل', packUnit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة القهوة / نيسكافي', unit: 'غ', packUnit: 'غ', defaultPackPrice: 600, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة الفستق', unit: 'مل', packUnit: 'مل', defaultPackPrice: 300, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة الفراولة', unit: 'مل', packUnit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة الليمون', unit: 'مل', packUnit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة البرتقال', unit: 'مل', packUnit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة التوت (فرامبواز)', unit: 'مل', packUnit: 'مل', defaultPackPrice: 300, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة جوز الهند', unit: 'مل', packUnit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة الموز', unit: 'مل', packUnit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'قرفة مطحونة', unit: 'غ', packUnit: 'غ', defaultPackPrice: 250, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'قرنفل مطحون', unit: 'غ', packUnit: 'غ', defaultPackPrice: 350, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'هيل مطحون', unit: 'غ', packUnit: 'غ', defaultPackPrice: 800, defaultPackQty: 100),

  // 7. الملونات الغذائية
  PresetIngredient(category: 'الملونات الغذائية', name: 'ملون أبيض (ديوكسيد التيتانيوم)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 300, defaultPackQty: 50),
  PresetIngredient(category: 'الملونات الغذائية', name: 'ملون سائل (أحمر/وردي/أخضر/أزرق...)', unit: 'قطرة', packUnit: 'قطرة', defaultPackPrice: 150, defaultPackQty: 100),
  PresetIngredient(category: 'الملونات الغذائية', name: 'ملون جل (للشانتيي وعجينة السكر)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 350, defaultPackQty: 30),
  PresetIngredient(category: 'الملونات الغذائية', name: 'ملون بودرة للشوكولاتة (Liposoluble)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 450, defaultPackQty: 20),
  PresetIngredient(category: 'الملونات الغذائية', name: 'ملون مائي (Hydrosoluble)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 350, defaultPackQty: 20),
  PresetIngredient(category: 'الملونات الغذائية', name: 'لماع غذائي (ناكري / ذهبي / فضي)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 400, defaultPackQty: 10),
  PresetIngredient(category: 'الملونات الغذائية', name: 'ورق الذهب / الفضة الغذائي', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 300, defaultPackQty: 5),
  PresetIngredient(category: 'الملونات الغذائية', name: 'سبراي ملون قطيفة (Velours)', unit: 'علبة', packUnit: 'علبة', defaultPackPrice: 1800, defaultPackQty: 1),

  // 8. المواد الحافظة والمثبتات والمحسنات
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'مثبت الكريمة (Fixe-chantilly)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 120, defaultPackQty: 20),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'محسن كيك / جينواز (SP)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 450, defaultPackQty: 200),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'جيلاتين حلال (بودرة / أوراق)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 500, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'أغار أغار (جيلاتين نباتي)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 700, defaultPackQty: 50),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'بيكتين (Pectine)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 800, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'حمض الستريك (حجر الليم)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 150, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'غلسرين غذائي', unit: 'مل', packUnit: 'مل', defaultPackPrice: 350, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'صمغ الزانثان (Xanthane)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 600, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'CMC (تايلوز لعجينة السكر)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 500, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'سوربات البوتاسيوم (E202 حافظ)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 400, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'ناباج شفاف (Nappage)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 450, defaultPackQty: 500),

  // 9. العجائن والتزيين
  PresetIngredient(category: 'العجائن والتزيين', name: 'عجينة السكر (بيضاء / ملونة)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 550, defaultPackQty: 1),
  PresetIngredient(category: 'العجائن والتزيين', name: 'عجينة اللوز (Marzipan)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1800, defaultPackQty: 1),
  PresetIngredient(category: 'العجائن والتزيين', name: 'عجينة فيلو / ديول', unit: 'علبة', packUnit: 'علبة', defaultPackPrice: 180, defaultPackQty: 1),
  PresetIngredient(category: 'العجائن والتزيين', name: 'عجينة مورقة جاهزة', unit: 'غ', packUnit: 'غ', defaultPackPrice: 400, defaultPackQty: 500),
  PresetIngredient(category: 'العجائن والتزيين', name: 'سبرينكلز / فيرميسيل', unit: 'غ', packUnit: 'غ', defaultPackPrice: 450, defaultPackQty: 250),
  PresetIngredient(category: 'العجائن والتزيين', name: 'لؤلؤ غذائي (Perles)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 500, defaultPackQty: 100),
  PresetIngredient(category: 'العجائن والتزيين', name: 'ورود سكر جاهزة', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 40, defaultPackQty: 1),
  PresetIngredient(category: 'العجائن والتزيين', name: 'صورة غذائية (ويفر / شوقر شيت)', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 450, defaultPackQty: 1),

  // 10. الفواكه الطازجة
  PresetIngredient(category: 'الفواكه الطازجة', name: 'ليمون (قارص)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 250, defaultPackQty: 1),
  PresetIngredient(category: 'الفواكه الطازجة', name: 'برتقال', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 200, defaultPackQty: 1),
  PresetIngredient(category: 'الفواكه الطازجة', name: 'فراولة', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 450, defaultPackQty: 1),
  PresetIngredient(category: 'الفواكه الطازجة', name: 'موز', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 450, defaultPackQty: 1),
  PresetIngredient(category: 'الفواكه الطازجة', name: 'توت (فرامبواز / بلوبيري)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1800, defaultPackQty: 1),
  PresetIngredient(category: 'الفواكه الطازجة', name: 'بيوريه فواكه جاهز', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1600, defaultPackQty: 1),

  // 11. مواد التغليف والتقديم
  PresetIngredient(category: 'مواد التغليف', name: 'علبة حلويات صغيرة', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 35, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'علبة حلويات متوسطة', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 60, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'علبة حلويات كبيرة / أعراس', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 120, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'علبة كب كيك', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 80, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'قاعدة كيك كرتونية (Board)', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 70, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'كيسات (Caissettes) عادية', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 2, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'كيسات فاخرة / دانتيل', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 8, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'أكياس سيلوفان شفافة', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 5, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'شريط ساتان / زينة', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 15, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'ملصق شعار المحل (Sticker)', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 5, defaultPackQty: 1),

  // 12. مصاريف التشغيل
  PresetIngredient(category: 'مصاريف التشغيل', name: 'غاز (فرن)', unit: 'علبة', packUnit: 'علبة', defaultPackPrice: 150, defaultPackQty: 1),
  PresetIngredient(category: 'مصاريف التشغيل', name: 'كهرباء وماء', unit: 'علبة', packUnit: 'علبة', defaultPackPrice: 100, defaultPackQty: 1),
  PresetIngredient(category: 'مصاريف التشغيل', name: 'يد عاملة / تحضير', unit: 'علبة', packUnit: 'علبة', defaultPackPrice: 500, defaultPackQty: 1),
];

class CalcIngredient {
  String name;
  double qty;
  String unit;
  double packPrice;
  double packQty;
  String packUnit;

  CalcIngredient({
    required this.name,
    required this.qty,
    required this.unit,
    required this.packPrice,
    required this.packQty,
    String? packUnit,
  }) : packUnit = packUnit ?? unit;

  double get cost {
    if (packQty <= 0) return 0;
    final usedInPackUnit = convertUnitQty(qty, unit, packUnit);
    return (usedInPackUnit / packQty) * packPrice;
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'qty': qty,
        'unit': unit,
        'pack_price': packPrice,
        'pack_qty': packQty,
        'pack_unit': packUnit,
      };

  factory CalcIngredient.fromMap(Map<String, dynamic> m) {
    final u = '${m['unit'] ?? 'غ'}';
    return CalcIngredient(
      name: '${m['name'] ?? ''}',
      qty: (m['qty'] as num?)?.toDouble() ?? 0,
      unit: u,
      packPrice: (m['pack_price'] as num?)?.toDouble() ?? 0,
      packQty: (m['pack_qty'] as num?)?.toDouble() ?? 1,
      packUnit: '${m['pack_unit'] ?? u}',
    );
  }
}

class SavedRecipe {
  final int? id;
  final String name;
  final int basePieces;
  final double netWeightGrams;
  final List<CalcIngredient> ingredients;
  final double laborCost;
  final double utilitiesCost;
  final double packagingCost;
  final double wastePercent;
  final double profitMargin;

  const SavedRecipe({
    this.id,
    required this.name,
    required this.basePieces,
    this.netWeightGrams = 1000,
    required this.ingredients,
    this.laborCost = 0,
    this.utilitiesCost = 0,
    this.packagingCost = 0,
    this.wastePercent = 0,
    this.profitMargin = 40,
  });

  double get rawIngredientsCost =>
      ingredients.fold<double>(0, (sum, i) => sum + i.cost);
  double get wasteCost => rawIngredientsCost * (wastePercent / 100);
  double get extraCost => laborCost + utilitiesCost + packagingCost;
  double get totalCost => rawIngredientsCost + wasteCost + extraCost;
  double get finalRecipePrice => totalCost * (1 + profitMargin / 100);
  double get unitCost => basePieces <= 0 ? 0 : totalCost / basePieces;
  double get unitSellPrice => basePieces <= 0 ? 0 : finalRecipePrice / basePieces;
  double get kgSellPrice {
    final kg = netWeightGrams / 1000.0;
    return kg <= 0 ? 0 : finalRecipePrice / kg;
  }

  factory SavedRecipe.fromMap(Map<String, dynamic> m) {
    final raw = (m['ingredients'] as List?) ?? const [];
    final extra = (m['extra_cost'] as num?)?.toDouble() ?? 0;
    return SavedRecipe(
      id: (m['id'] as num?)?.toInt(),
      name: '${m['name'] ?? ''}',
      basePieces: (m['base_pieces'] as num?)?.toInt() ?? 1,
      netWeightGrams: (m['net_weight_grams'] as num?)?.toDouble() ?? 1000,
      ingredients: raw
          .map((e) => CalcIngredient.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      laborCost: (m['labor_cost'] as num?)?.toDouble() ?? extra,
      utilitiesCost: (m['utilities_cost'] as num?)?.toDouble() ?? 0,
      packagingCost: (m['packaging_cost'] as num?)?.toDouble() ?? 0,
      wastePercent: (m['waste_percent'] as num?)?.toDouble() ?? 0,
      profitMargin: (m['profit_margin'] as num?)?.toDouble() ?? 40,
    );
  }
}

String _fmtNum(double v) {
  if (v == v.roundToDouble()) return v.round().toString();
  return v.toStringAsFixed(1);
}

String _fmtDzd(double v) => dzd(v.round());

String _csvEsc(String s) => '"${s.replaceAll('"', '""')}"';

Future<void> exportRecipeToExcelCsv(BuildContext context, SavedRecipe r) async {
  final buf = StringBuffer();
  buf.write('\uFEFF');
  buf.writeln('الوصفة,${_csvEsc(r.name)}');
  buf.writeln('عدد الحبات,${r.basePieces}');
  buf.writeln('الوزن الصافي (غ),${_fmtNum(r.netWeightGrams)}');
  buf.writeln('تكلفة المكونات,${r.rawIngredientsCost.toStringAsFixed(2)}');
  buf.writeln('نسبة الهدر (%),${r.wastePercent.toStringAsFixed(1)}');
  buf.writeln('تكلفة الهدر,${r.wasteCost.toStringAsFixed(2)}');
  buf.writeln('الأتعاب,${r.laborCost.toStringAsFixed(2)}');
  buf.writeln('الكهرباء والغاز,${r.utilitiesCost.toStringAsFixed(2)}');
  buf.writeln('التغليف,${r.packagingCost.toStringAsFixed(2)}');
  buf.writeln('التكلفة النهائية,${r.totalCost.toStringAsFixed(2)}');
  buf.writeln('هامش الربح (%),${r.profitMargin.toStringAsFixed(1)}');
  buf.writeln('السعر النهائي للوصفة,${r.finalRecipePrice.toStringAsFixed(2)}');
  buf.writeln('سعر بيع الحبة,${r.unitSellPrice.toStringAsFixed(2)}');
  buf.writeln('سعر بيع الكيلو,${r.kgSellPrice.toStringAsFixed(2)}');
  buf.writeln('');
  buf.writeln('المكون,الكمية,الوحدة,سعر العبوة,حجم العبوة,وحدة العبوة,التكلفة');
  for (final it in r.ingredients) {
    buf.writeln(
      '${_csvEsc(it.name)},${it.qty},${_csvEsc(it.unit)},${it.packPrice},${it.packQty},${_csvEsc(it.packUnit)},${it.cost.toStringAsFixed(2)}',
    );
  }
  await Clipboard.setData(ClipboardData(text: buf.toString()));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('تم نسخ بيانات Excel (CSV) للحافظة — الصقها مباشرة في Excel أو جدول البيانات.'),
    ),
  );
}

// ============================================================
//  الشاشة الرئيسية: حاسبة ركن الحلويات — مطبخك بين يديك (4 بطاقات)
// ============================================================
class BakerCalculatorScreen extends StatelessWidget {
  const BakerCalculatorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حاسبة ركن الحلويات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            '🧁 حاسبة ركن الحلويات',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: kBrown),
          ),
          const SizedBox(height: 4),
          const Text(
            'مطبخك بين يديك · احسب المقادير والتكلفة والأرباح بكل سهولة.',
            style: TextStyle(color: kMuted, fontSize: 13),
          ),
          const SizedBox(height: 18),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 0.92,
            children: [
              _HubCard(
                bg: const Color(0xFFFDF3E7),
                iconColor: const Color(0xFFB36B1E),
                icon: Icons.balance,
                title: 'حاسبة المقادير',
                subtitle: 'التحويل بين الوحدات والكميات',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const IngredientsConverterScreen()),
                ),
              ),
              _HubCard(
                bg: const Color(0xFFEBF6EE),
                iconColor: const Color(0xFF2E7D32),
                icon: Icons.calculate_outlined,
                title: 'حاسبة التكلفة',
                subtitle: 'تكلفة كل وصفة وقطعة (جدول)',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const RecipeCostStudioScreen()),
                ),
              ),
              _HubCard(
                bg: const Color(0xFFF3EBF8),
                iconColor: const Color(0xFF6A1B9A),
                icon: Icons.transform,
                title: 'تحويل الوصفات',
                subtitle: 'تغيير عدد القطع والقوالب',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const RecipeScalerScreen()),
                ),
              ),
              _HubCard(
                bg: const Color(0xFFEBF3FC),
                iconColor: const Color(0xFF1565C0),
                icon: Icons.account_balance_wallet_outlined,
                title: 'حاسبة الأرباح',
                subtitle: 'سعر البيع وهامش الربح',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ProfitCalculatorScreen()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            elevation: 0,
            color: const Color(0xFFFCEBF0),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              leading: const CircleAvatar(
                backgroundColor: Colors.white,
                child: Icon(Icons.menu_book_outlined, color: kPrimary),
              ),
              title: const Text('الوصفات المنجزة والمحفوظة', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('مرتبطة بجدول recipes في Supabase مع تصدير Excel (CSV)'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SavedRecipesScreen()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HubCard extends StatelessWidget {
  final Color bg;
  final Color iconColor;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _HubCard({
    required this.bg,
    required this.iconColor,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 38, color: iconColor),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kBrown),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: iconColor.withValues(alpha: 0.9), height: 1.35),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
//  1) حاسبة المقادير والوحدات (التحويل الذكي للكأس/الملعقة إلى غرامات حسب المادة)
// ============================================================
class IngredientsConverterScreen extends StatefulWidget {
  const IngredientsConverterScreen({super.key});

  @override
  State<IngredientsConverterScreen> createState() => _IngredientsConverterScreenState();
}

class _IngredientsConverterScreenState extends State<IngredientsConverterScreen> {
  final _qtyCtrl = TextEditingController(text: '1');
  String _selectedCat = 'الكل';
  String _query = '';
  PresetIngredient _selected = kPresetIngredients.first;
  String _fromUnit = 'كأس';

  @override
  void dispose() {
    _qtyCtrl.dispose();
    super.dispose();
  }

  double get _qty => double.tryParse(_qtyCtrl.text.trim()) ?? 0;

  double get _inGramsOrMl {
    if (_fromUnit == 'كأس') return _qty * (_selected.gramsPerCup ?? 240);
    if (_fromUnit == 'ملعقة كبيرة') return _qty * (_selected.gramsPerTbsp ?? 15);
    if (_fromUnit == 'كغ' || _fromUnit == 'لتر') return _qty * 1000;
    return _qty;
  }

  @override
  Widget build(BuildContext context) {
    final gOrMl = _inGramsOrMl;
    final cups = (_selected.gramsPerCup ?? 240) == 0 ? 0 : gOrMl / (_selected.gramsPerCup ?? 240);
    final tbsp = (_selected.gramsPerTbsp ?? 15) == 0 ? 0 : gOrMl / (_selected.gramsPerTbsp ?? 15);

    final filtered = kPresetIngredients.where((p) {
      final okCat = _selectedCat == 'الكل' || p.category == _selectedCat;
      final okQ = _query.isEmpty || p.name.contains(_query);
      return okCat && okQ;
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('حاسبة المقادير والوحدات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF3E7),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_selected.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kBrown)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _qtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'الكمية',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(borderSide: BorderSide.none),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    DropdownButton<String>(
                      value: _fromUnit,
                      items: const [
                        DropdownMenuItem(value: 'كأس', child: Text('كأس (240 مل)')),
                        DropdownMenuItem(value: 'ملعقة كبيرة', child: Text('ملعقة كبيرة')),
                        DropdownMenuItem(value: 'غ', child: Text('غرام (غ)')),
                        DropdownMenuItem(value: 'كغ', child: Text('كيلوغرام (كغ)')),
                        DropdownMenuItem(value: 'مل', child: Text('ملليلتر (مل)')),
                        DropdownMenuItem(value: 'لتر', child: Text('لتر')),
                      ],
                      onChanged: (v) => setState(() => _fromUnit = v ?? _fromUnit),
                    ),
                  ],
                ),
                const Divider(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _metricBox('${_fmtNum(gOrMl)} ${_selected.unit == 'مل' ? 'مل' : 'غ'}', 'بالوزن/الحجم'),
                    _metricBox('${cups.toStringAsFixed(2)} كأس', 'بالكأس'),
                    _metricBox('${tbsp.toStringAsFixed(1)} م.ك', 'بالملعقة'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text('اختر المادة من القائمة الشاملة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          TextField(
            onChanged: (v) => setState(() => _query = v.trim()),
            decoration: InputDecoration(
              hintText: 'ابحث: فرينة، سكر، عسل، زبدة، لوز، ماء، بيض...',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final c in kIngredientCategories)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      label: Text(c, style: const TextStyle(fontSize: 12)),
                      selected: _selectedCat == c,
                      onSelected: (_) => setState(() => _selectedCat = c),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          for (final p in filtered)
            Card(
              elevation: 0,
              color: _selected.name == p.name ? kPrimarySoft : Colors.white,
              margin: const EdgeInsets.symmetric(vertical: 3),
              child: ListTile(
                title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${p.category}${p.gramsPerCup != null ? ' · 1 كأس ≈ ${_fmtNum(p.gramsPerCup!)} غ/مل' : ''}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: _selected.name == p.name
                    ? const Icon(Icons.check_circle, color: kPrimary)
                    : null,
                onTap: () => setState(() => _selected = p),
              ),
            ),
        ],
      ),
    );
  }

  Widget _metricBox(String val, String label) => Column(
        children: [
          Text(val, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kPrimary)),
          Text(label, style: const TextStyle(fontSize: 11, color: kMuted)),
        ],
      );
}

// ============================================================
//  2) حاسبة التكلفة (جدول DataTable + هدر + مصاريف + حفظ + تصدير Excel)
// ============================================================
class RecipeCostStudioScreen extends StatefulWidget {
  final SavedRecipe? initialRecipe;
  const RecipeCostStudioScreen({super.key, this.initialRecipe});

  @override
  State<RecipeCostStudioScreen> createState() => _RecipeCostStudioScreenState();
}

class _RecipeCostStudioScreenState extends State<RecipeCostStudioScreen> {
  final _nameCtrl = TextEditingController();
  final _piecesCtrl = TextEditingController(text: '30');
  final _weightCtrl = TextEditingController(text: '1000');
  final _laborCtrl = TextEditingController(text: '0');
  final _utilitiesCtrl = TextEditingController(text: '0');
  final _packagingCtrl = TextEditingController(text: '0');
  final _marginCtrl = TextEditingController(text: '40');
  final List<CalcIngredient> _items = [];

  double _wastePercent = 0;
  bool _isWholesale = false;
  int _roundStep = 10;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.initialRecipe;
    if (r != null) {
      _nameCtrl.text = r.name;
      _piecesCtrl.text = '${r.basePieces}';
      _weightCtrl.text = _fmtNum(r.netWeightGrams);
      _laborCtrl.text = _fmtNum(r.laborCost);
      _utilitiesCtrl.text = _fmtNum(r.utilitiesCost);
      _packagingCtrl.text = _fmtNum(r.packagingCost);
      _marginCtrl.text = _fmtNum(r.profitMargin);
      _wastePercent = r.wastePercent;
      _items.addAll(r.ingredients.map((e) => CalcIngredient.fromMap(e.toMap())));
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _piecesCtrl.dispose();
    _weightCtrl.dispose();
    _laborCtrl.dispose();
    _utilitiesCtrl.dispose();
    _packagingCtrl.dispose();
    _marginCtrl.dispose();
    super.dispose();
  }

  double get _rawCost => _items.fold<double>(0, (s, i) => s + i.cost);
  double get _wasteCost => _rawCost * (_wastePercent / 100);
  double get _labor => double.tryParse(_laborCtrl.text.trim()) ?? 0;
  double get _utilities => double.tryParse(_utilitiesCtrl.text.trim()) ?? 0;
  double get _packaging => double.tryParse(_packagingCtrl.text.trim()) ?? 0;
  double get _totalCost => _rawCost + _wasteCost + _labor + _utilities + _packaging;
  double get _margin {
    final base = double.tryParse(_marginCtrl.text.trim()) ?? 40;
    return _isWholesale ? (base * 0.7).clamp(5, 200) : base;
  }
  double get _finalRecipePrice => roundPrice(_totalCost * (1 + _margin / 100), _roundStep);
  int get _pieces => int.tryParse(_piecesCtrl.text.trim()) ?? 1;
  double get _netWeightGrams => double.tryParse(_weightCtrl.text.trim()) ?? 1000;
  double get _unitSellPrice => _pieces <= 0 ? 0 : _finalRecipePrice / _pieces;
  double get _kgSellPrice {
    final kg = _netWeightGrams / 1000.0;
    return kg <= 0 ? 0 : _finalRecipePrice / kg;
  }
  double get _foodCostRatio => _finalRecipePrice <= 0 ? 0 : (_rawCost / _finalRecipePrice) * 100;

  SavedRecipe _buildRecipe() => SavedRecipe(
        id: widget.initialRecipe?.id,
        name: _nameCtrl.text.trim().isEmpty ? 'وصفة بدون اسم' : _nameCtrl.text.trim(),
        basePieces: _pieces <= 0 ? 1 : _pieces,
        netWeightGrams: _netWeightGrams <= 0 ? 1000 : _netWeightGrams,
        ingredients: _items,
        laborCost: _labor,
        utilitiesCost: _utilities,
        packagingCost: _packaging,
        wastePercent: _wastePercent,
        profitMargin: _margin,
      );

  Future<void> _addIngredient() async {
    final res = await showModalBottomSheet<CalcIngredient>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => const _QuickIngredientSheet(),
    );
    if (res != null && mounted) setState(() => _items.add(res));
  }

  Future<void> _editIngredient(int index) async {
    final it = _items[index];
    final nameCtrl = TextEditingController(text: it.name);
    final qtyCtrl = TextEditingController(text: _fmtNum(it.qty));
    final priceCtrl = TextEditingController(text: _fmtNum(it.packPrice));
    final packQtyCtrl = TextEditingController(text: _fmtNum(it.packQty));
    var unit = it.unit;
    var packUnit = it.packUnit;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('تعديل المكون'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم المكون')),
                Row(
                  children: [
                    Expanded(child: TextField(controller: qtyCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية المستعملة'))),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: kCalcUnits.contains(unit) ? unit : 'غ',
                      items: [for (final u in kCalcUnits) DropdownMenuItem(value: u, child: Text(u))],
                      onChanged: (v) => setLocal(() => unit = v ?? unit),
                    ),
                  ],
                ),
                TextField(controller: priceCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر الكيلو / العبوة (د.ج)')),
                Row(
                  children: [
                    Expanded(child: TextField(controller: packQtyCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'حجم العبوة'))),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: kCalcUnits.contains(packUnit) ? packUnit : 'كغ',
                      items: [for (final u in kCalcUnits) DropdownMenuItem(value: u, child: Text(u))],
                      onChanged: (v) => setLocal(() => packUnit = v ?? packUnit),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        it.name = nameCtrl.text.trim().isEmpty ? it.name : nameCtrl.text.trim();
        it.qty = double.tryParse(qtyCtrl.text.trim()) ?? it.qty;
        it.unit = unit;
        it.packPrice = double.tryParse(priceCtrl.text.trim()) ?? it.packPrice;
        it.packQty = double.tryParse(packQtyCtrl.text.trim()) ?? it.packQty;
        it.packUnit = packUnit;
      });
    }
  }

  Future<void> _saveRecipe() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل اسم الوصفة أولًا')));
      return;
    }
    setState(() => _saving = true);
    final r = _buildRecipe();
    final payload = {
      'name': r.name,
      'base_pieces': r.basePieces,
      'ingredients': r.ingredients.map((e) => e.toMap()).toList(),
      'extra_cost': r.extraCost,
      'profit_margin': r.profitMargin,
    };
    try {
      if (r.id != null) {
        await db.from('recipes').update(payload).eq('id', r.id!);
      } else {
        await db.from('recipes').insert(payload);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الوصفة في Supabase!')));
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر الحفظ. تحقق من جدول recipes في Supabase.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final foodCost = _foodCostRatio;
    final warningFoodCost = foodCost > 45;

    return Scaffold(
      appBar: AppBar(
        title: const Text('حاسبة التكلفة'),
        actions: [
          IconButton(
            tooltip: 'تصدير Excel (CSV)',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () => exportRecipeToExcelCsv(context, _buildRecipe()),
          ),
          IconButton(
            tooltip: 'حفظ الوصفة',
            icon: const Icon(Icons.save_outlined),
            onPressed: _saving ? null : _saveRecipe,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addIngredient,
        icon: const Icon(Icons.add),
        label: const Text('إضافة مكون'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'اسم الوصفة (مثال: دزيريات، بقلاوة، صابلي)',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: TextField(controller: _piecesCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'عدد الحبات', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderSide: BorderSide.none)))),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: _weightCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'الوزن الصافي (غ)', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderSide: BorderSide.none)))),
            ],
          ),
          const SizedBox(height: 12),
          const Text('جدول المكونات والتكاليف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 6),
          if (_items.isEmpty)
            const Card(
              elevation: 0,
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('اضغط "إضافة مكون" (مثال: 100 غ فرينة بسعر 150 دج للكيلو = 15 دج).'),
              ),
            )
          else
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowColor: WidgetStateProperty.all(const Color(0xFFFCEBF0)),
                  columnSpacing: 18,
                  horizontalMargin: 12,
                  columns: const [
                    DataColumn(label: Text('المكون', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('الكمية', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('سعر العبوة/الكيلو', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('التكلفة', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('إجراء', style: TextStyle(fontWeight: FontWeight.bold))),
                  ],
                  rows: [
                    for (var i = 0; i < _items.length; i++)
                      DataRow(
                        cells: [
                          DataCell(Text(_items[i].name, style: const TextStyle(fontWeight: FontWeight.w600)), onTap: () => _editIngredient(i)),
                          DataCell(Text('${_fmtNum(_items[i].qty)} ${_items[i].unit}'), onTap: () => _editIngredient(i)),
                          DataCell(Text('${_fmtDzd(_items[i].packPrice)} / ${_fmtNum(_items[i].packQty)} ${_items[i].packUnit}'), onTap: () => _editIngredient(i)),
                          DataCell(Text(_fmtDzd(_items[i].cost), style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary)), onTap: () => _editIngredient(i)),
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(icon: const Icon(Icons.edit_outlined, size: 18, color: kBrown), onPressed: () => _editIngredient(i)),
                                IconButton(icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red), onPressed: () => setState(() => _items.removeAt(i))),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          const Text('الأتعاب، الغاز والكهرباء، والتغليف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: TextField(controller: _laborCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'الأتعاب (د.ج)', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderSide: BorderSide.none), isDense: true))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _utilitiesCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'غاز وكهرباء', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderSide: BorderSide.none), isDense: true))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _packagingCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'التغليف', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderSide: BorderSide.none), isDense: true))),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('نسبة الهدر: ${_wastePercent.round()}%'),
              Expanded(child: Slider(value: _wastePercent, min: 0, max: 15, divisions: 15, onChanged: (v) => setState(() => _wastePercent = v))),
            ],
          ),
          Row(
            children: [
              Expanded(child: TextField(controller: _marginCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'هامش الربح (%)', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderSide: BorderSide.none), isDense: true))),
              const SizedBox(width: 10),
              ChoiceChip(label: const Text('سعر الجملة (-30%)'), selected: _isWholesale, onSelected: (v) => setState(() => _isWholesale = v)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final s in [1, 10, 50])
                ChoiceChip(label: Text(s == 1 ? 'بلا تقريب' : 'تقريب $s د.ج'), selected: _roundStep == s, onSelected: (_) => setState(() => _roundStep = s)),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFEBF3FC), borderRadius: BorderRadius.circular(20)),
            child: Column(
              children: [
                _row('تكلفة المكونات + الهدر:', _fmtDzd(_rawCost + _wasteCost)),
                _row('الأتعاب + الغاز + التغليف:', _fmtDzd(_labor + _utilities + _packaging)),
                _row('التكلفة النهائية للوصفة:', _fmtDzd(_totalCost), bold: true),
                const Divider(),
                _row('السعر النهائي للوصفة:', _fmtDzd(_finalRecipePrice), bold: true, color: const Color(0xFF1565C0)),
                _row('سعر البيع للحبة ($_pieces حبة):', _fmtDzd(_unitSellPrice), bold: true, color: kPrimary),
                _row('سعر البيع بالميزان (للكيلو):', _fmtDzd(_kgSellPrice), bold: true, color: const Color(0xFF2E7D32)),
                const SizedBox(height: 6),
                Text(
                  'نسبة المواد الأولية من السعر: ${foodCost.toStringAsFixed(1)}%${warningFoodCost ? ' (تنبيه: مرتفعة)' : ''}',
                  style: TextStyle(fontSize: 12, color: warningFoodCost ? Colors.red : kMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String k, String v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
            Text(v, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.w600, color: color, fontSize: bold ? 16 : 14)),
          ],
        ),
      );
}

class _QuickIngredientSheet extends StatefulWidget {
  const _QuickIngredientSheet();

  @override
  State<_QuickIngredientSheet> createState() => _QuickIngredientSheetState();
}

class _QuickIngredientSheetState extends State<_QuickIngredientSheet> {
  String _query = '';
  String _cat = 'الكل';

  @override
  Widget build(BuildContext context) {
    final list = kPresetIngredients.where((p) {
      final okC = _cat == 'الكل' || p.category == _cat;
      final okQ = _query.isEmpty || p.name.contains(_query);
      return okC && okQ;
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      builder: (_, ctrl) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                const Expanded(child: Text('اختر مكونًا', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(
                    CalcIngredient(name: 'مكون مخصص', qty: 100, unit: 'غ', packPrice: 150, packQty: 1, packUnit: 'كغ'),
                  ),
                  child: const Text('+ مخصص'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: const InputDecoration(hintText: 'ابحث عن مكون...', prefixIcon: Icon(Icons.search), isDense: true),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final c in kIngredientCategories)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(label: Text(c, style: const TextStyle(fontSize: 12)), selected: _cat == c, onSelected: (_) => setState(() => _cat = c)),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: ctrl,
              itemCount: list.length,
              itemBuilder: (_, i) {
                final p = list[i];
                return ListTile(
                  title: Text(p.name),
                  subtitle: Text('${_fmtDzd(p.defaultPackPrice)} / ${_fmtNum(p.defaultPackQty)} ${p.packUnit}'),
                  trailing: const Icon(Icons.add_circle_outline, color: kPrimary),
                  onTap: () => Navigator.of(context).pop(
                    CalcIngredient(
                      name: p.name,
                      qty: p.unit == 'غ' || p.unit == 'مل' ? 100 : 1,
                      unit: p.unit,
                      packPrice: p.defaultPackPrice,
                      packQty: p.defaultPackQty,
                      packUnit: p.packUnit,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
//  3) تحويل الوصفات (تغيير عدد القطع + حجم القالب الدائري/المستطيل)
// ============================================================
class RecipeScalerScreen extends StatefulWidget {
  final SavedRecipe? initialRecipe;
  const RecipeScalerScreen({super.key, this.initialRecipe});

  @override
  State<RecipeScalerScreen> createState() => _RecipeScalerScreenState();
}

class _RecipeScalerScreenState extends State<RecipeScalerScreen> {
  String _mode = 'pieces'; // 'pieces' | 'round' | 'rect'
  final _baseCtrl = TextEditingController(text: '30');
  final _targetCtrl = TextEditingController(text: '60');
  final _d1Ctrl = TextEditingController(text: '20');
  final _d2Ctrl = TextEditingController(text: '26');
  final _l1Ctrl = TextEditingController(text: '30');
  final _w1Ctrl = TextEditingController(text: '20');
  final _l2Ctrl = TextEditingController(text: '40');
  final _w2Ctrl = TextEditingController(text: '30');
  final List<CalcIngredient> _items = [];

  @override
  void initState() {
    super.initState();
    final r = widget.initialRecipe;
    if (r != null) {
      _baseCtrl.text = '${r.basePieces}';
      _targetCtrl.text = '${r.basePieces * 2}';
      _items.addAll(r.ingredients.map((e) => CalcIngredient.fromMap(e.toMap())));
    }
  }

  double get _factor {
    if (_mode == 'round') {
      final d1 = double.tryParse(_d1Ctrl.text.trim()) ?? 20;
      final d2 = double.tryParse(_d2Ctrl.text.trim()) ?? 20;
      return d1 <= 0 ? 1 : (d2 * d2) / (d1 * d1);
    } else if (_mode == 'rect') {
      final a1 = (double.tryParse(_l1Ctrl.text.trim()) ?? 1) * (double.tryParse(_w1Ctrl.text.trim()) ?? 1);
      final a2 = (double.tryParse(_l2Ctrl.text.trim()) ?? 1) * (double.tryParse(_w2Ctrl.text.trim()) ?? 1);
      return a1 <= 0 ? 1 : a2 / a1;
    } else {
      final b = double.tryParse(_baseCtrl.text.trim()) ?? 1;
      final t = double.tryParse(_targetCtrl.text.trim()) ?? 1;
      return b <= 0 ? 1 : t / b;
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _factor;
    return Scaffold(
      appBar: AppBar(title: const Text('تحويل الوصفات والقوالب')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'pieces', label: Text('عدد القطع')),
              ButtonSegment(value: 'round', label: Text('قالب دائري')),
              ButtonSegment(value: 'rect', label: Text('صينية مستطيلة')),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: 12),
          if (_mode == 'pieces')
            Row(
              children: [
                Expanded(child: TextField(controller: _baseCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'العدد الأصلي', filled: true, fillColor: Colors.white))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _targetCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'العدد المطلوب', filled: true, fillColor: Colors.white))),
              ],
            )
          else if (_mode == 'round')
            Row(
              children: [
                Expanded(child: TextField(controller: _d1Ctrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'القطر الأصلي (سم)', filled: true, fillColor: Colors.white))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _d2Ctrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'القطر الجديد (سم)', filled: true, fillColor: Colors.white))),
              ],
            )
          else
            Column(
              children: [
                Row(
                  children: [
                    Expanded(child: TextField(controller: _l1Ctrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'الطول الأصلي (سم)', filled: true, fillColor: Colors.white))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _w1Ctrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'العرض الأصلي (سم)', filled: true, fillColor: Colors.white))),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: _l2Ctrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'الطول الجديد (سم)', filled: true, fillColor: Colors.white))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _w2Ctrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'العرض الجديد (سم)', filled: true, fillColor: Colors.white))),
                  ],
                ),
              ],
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFF3EBF8), borderRadius: BorderRadius.circular(14)),
            child: Text('معامل التحويل: اضرب كل مقادير الوصفة في × ${f.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF6A1B9A))),
          ),
          const SizedBox(height: 12),
          for (final it in _items)
            Card(
              elevation: 0,
              color: Colors.white,
              child: ListTile(
                title: Text(it.name),
                subtitle: Text('الأصل: ${_fmtNum(it.qty)} ${it.unit}  ←  الجديد: ${_fmtNum(it.qty * f)} ${it.unit}'),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
//  4) حاسبة الأرباح (سعر البيع وهامش الربح + الحساب العكسي + العلبة والكيلو)
// ============================================================
class ProfitCalculatorScreen extends StatefulWidget {
  final double initialUnitCost;
  const ProfitCalculatorScreen({super.key, this.initialUnitCost = 80});

  @override
  State<ProfitCalculatorScreen> createState() => _ProfitCalculatorScreenState();
}

class _ProfitCalculatorScreenState extends State<ProfitCalculatorScreen> {
  late final TextEditingController _costCtrl;
  final _qtyCtrl = TextEditingController(text: '100');
  final _marketPriceCtrl = TextEditingController(text: '150');
  bool _reverseMode = false;
  int _roundStep = 10;
  double _margin = 50;

  @override
  void initState() {
    super.initState();
    _costCtrl = TextEditingController(text: _fmtNum(widget.initialUnitCost));
  }

  @override
  Widget build(BuildContext context) {
    final unitCost = double.tryParse(_costCtrl.text.trim()) ?? 0;
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 1;
    final marketPrice = double.tryParse(_marketPriceCtrl.text.trim()) ?? 0;
    final sellPrice = _reverseMode ? marketPrice : roundPrice(unitCost * (1 + _margin / 100), _roundStep);
    final profitPerUnit = sellPrice - unitCost;
    final effectiveMargin = unitCost <= 0 ? 0 : (profitPerUnit / unitCost) * 100;

    return Scaffold(
      appBar: AppBar(title: const Text('حاسبة الأرباح')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('من نسبة الربح')),
              ButtonSegment(value: true, label: Text('حساب عكسي (سعر السوق)')),
            ],
            selected: {_reverseMode},
            onSelectionChanged: (s) => setState(() => _reverseMode = s.first),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: TextField(controller: _costCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'تكلفة الحبة (د.ج)', filled: true, fillColor: Colors.white))),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: _qtyCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'عدد الحبات', filled: true, fillColor: Colors.white))),
            ],
          ),
          const SizedBox(height: 12),
          if (_reverseMode)
            TextField(controller: _marketPriceCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'سعر السوق للحبة (د.ج)', filled: true, fillColor: Colors.white))
          else ...[
            Text('هامش الربح: ${_margin.round()}%', style: const TextStyle(fontWeight: FontWeight.bold)),
            Slider(value: _margin, min: 5, max: 200, divisions: 39, onChanged: (v) => setState(() => _margin = v)),
            Wrap(
              spacing: 6,
              children: [
                for (final s in [1, 10, 50])
                  ChoiceChip(label: Text(s == 1 ? 'بلا تقريب' : 'تقريب $s د.ج'), selected: _roundStep == s, onSelected: (_) => setState(() => _roundStep = s)),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFEBF3FC), borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('سعر البيع للحبة:'), Text(_fmtDzd(sellPrice), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1565C0)))]),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('صافي الربح للحبة:'), Text('${_fmtDzd(profitPerUnit)} (${effectiveMargin.toStringAsFixed(1)}%)', style: const TextStyle(fontWeight: FontWeight.bold))]),
                const Divider(),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('إجمالي الربح لـ $qty حبة:'), Text(_fmtDzd(profitPerUnit * qty), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Color(0xFF2E7D32)))]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
//  الوصفات المنجزة والمحفوظة (Supabase)
// ============================================================
class SavedRecipesScreen extends StatefulWidget {
  const SavedRecipesScreen({super.key});

  @override
  State<SavedRecipesScreen> createState() => _SavedRecipesScreenState();
}

class _SavedRecipesScreenState extends State<SavedRecipesScreen> {
  List<SavedRecipe> _recipes = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await db.from('recipes').select().order('created_at', ascending: false);
      _recipes = List<Map<String, dynamic>>.from(rows).map(SavedRecipe.fromMap).toList();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _delete(SavedRecipe r) async {
    if (r.id == null) return;
    await db.from('recipes').delete().eq('id', r.id!);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الوصفات المنجزة')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _recipes.isEmpty
              ? const Center(child: Text('لا توجد وصفات محفوظة بعد'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _recipes.length,
                  itemBuilder: (_, i) {
                    final r = _recipes[i];
                    return Card(
                      elevation: 0,
                      color: Colors.white,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${r.basePieces} حبة · سعر الحبة: ${_fmtDzd(r.unitSellPrice)} · الكيلو: ${_fmtDzd(r.kgSellPrice)}'),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'excel') {
                              await exportRecipeToExcelCsv(context, r);
                            } else if (v == 'edit') {
                              final ch = await Navigator.of(context).push<bool>(
                                MaterialPageRoute(builder: (_) => RecipeCostStudioScreen(initialRecipe: r)),
                              );
                              if (ch == true) _load();
                            } else if (v == 'scale') {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => RecipeScalerScreen(initialRecipe: r)),
                              );
                            } else if (v == 'delete') {
                              _delete(r);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'excel', child: Text('تصدير Excel (CSV)')),
                            PopupMenuItem(value: 'edit', child: Text('تعديل الوصفة')),
                            PopupMenuItem(value: 'scale', child: Text('تحويل الوصفة / القالب')),
                            PopupMenuItem(value: 'delete', child: Text('حذف', style: TextStyle(color: Colors.red))),
                          ],
                        ),
                        onTap: () async {
                          final ch = await Navigator.of(context).push<bool>(
                            MaterialPageRoute(builder: (_) => RecipeCostStudioScreen(initialRecipe: r)),
                          );
                          if (ch == true) _load();
                        },
                      ),
                    );
                  },
                ),
    );
  }
}
