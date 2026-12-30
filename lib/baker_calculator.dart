import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'main.dart';
import 'purchases_page.dart';
import 'raw_material_picker.dart';

// ============================================================
// baker_calculator.dart — حاسبة ركن الحلويات المطوّرة
// - تجمع بين بساطة تصميم HTML (الهامش من التكلفة/البيع، الربح الإجمالي، شرح طريقة الحساب)
// - مع الحفاظ على جميع الخصائص: Supabase، تصدير Excel CSV، التحجيم، المشتريات وفواتير الشراء
// ============================================================

class PresetIngredient {
  final String category;
  final String name;
  final String unit;
  final double defaultPackPrice;
  final double defaultPackQty;
  final String packUnit;

  const PresetIngredient({
    required this.category,
    required this.name,
    required this.unit,
    required this.defaultPackPrice,
    required this.defaultPackQty,
    String? packUnit,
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

const List<String> kCalcUnits = ['غ', 'كغ', 'مل', 'لتر', 'حبة', 'قطرة', 'علبة', 'ملعقة'];

double _unitFactor(String unit) {
  switch (unit) {
    case 'كغ':
    case 'لتر':
      return 1000.0;
    case 'غ':
    case 'مل':
    default:
      return 1.0;
  }
}

bool _isWeight(String unit) => unit == 'غ' || unit == 'كغ';
bool _isVolume(String unit) => unit == 'مل' || unit == 'لتر';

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
  PresetIngredient(category: 'الدقيق والسميد', name: 'فرينة T45 / حلويات', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 150, defaultPackQty: 1),
  PresetIngredient(category: 'الدقيق والسميد', name: 'فرينة T55', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 90, defaultPackQty: 1),
  PresetIngredient(category: 'الدقيق والسميد', name: 'سميد رقيق', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 100, defaultPackQty: 1),
  PresetIngredient(category: 'الدقيق والسميد', name: 'سميد متوسط', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 100, defaultPackQty: 1),
  PresetIngredient(category: 'الدقيق والسميد', name: 'سميد خشن (قلب اللوز)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 110, defaultPackQty: 1),
  PresetIngredient(category: 'الدقيق والسميد', name: 'نشاء الذرة (مايزينا)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 300, defaultPackQty: 1),
  PresetIngredient(category: 'الدقيق والسميد', name: 'دقيق اللوز', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2800, defaultPackQty: 1),
  PresetIngredient(category: 'الدقيق والسميد', name: 'دقيق الأرز', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 350, defaultPackQty: 1),
  PresetIngredient(category: 'الدقيق والسميد', name: 'شوفان', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 400, defaultPackQty: 1),
  PresetIngredient(category: 'الدقيق والسميد', name: 'خميرة خبز جافة', unit: 'غ', packUnit: 'غ', defaultPackPrice: 250, defaultPackQty: 125),
  PresetIngredient(category: 'الدقيق والسميد', name: 'خميرة كيميائية (بيكنج باودر)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 25, defaultPackQty: 10),
  PresetIngredient(category: 'الدقيق والسميد', name: 'بيكربونات الصوديوم', unit: 'غ', packUnit: 'غ', defaultPackPrice: 100, defaultPackQty: 100),

  // 2. الدهون والألبان والبيض والماء
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'ماء (شرب / مقطر للتحضير)', unit: 'مل', packUnit: 'لتر', defaultPackPrice: 0, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'ماء معدني / قارورة', unit: 'مل', packUnit: 'لتر', defaultPackPrice: 30, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'بيض كامل', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 20, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'صفار بيض', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 15, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'بياض بيض', unit: 'حبة', packUnit: 'حبة', defaultPackPrice: 10, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'زبدة طبيعية', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1800, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'مارغرين توريق (فيوتاج)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 480, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'مارغرين حلويات (أوبلين/صول)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 380, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'سمن (مدينة / نباتي)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 650, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'زيت نباتي', unit: 'مل', packUnit: 'لتر', defaultPackPrice: 150, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'زيت جوز الهند', unit: 'مل', packUnit: 'مل', defaultPackPrice: 800, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب سائل', unit: 'مل', packUnit: 'لتر', defaultPackPrice: 120, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب بودرة (لحظة)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 650, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'كريمة سائلة (هوبلا/فريش)', unit: 'مل', packUnit: 'لتر', defaultPackPrice: 750, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'بودرة شانتيي', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1200, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'جبن ماسكاربون', unit: 'غ', packUnit: 'غ', defaultPackPrice: 950, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'جبن كريمي للحلويات', unit: 'غ', packUnit: 'غ', defaultPackPrice: 600, defaultPackQty: 400),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب مكثف محلى (نيسلي)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 480, defaultPackQty: 397),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب مكثف كراميل', unit: 'غ', packUnit: 'غ', defaultPackPrice: 550, defaultPackQty: 397),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'ياغورت طبيعي / رايب', unit: 'غ', packUnit: 'غ', defaultPackPrice: 50, defaultPackQty: 100),

  // 3. السكريات والعسل والشرابات
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر أبيض خشن', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 95, defaultPackQty: 1),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر ناعم (قلاصي)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 200, defaultPackQty: 1),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر بني (كاسوناد)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 450, defaultPackQty: 1),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر فانيلا', unit: 'غ', packUnit: 'غ', defaultPackPrice: 20, defaultPackQty: 10),
  PresetIngredient(category: 'السكريات والعسل', name: 'عسل طبيعي', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 3500, defaultPackQty: 1),
  PresetIngredient(category: 'السكريات والعسل', name: 'عسل صناعي (المرجان)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 450, defaultPackQty: 1),
  PresetIngredient(category: 'السكريات والعسل', name: 'جلوكوز سائل', unit: 'غ', packUnit: 'غ', defaultPackPrice: 400, defaultPackQty: 500),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر إنفيرت / تريمولين', unit: 'غ', packUnit: 'غ', defaultPackPrice: 600, defaultPackQty: 500),
  PresetIngredient(category: 'السكريات والعسل', name: 'شراب (سيرو) نكهات', unit: 'مل', packUnit: 'مل', defaultPackPrice: 450, defaultPackQty: 500),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر لؤلؤي للتزيين', unit: 'غ', packUnit: 'غ', defaultPackPrice: 500, defaultPackQty: 250),

  // 4. المكسرات والفواكه الجافة
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز بقشوره', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1800, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز مقشر (أبيض)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2400, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز شرائح (إيفيلي)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2600, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز كونكاسي', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2500, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'جوز (قرعاع)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 2200, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'فستق (بيستاش)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 5500, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'بندق (نوازيت)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 3200, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'كاوكاو مقشر / محمص', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 650, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'جوز الهند (نواد كوكو)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 900, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'جلجلان (سمسم)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 800, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'غرس / تمر', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 500, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'زبيب', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 900, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'تين مجفف', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1400, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'مشمش مجفف', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1600, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'فواكه مسكرة (كومفي)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 900, defaultPackQty: 1),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'كرز معسل (سوريز كونفيت)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1400, defaultPackQty: 1),

  // 5. الشوكولاتة والكاكاو والحشوات
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة سوداء (70%/55%)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1600, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة بالحليب', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1400, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة بيضاء', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1500, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة غلاصاج (دادا/أومباسادور)', unit: 'غ', packUnit: 'غ', defaultPackPrice: 650, defaultPackQty: 500),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'حبيبات شوكولاتة (بيبيت)', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1200, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كاكاو مر', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 1400, defaultPackQty: 1),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كاكاو محلى', unit: 'غ', packUnit: 'كغ', defaultPackPrice: 800, defaultPackQty: 1),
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
  PresetIngredient(category: 'النكهات والعطورات', name: 'ماء الزهر (مقطر)', unit: 'مل', packUnit: 'مل', defaultPackPrice: 180, defaultPackQty: 500),
  PresetIngredient(category: 'النكهات والعطورات', name: 'ماء الورد', unit: 'مل', packUnit: 'مل', defaultPackPrice: 200, defaultPackQty: 500),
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
  final String marginMode; // 'cost' or 'sale'
  final String notes;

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
    this.profitMargin = 30,
    this.marginMode = 'cost',
    this.notes = '',
  });

  double get rawIngredientsCost =>
      ingredients.fold<double>(0, (sum, i) => sum + i.cost);

  double get wasteCost => rawIngredientsCost * (wastePercent / 100);

  double get extraCost => laborCost + utilitiesCost + packagingCost;

  double get totalCost => rawIngredientsCost + wasteCost + extraCost;

  double get finalRecipePrice {
    if (marginMode == 'sale') {
      return profitMargin < 100 ? totalCost / (1 - profitMargin / 100) : 0;
    }
    return totalCost * (1 + profitMargin / 100);
  }

  double get unitCost => basePieces <= 0 ? 0 : totalCost / basePieces;

  double get unitSellPrice =>
      basePieces <= 0 ? 0 : finalRecipePrice / basePieces;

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
      profitMargin: (m['profit_margin'] as num?)?.toDouble() ?? 30,
      marginMode: '${m['margin_mode'] ?? 'cost'}',
      notes: '${m['notes'] ?? ''}',
    );
  }
}

String _fmtNum(double v) {
  if (v == v.roundToDouble()) return v.round().toString();
  return v.toStringAsFixed(1);
}

String _fmtDzd(double v) => dzd(v.round());

/// تصدير الوصفة وتكاليفها إلى ملف CSV متوافق مع Excel (UTF-8 BOM)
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
  buf.writeln('طريقة الهامش,${r.marginMode == 'sale' ? 'نسبة من سعر البيع' : 'نسبة من التكلفة'}');
  buf.writeln('هامش الربح (%),${r.profitMargin.toStringAsFixed(1)}');
  buf.writeln('السعر النهائي للوصفة,${r.finalRecipePrice.toStringAsFixed(2)}');
  buf.writeln('الربح الإجمالي,${(r.finalRecipePrice - r.totalCost).toStringAsFixed(2)}');
  buf.writeln('سعر بيع الحبة,${r.unitSellPrice.toStringAsFixed(2)}');
  buf.writeln('سعر بيع الكيلو,${r.kgSellPrice.toStringAsFixed(2)}');
  buf.writeln('');
  buf.writeln('المكون,الكمية,الوحدة,سعر العبوة,حجم العبوة,وحدة العبوة,التكلفة');
  for (final it in r.ingredients) {
    buf.writeln(
      '${_csvEsc(it.name)},${it.qty},${_csvEsc(it.unit)},${it.packPrice},${it.packQty},${_csvEsc(it.packUnit)},${it.cost.toStringAsFixed(2)}',
    );
  }

  final fileName = 'وصفة_${r.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')}.csv';
  await Clipboard.setData(ClipboardData(text: buf.toString()));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('تم نسخ بيانات Excel ($fileName) للحافظة — الصقها مباشرة في Excel أو جدول البيانات.'),
    ),
  );
}

String _csvEsc(String s) => '"${s.replaceAll('"', '""')}"';

// ============================================================
// الشاشة الرئيسية لحاسبة ركن الحلويات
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
            '🍰 حاسبة ركن الحلويات الشاملة',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: kBrown),
          ),
          const SizedBox(height: 4),
          const Text(
            'مكونات ← تكاليف أخرى ← هامش ربح (من التكلفة أو البيع) ← سعر الحبة والكيلو + Excel وSupabase',
            style: TextStyle(color: kMuted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          _ActionCard(
            bg: const Color(0xFFFDE8DC),
            icon: Icons.calculate_outlined,
            iconColor: const Color(0xFFC2410C),
            title: 'حاسبة الوصفة الكاملة (التصميم الجديد)',
            subtitle: 'أضف المكونات، التكاليف الثابتة، طريقة حساب الهامش، وشاهد الربح الإجمالي وطريقة الحساب مع تصدير Excel',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RecipeCostStudioScreen()),
            ),
          ),
          _ActionCard(
            bg: const Color(0xFFFCEBF0),
            icon: Icons.menu_book_outlined,
            iconColor: kPrimary,
            title: 'الوصفات المنجزة والمحفوظة',
            subtitle: 'استرجاع الوصفات من Supabase، تعديلها، تحجيمها، أو تصديرها إلى Excel',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SavedRecipesScreen()),
            ),
          ),
          _ActionCard(
            bg: const Color(0xFFFDF3E7),
            icon: Icons.balance,
            iconColor: const Color(0xFFB36B1E),
            title: 'تحجيم المقادير لطلبية',
            subtitle: 'مضاعفة أو تقليل مقادير وصفة محفوظة حسب عدد الحبات المطلوب',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RecipeScalerScreen()),
            ),
          ),
          _ActionCard(
            bg: const Color(0xFFEBF3FC),
            icon: Icons.document_scanner,
            iconColor: const Color(0xFF1565C0),
            title: 'المشتريات وفواتير الشراء',
            subtitle: 'تصوير الفاتورة وتحديث أسعار المواد تلقائياً في Supabase والحاسبة',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const PurchasesPage(
                  geminiApiKey: String.fromEnvironment('GEMINI_API_KEY'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final Color bg;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionCard({
    required this.bg,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: bg,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: CircleAvatar(
          radius: 26,
          backgroundColor: Colors.white,
          child: Icon(icon, color: iconColor, size: 28),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kBrown)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(subtitle, style: const TextStyle(fontSize: 12, height: 1.4)),
        ),
        trailing: const Icon(Icons.chevron_left),
        onTap: onTap,
      ),
    );
  }
}

// ============================================================
// الشاشة الموحدة: تصميم HTML + كامل ميزات Supabase و Excel
// ============================================================
class RecipeCostStudioScreen extends StatefulWidget {
  final SavedRecipe? initialRecipe;
  const RecipeCostStudioScreen({super.key, this.initialRecipe});

  @override
  State<RecipeCostStudioScreen> createState() => _RecipeCostStudioScreenState();
}

class _RecipeCostStudioScreenState extends State<RecipeCostStudioScreen> {
  static const _accent = Color(0xFFC2410C);
  static const _accentSoft = Color(0xFFFDE8DC);
  static const _okGreen = Color(0xFF166534);

  final _nameCtrl = TextEditingController();
  final _piecesCtrl = TextEditingController(text: '30');
  final _weightCtrl = TextEditingController(text: '1000');
  final _laborCtrl = TextEditingController(text: '0');
  final _utilitiesCtrl = TextEditingController(text: '0');
  final _packagingCtrl = TextEditingController(text: '0');
  final _marginCtrl = TextEditingController(text: '30');
  final List<CalcIngredient> _items = [];

  String _marginMode = 'cost'; // 'cost' or 'sale'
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
      _marginMode = r.marginMode;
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
  double get _otherCost => _labor + _utilities + _packaging;
  double get _totalCost => _rawCost + _wasteCost + _otherCost;

  double get _margin {
    final base = double.tryParse(_marginCtrl.text.trim()) ?? 30;
    return _isWholesale ? (base * 0.7).clamp(5, 95) : base;
  }

  double get _rawSalePrice {
    if (_marginMode == 'sale') {
      return _margin < 100 ? _totalCost / (1 - _margin / 100) : 0;
    }
    return _totalCost * (1 + _margin / 100);
  }

  double get _finalRecipePrice => roundPrice(_rawSalePrice, _roundStep);
  double get _profit => _finalRecipePrice - _totalCost;

  int get _pieces => int.tryParse(_piecesCtrl.text.trim()) ?? 0;
  double get _netWeightGrams => double.tryParse(_weightCtrl.text.trim()) ?? 0;
  double get _netWeightKg => _netWeightGrams / 1000.0;

  double get _unitSellPrice => _pieces <= 0 ? 0 : _finalRecipePrice / _pieces;
  double get _kgSellPrice => _netWeightKg <= 0 ? 0 : _finalRecipePrice / _netWeightKg;

  double get _foodCostRatio =>
      _finalRecipePrice <= 0 ? 0 : (_rawCost / _finalRecipePrice) * 100;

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
        marginMode: _marginMode,
      );

  Future<void> _addIngredient() async {
    final res = await showModalBottomSheet<CalcIngredient>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const _QuickIngredientSheet(),
    );
    if (res != null && mounted) {
      setState(() => _items.add(res));
    }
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
                RawMaterialPicker(
                  onSelected: (name, unitPrice, rawUnit) {
                    setLocal(() {
                      nameCtrl.text = name;
                      priceCtrl.text = unitPrice.toStringAsFixed(0);
                      packQtyCtrl.text = '1';
                      packUnit = _normalizeUnit(rawUnit);
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم المكون')),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: qtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'الكمية المستعملة'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: kCalcUnits.contains(unit) ? unit : 'غ',
                      items: [for (final u in kCalcUnits) DropdownMenuItem(value: u, child: Text(u))],
                      onChanged: (v) => setLocal(() => unit = v ?? unit),
                    ),
                  ],
                ),
                TextField(
                  controller: priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'سعر الكيلو / العبوة (د.ج)'),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: packQtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'حجم العبوة'),
                      ),
                    ),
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

  String _normalizeUnit(String u) {
    switch (u.trim().toLowerCase()) {
      case 'kg':
      case 'كغ':
        return 'كغ';
      case 'g':
      case 'غ':
        return 'غ';
      case 'l':
      case 'لتر':
        return 'لتر';
      case 'ml':
      case 'مل':
        return 'مل';
      case 'pcs':
      case 'حبة':
        return 'حبة';
      default:
        return kCalcUnits.contains(u) ? u : 'كغ';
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
    final bySale = _marginMode == 'sale';
    final formula = bySale
        ? '${_fmtDzd(_totalCost)} ÷ (1 − ${_fmtNum(_margin)}/100)'
        : '${_fmtDzd(_totalCost)} × (1 + ${_fmtNum(_margin)}/100)';

    return Scaffold(
      appBar: AppBar(
        title: const Text('🍰 حاسبة الحلويات'),
        actions: [
          IconButton(
            tooltip: 'تصدير Excel (CSV)',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () => exportRecipeToExcelCsv(context, _buildRecipe()),
          ),
          IconButton(
            tooltip: 'حفظ الوصفة في Supabase',
            icon: const Icon(Icons.save_outlined),
            onPressed: _saving ? null : _saveRecipe,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
        children: [
          // 1. بطاقة بيانات الوصفة (بنفس ترتيب HTML)
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الوصفة',
                      hintText: 'مثال: مقروط اللوز',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _piecesCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'عدد الحبات',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _weightCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'الوزن (غ)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _marginCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'الربح %',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: _marginMode,
                    isDense: true,
                    decoration: const InputDecoration(
                      labelText: 'طريقة حساب الهامش',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'cost', child: Text('نسبة من التكلفة (الأكثر شيوعاً)')),
                      DropdownMenuItem(value: 'sale', child: Text('نسبة من سعر البيع')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _marginMode = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      ChoiceChip(
                        label: const Text('سعر الجملة (-30%)', style: TextStyle(fontSize: 12)),
                        selected: _isWholesale,
                        onSelected: (v) => setState(() => _isWholesale = v),
                      ),
                      for (final s in [1, 10, 50])
                        ChoiceChip(
                          label: Text(s == 1 ? 'بلا تقريب' : 'تقريب $s دج', style: const TextStyle(fontSize: 12)),
                          selected: _roundStep == s,
                          onSelected: (_) => setState(() => _roundStep = s),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2. بطاقة المكونات
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('المكونات', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (_items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'لا توجد مكونات بعد. اضغط «إضافة مكوّن» للاختيار من القائمة أو من مشترياتك.',
                        style: TextStyle(color: kMuted, fontSize: 13),
                      ),
                    )
                  else
                    for (var i = 0; i < _items.length; i++)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFBF6F1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: ListTile(
                          dense: true,
                          title: Text(_items[i].name, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            '${_fmtNum(_items[i].qty)} ${_items[i].unit} · ${_fmtDzd(_items[i].packPrice)} / ${_fmtNum(_items[i].packQty)} ${_items[i].packUnit}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_fmtDzd(_items[i].cost), style: const TextStyle(fontWeight: FontWeight.bold, color: _accent)),
                              IconButton(
                                icon: const Icon(Icons.close, color: Colors.red, size: 18),
                                onPressed: () => setState(() => _items.removeAt(i)),
                              ),
                            ],
                          ),
                          onTap: () => _editIngredient(i),
                        ),
                      ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(backgroundColor: _accentSoft, foregroundColor: _accent),
                      onPressed: _addIngredient,
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة مكوّن'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 3. بطاقة التكاليف الأخرى + الملخص النهائي (تصميم HTML)
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('تكاليف أخرى', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  _costField('الأتعاب / اليد العاملة (دج)', _laborCtrl),
                  const SizedBox(height: 6),
                  _costField('الماء والكهرباء والغاز (دج)', _utilitiesCtrl),
                  const SizedBox(height: 6),
                  _costField('التغليف (دج)', _packagingCtrl),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text('الهدر: ${_wastePercent.round()}%', style: const TextStyle(fontSize: 13)),
                      Expanded(
                        child: Slider(
                          value: _wastePercent,
                          min: 0,
                          max: 15,
                          divisions: 15,
                          onChanged: (v) => setState(() => _wastePercent = v),
                        ),
                      ),
                      Text(_fmtDzd(_wasteCost), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const Divider(),
                  _sumRow('مجموع المكونات', _fmtDzd(_rawCost)),
                  _sumRow('مجموع التكاليف الأخرى + الهدر', _fmtDzd(_otherCost + _wasteCost)),
                  _sumRow('المجموع الكلي', _fmtDzd(_totalCost), bold: true),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _bigRow(
                          'سعر البيع بالحبة',
                          _pieces > 0 ? _fmtDzd(_unitSellPrice) : '— أدخل عدد الحبات',
                        ),
                        const SizedBox(height: 6),
                        _bigRow(
                          'سعر البيع بالكيلوغرام',
                          _netWeightKg > 0 ? _fmtDzd(_kgSellPrice) : '— أدخل وزن الناتج',
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('الربح الإجمالي', style: TextStyle(fontSize: 13, color: kMuted)),
                            Text(_fmtDzd(_profit), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: kMuted)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            'نسبة المواد الأولية من السعر: ${foodCost.toStringAsFixed(1)}%${warningFoodCost ? ' (تنبيه: مرتفعة)' : ''}',
                            style: TextStyle(fontSize: 12, color: warningFoodCost ? Colors.red : kMuted),
                          ),
                        ),
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: const Text('طريقة الحساب', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          children: [
                            Align(
                              alignment: Alignment.centerRight,
                              child: Text(
                                '1) المجموع الكلي = ${_fmtDzd(_rawCost)} + ${_fmtDzd(_otherCost + _wasteCost)} = ${_fmtDzd(_totalCost)}\n'
                                '2) سعر البيع الإجمالي = $formula = ${_fmtDzd(_finalRecipePrice)}\n'
                                '3) بالحبة = ${_fmtDzd(_finalRecipePrice)} ÷ $_pieces حبة = ${_pieces > 0 ? _fmtDzd(_unitSellPrice) : '—'}\n'
                                '4) بالكيلوغرام = ${_fmtDzd(_finalRecipePrice)} ÷ ${_netWeightKg.toStringAsFixed(2)} كغ = ${_netWeightKg > 0 ? _fmtDzd(_kgSellPrice) : '—'}',
                                style: const TextStyle(fontSize: 13, height: 1.7),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _costField(String label, TextEditingController ctrl) {
    return Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
        SizedBox(
          width: 120,
          child: TextField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: '0 دج',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _sumRow(String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
            Text(v, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      );

  Widget _bigRow(String k, String v) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          Text(v, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _okGreen)),
        ],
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

  String _normalizeUnit(String u) {
    switch (u.trim().toLowerCase()) {
      case 'kg':
      case 'كغ':
        return 'كغ';
      case 'g':
      case 'غ':
        return 'غ';
      case 'l':
      case 'لتر':
        return 'لتر';
      case 'ml':
      case 'مل':
        return 'مل';
      case 'pcs':
      case 'حبة':
        return 'حبة';
      default:
        return kCalcUnits.contains(u) ? u : 'كغ';
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = kPresetIngredients.where((p) {
      final okC = _cat == 'الكل' || p.category == _cat;
      final okQ = _query.isEmpty || p.name.contains(_query);
      return okC && okQ;
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: RawMaterialPicker(
              onSelected: (name, unitPrice, rawUnit) {
                final normalizedPackUnit = _normalizeUnit(rawUnit);
                final usedUnit = normalizedPackUnit == 'كغ'
                    ? 'غ'
                    : (normalizedPackUnit == 'لتر' ? 'مل' : normalizedPackUnit);
                final defaultQty = (usedUnit == 'غ' || usedUnit == 'مل') ? 100.0 : 1.0;
                Navigator.of(context).pop(
                  CalcIngredient(
                    name: name,
                    qty: defaultQty,
                    unit: usedUnit,
                    packPrice: unitPrice,
                    packQty: 1,
                    packUnit: normalizedPackUnit,
                  ),
                );
              },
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
                    child: ChoiceChip(
                      label: Text(c, style: const TextStyle(fontSize: 12)),
                      selected: _cat == c,
                      onSelected: (_) => setState(() => _cat = c),
                    ),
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
// الوصفات المحفوظة في Supabase (مع تصدير Excel)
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
      _recipes = List>.from(rows).map(SavedRecipe.fromMap).toList();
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
                            PopupMenuItem(value: 'scale', child: Text('تحجيم المقادير')),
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

// ============================================================
// تحجيم المقادير لطلبية
// ============================================================
class RecipeScalerScreen extends StatefulWidget {
  final SavedRecipe? initialRecipe;
  const RecipeScalerScreen({super.key, this.initialRecipe});

  @override
  State<RecipeScalerScreen> createState() => _RecipeScalerScreenState();
}

class _RecipeScalerScreenState extends State<RecipeScalerScreen> {
  final _baseCtrl = TextEditingController(text: '30');
  final _targetCtrl = TextEditingController(text: '100');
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
    final b = double.tryParse(_baseCtrl.text.trim()) ?? 1;
    final t = double.tryParse(_targetCtrl.text.trim()) ?? 1;
    return b <= 0 ? 1 : t / b;
  }

  @override
  Widget build(BuildContext context) {
    final f = _factor;
    return Scaffold(
      appBar: AppBar(title: const Text('تحجيم المقادير')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(child: TextField(controller: _baseCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'العدد الأساسي', filled: true, fillColor: Colors.white))),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: _targetCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'العدد المطلوب', filled: true, fillColor: Colors.white))),
            ],
          ),
          const SizedBox(height: 12),
          for (final it in _items)
            Card(
              elevation: 0,
              color: Colors.white,
              child: ListTile(
                title: Text(it.name),
                subtitle: Text('الجديد: ${_fmtNum(it.qty * f)} ${it.unit}'),
              ),
            ),
        ],
      ),
    );
  }
}
