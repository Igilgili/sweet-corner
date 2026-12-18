import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'main.dart';

// ============================================================
//  baker_calculator.dart — حاسبة الحلواني الشاملة لتطبيق ركن الحلويات
//  1) حساب المقادير (تحجيم الوصفات حسب عدد القطع)
//  2) حساب التكلفة الدقيقة (المكونات + مصاريف التشغيل والتغليف)
//  3) سعر البيع والربح (هامش الربح، سعر الحبة، والربح الإجمالي)
//  4) الوصفات المحفوظة (مرتبطة بجدول recipes في Supabase)
//  5) مكتبة مكونات ثرية (120+ مادة أولية في 12 فئة)
// ============================================================

class PresetIngredient {
  final String category;
  final String name;
  final String unit;
  final double defaultPackPrice; // سعر العبوة أو الكيلو/اللتر
  final double defaultPackQty; // حجم العبوة أو 1000 غ / 1000 مل / 1 حبة

  const PresetIngredient({
    required this.category,
    required this.name,
    required this.unit,
    required this.defaultPackPrice,
    required this.defaultPackQty,
  });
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

const List<PresetIngredient> kPresetIngredients = [
  // 1. الدقيق والسميد والحبوب
  PresetIngredient(category: 'الدقيق والسميد', name: 'فرينة T45 / حلويات', unit: 'غ', defaultPackPrice: 120, defaultPackQty: 1000),
  PresetIngredient(category: 'الدقيق والسميد', name: 'فرينة T55', unit: 'غ', defaultPackPrice: 90, defaultPackQty: 1000),
  PresetIngredient(category: 'الدقيق والسميد', name: 'سميد رقيق', unit: 'غ', defaultPackPrice: 100, defaultPackQty: 1000),
  PresetIngredient(category: 'الدقيق والسميد', name: 'سميد متوسط', unit: 'غ', defaultPackPrice: 100, defaultPackQty: 1000),
  PresetIngredient(category: 'الدقيق والسميد', name: 'سميد خشن (قلب اللوز)', unit: 'غ', defaultPackPrice: 110, defaultPackQty: 1000),
  PresetIngredient(category: 'الدقيق والسميد', name: 'نشاء الذرة (مايزينا)', unit: 'غ', defaultPackPrice: 300, defaultPackQty: 1000),
  PresetIngredient(category: 'الدقيق والسميد', name: 'دقيق اللوز', unit: 'غ', defaultPackPrice: 2800, defaultPackQty: 1000),
  PresetIngredient(category: 'الدقيق والسميد', name: 'دقيق الأرز', unit: 'غ', defaultPackPrice: 350, defaultPackQty: 1000),
  PresetIngredient(category: 'الدقيق والسميد', name: 'شوفان', unit: 'غ', defaultPackPrice: 400, defaultPackQty: 1000),
  PresetIngredient(category: 'الدقيق والسميد', name: 'خميرة خبز جافة', unit: 'غ', defaultPackPrice: 250, defaultPackQty: 125),
  PresetIngredient(category: 'الدقيق والسميد', name: 'خميرة كيميائية (بيكنج باودر)', unit: 'غ', defaultPackPrice: 25, defaultPackQty: 10),
  PresetIngredient(category: 'الدقيق والسميد', name: 'بيكربونات الصوديوم', unit: 'غ', defaultPackPrice: 100, defaultPackQty: 100),

  // 2. الدهون والألبان والبيض
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'زبدة طبيعية', unit: 'غ', defaultPackPrice: 1800, defaultPackQty: 1000),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'مارغرين توريق (فيوتاج)', unit: 'غ', defaultPackPrice: 480, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'مارغرين حلويات (أوبلين/صول)', unit: 'غ', defaultPackPrice: 380, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'سمن (مدينة / نباتي)', unit: 'غ', defaultPackPrice: 650, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'زيت نباتي', unit: 'مل', defaultPackPrice: 150, defaultPackQty: 1000),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'زيت جوز الهند', unit: 'مل', defaultPackPrice: 800, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'بيض كامل', unit: 'حبة', defaultPackPrice: 20, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'صفار بيض', unit: 'حبة', defaultPackPrice: 15, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'بياض بيض', unit: 'حبة', defaultPackPrice: 10, defaultPackQty: 1),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب سائل', unit: 'مل', defaultPackPrice: 120, defaultPackQty: 1000),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب بودرة (لحظة)', unit: 'غ', defaultPackPrice: 650, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'كريمة سائلة (هوبلا/فريش)', unit: 'مل', defaultPackPrice: 750, defaultPackQty: 1000),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'بودرة شانتيي', unit: 'غ', defaultPackPrice: 1200, defaultPackQty: 1000),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'جبن ماسكاربون', unit: 'غ', defaultPackPrice: 950, defaultPackQty: 500),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'جبن كريمي للحلويات', unit: 'غ', defaultPackPrice: 600, defaultPackQty: 400),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب مكثف محلى (نيسلي)', unit: 'غ', defaultPackPrice: 480, defaultPackQty: 397),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'حليب مكثف كراميل', unit: 'غ', defaultPackPrice: 550, defaultPackQty: 397),
  PresetIngredient(category: 'الدهون والألبان والبيض', name: 'ياغورت طبيعي / رايب', unit: 'غ', defaultPackPrice: 50, defaultPackQty: 100),

  // 3. السكريات والعسل والشرابات
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر أبيض خشن', unit: 'غ', defaultPackPrice: 95, defaultPackQty: 1000),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر ناعم (قلاصي)', unit: 'غ', defaultPackPrice: 200, defaultPackQty: 1000),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر بني (كاسوناد)', unit: 'غ', defaultPackPrice: 450, defaultPackQty: 1000),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر فانيلا', unit: 'غ', defaultPackPrice: 20, defaultPackQty: 10),
  PresetIngredient(category: 'السكريات والعسل', name: 'عسل طبيعي', unit: 'غ', defaultPackPrice: 3500, defaultPackQty: 1000),
  PresetIngredient(category: 'السكريات والعسل', name: 'عسل صناعي (المرجان)', unit: 'غ', defaultPackPrice: 450, defaultPackQty: 1000),
  PresetIngredient(category: 'السكريات والعسل', name: 'جلوكوز سائل', unit: 'غ', defaultPackPrice: 400, defaultPackQty: 500),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر إنفيرت / تريمولين', unit: 'غ', defaultPackPrice: 600, defaultPackQty: 500),
  PresetIngredient(category: 'السكريات والعسل', name: 'شراب (سيرو) نكهات', unit: 'مل', defaultPackPrice: 450, defaultPackQty: 500),
  PresetIngredient(category: 'السكريات والعسل', name: 'سكر لؤلؤي للتزيين', unit: 'غ', defaultPackPrice: 500, defaultPackQty: 250),

  // 4. المكسرات والفواكه الجافة
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز بقشوره', unit: 'غ', defaultPackPrice: 1800, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز مقشر (أبيض)', unit: 'غ', defaultPackPrice: 2400, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز شرائح (إيفيلي)', unit: 'غ', defaultPackPrice: 2600, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'لوز كونكاسي', unit: 'غ', defaultPackPrice: 2500, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'جوز (قرعاع)', unit: 'غ', defaultPackPrice: 2200, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'فستق (بيستاش)', unit: 'غ', defaultPackPrice: 5500, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'بندق (نوازيت)', unit: 'غ', defaultPackPrice: 3200, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'كاوكاو مقشر / محمص', unit: 'غ', defaultPackPrice: 650, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'جوز الهند (نواد كوكو)', unit: 'غ', defaultPackPrice: 900, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'جلجلان (سمسم)', unit: 'غ', defaultPackPrice: 800, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'غرس / تمر', unit: 'غ', defaultPackPrice: 500, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'زبيب', unit: 'غ', defaultPackPrice: 900, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'تين مجفف', unit: 'غ', defaultPackPrice: 1400, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'مشمش مجفف', unit: 'غ', defaultPackPrice: 1600, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'فواكه مسكرة (كومفي)', unit: 'غ', defaultPackPrice: 900, defaultPackQty: 1000),
  PresetIngredient(category: 'المكسرات والفواكه الجافة', name: 'كرز معسل (سوريز كونفيت)', unit: 'غ', defaultPackPrice: 1400, defaultPackQty: 1000),

  // 5. الشوكولاتة والكاكاو والحشوات
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة سوداء (70%/55%)', unit: 'غ', defaultPackPrice: 1600, defaultPackQty: 1000),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة بالحليب', unit: 'غ', defaultPackPrice: 1400, defaultPackQty: 1000),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة بيضاء', unit: 'غ', defaultPackPrice: 1500, defaultPackQty: 1000),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'شوكولاتة غلاصاج (دادا/أومباسادور)', unit: 'غ', defaultPackPrice: 650, defaultPackQty: 500),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'حبيبات شوكولاتة (بيبيت)', unit: 'غ', defaultPackPrice: 1200, defaultPackQty: 1000),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كاكاو مر', unit: 'غ', defaultPackPrice: 1400, defaultPackQty: 1000),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كاكاو محلى', unit: 'غ', defaultPackPrice: 800, defaultPackQty: 1000),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'براليني (لوز / بندق)', unit: 'غ', defaultPackPrice: 2800, defaultPackQty: 1000),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كريمة البندق (نوتيلا/أوبتيلا)', unit: 'غ', defaultPackPrice: 950, defaultPackQty: 750),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'زبدة الفول السوداني', unit: 'غ', defaultPackPrice: 600, defaultPackQty: 500),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كريمة الفستق', unit: 'غ', defaultPackPrice: 3800, defaultPackQty: 1000),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كريمة اللوتس (سبيكولوس)', unit: 'غ', defaultPackPrice: 1400, defaultPackQty: 400),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'مربى (مشمش / فراولة)', unit: 'غ', defaultPackPrice: 350, defaultPackQty: 500),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'فويتين (Feuilletine)', unit: 'غ', defaultPackPrice: 1800, defaultPackQty: 1000),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'كنافة محمصة (قطايف)', unit: 'غ', defaultPackPrice: 700, defaultPackQty: 500),
  PresetIngredient(category: 'الشوكولاتة والحشوات', name: 'بسكويت مطحون (ماكاو/لوتس)', unit: 'غ', defaultPackPrice: 500, defaultPackQty: 500),

  // 6. النكهات والعطورات
  PresetIngredient(category: 'النكهات والعطورات', name: 'فانيليا سائلة', unit: 'مل', defaultPackPrice: 250, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'فانيليا بودرة', unit: 'غ', defaultPackPrice: 200, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'ماء الزهر (مقطر)', unit: 'مل', defaultPackPrice: 180, defaultPackQty: 500),
  PresetIngredient(category: 'النكهات والعطورات', name: 'ماء الورد', unit: 'مل', defaultPackPrice: 200, defaultPackQty: 500),
  PresetIngredient(category: 'النكهات والعطورات', name: 'روح اللوز المر', unit: 'قطرة', defaultPackPrice: 200, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة البندق (Arôme)', unit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة الكراميل', unit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة القهوة / نيسكافي', unit: 'غ', defaultPackPrice: 600, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة الفستق', unit: 'مل', defaultPackPrice: 300, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة الفراولة', unit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة الليمون', unit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة البرتقال', unit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة التوت (فرامبواز)', unit: 'مل', defaultPackPrice: 300, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة جوز الهند', unit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'نكهة الموز', unit: 'مل', defaultPackPrice: 250, defaultPackQty: 50),
  PresetIngredient(category: 'النكهات والعطورات', name: 'قرفة مطحونة', unit: 'غ', defaultPackPrice: 250, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'قرنفل مطحون', unit: 'غ', defaultPackPrice: 350, defaultPackQty: 100),
  PresetIngredient(category: 'النكهات والعطورات', name: 'هيل مطحون', unit: 'غ', defaultPackPrice: 800, defaultPackQty: 100),

  // 7. الملونات الغذائية
  PresetIngredient(category: 'الملونات الغذائية', name: 'ملون أبيض (ديوكسيد التيتانيوم)', unit: 'غ', defaultPackPrice: 300, defaultPackQty: 50),
  PresetIngredient(category: 'الملونات الغذائية', name: 'ملون سائل (أحمر/وردي/أخضر/أزرق...)', unit: 'قطرة', defaultPackPrice: 150, defaultPackQty: 100),
  PresetIngredient(category: 'الملونات الغذائية', name: 'ملون جل (للشانتيي وعجينة السكر)', unit: 'غ', defaultPackPrice: 350, defaultPackQty: 30),
  PresetIngredient(category: 'الملونات الغذائية', name: 'ملون بودرة للشوكولاتة (Liposoluble)', unit: 'غ', defaultPackPrice: 450, defaultPackQty: 20),
  PresetIngredient(category: 'الملونات الغذائية', name: 'ملون مائي (Hydrosoluble)', unit: 'غ', defaultPackPrice: 350, defaultPackQty: 20),
  PresetIngredient(category: 'الملونات الغذائية', name: 'لماع غذائي (ناكري / ذهبي / فضي)', unit: 'غ', defaultPackPrice: 400, defaultPackQty: 10),
  PresetIngredient(category: 'الملونات الغذائية', name: 'ورق الذهب / الفضة الغذائي', unit: 'حبة', defaultPackPrice: 300, defaultPackQty: 5),
  PresetIngredient(category: 'الملونات الغذائية', name: 'سبراي ملون قطيفة (Velours)', unit: 'علبة', defaultPackPrice: 1800, defaultPackQty: 1),

  // 8. المواد الحافظة والمثبتات والمحسنات
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'مثبت الكريمة (Fixe-chantilly)', unit: 'غ', defaultPackPrice: 120, defaultPackQty: 20),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'محسن كيك / جينواز (SP)', unit: 'غ', defaultPackPrice: 450, defaultPackQty: 200),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'جيلاتين حلال (بودرة / أوراق)', unit: 'غ', defaultPackPrice: 500, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'أغار أغار (جيلاتين نباتي)', unit: 'غ', defaultPackPrice: 700, defaultPackQty: 50),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'بيكتين (Pectine)', unit: 'غ', defaultPackPrice: 800, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'حمض الستريك (حجر الليم)', unit: 'غ', defaultPackPrice: 150, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'غلسرين غذائي', unit: 'مل', defaultPackPrice: 350, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'صمغ الزانثان (Xanthane)', unit: 'غ', defaultPackPrice: 600, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'CMC (تايلوز لعجينة السكر)', unit: 'غ', defaultPackPrice: 500, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'سوربات البوتاسيوم (E202 حافظ)', unit: 'غ', defaultPackPrice: 400, defaultPackQty: 100),
  PresetIngredient(category: 'المواد الحافظة والمحسنات', name: 'ناباج شفاف (Nappage)', unit: 'غ', defaultPackPrice: 450, defaultPackQty: 500),

  // 9. العجائن والتزيين
  PresetIngredient(category: 'العجائن والتزيين', name: 'عجينة السكر (بيضاء / ملونة)', unit: 'غ', defaultPackPrice: 550, defaultPackQty: 1000),
  PresetIngredient(category: 'العجائن والتزيين', name: 'عجينة اللوز (Marzipan)', unit: 'غ', defaultPackPrice: 1800, defaultPackQty: 1000),
  PresetIngredient(category: 'العجائن والتزيين', name: 'عجينة فيلو / ديول', unit: 'علبة', defaultPackPrice: 180, defaultPackQty: 1),
  PresetIngredient(category: 'العجائن والتزيين', name: 'عجينة مورقة جاهزة', unit: 'غ', defaultPackPrice: 400, defaultPackQty: 500),
  PresetIngredient(category: 'العجائن والتزيين', name: 'سبرينكلز / فيرميسيل', unit: 'غ', defaultPackPrice: 450, defaultPackQty: 250),
  PresetIngredient(category: 'العجائن والتزيين', name: 'لؤلؤ غذائي (Perles)', unit: 'غ', defaultPackPrice: 500, defaultPackQty: 100),
  PresetIngredient(category: 'العجائن والتزيين', name: 'ورود سكر جاهزة', unit: 'حبة', defaultPackPrice: 40, defaultPackQty: 1),
  PresetIngredient(category: 'العجائن والتزيين', name: 'صورة غذائية (ويفر / شوقر شيت)', unit: 'حبة', defaultPackPrice: 450, defaultPackQty: 1),

  // 10. الفواكه الطازجة
  PresetIngredient(category: 'الفواكه الطازجة', name: 'ليمون (قارص)', unit: 'غ', defaultPackPrice: 250, defaultPackQty: 1000),
  PresetIngredient(category: 'الفواكه الطازجة', name: 'برتقال', unit: 'غ', defaultPackPrice: 200, defaultPackQty: 1000),
  PresetIngredient(category: 'الفواكه الطازجة', name: 'فراولة', unit: 'غ', defaultPackPrice: 450, defaultPackQty: 1000),
  PresetIngredient(category: 'الفواكه الطازجة', name: 'موز', unit: 'غ', defaultPackPrice: 450, defaultPackQty: 1000),
  PresetIngredient(category: 'الفواكه الطازجة', name: 'توت (فرامبواز / بلوبيري)', unit: 'غ', defaultPackPrice: 1800, defaultPackQty: 1000),
  PresetIngredient(category: 'الفواكه الطازجة', name: 'بيوريه فواكه جاهز', unit: 'غ', defaultPackPrice: 1600, defaultPackQty: 1000),

  // 11. مواد التغليف والتقديم
  PresetIngredient(category: 'مواد التغليف', name: 'علبة حلويات صغيرة', unit: 'حبة', defaultPackPrice: 35, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'علبة حلويات متوسطة', unit: 'حبة', defaultPackPrice: 60, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'علبة حلويات كبيرة / أعراس', unit: 'حبة', defaultPackPrice: 120, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'علبة كب كيك', unit: 'حبة', defaultPackPrice: 80, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'قاعدة كيك كرتونية (Board)', unit: 'حبة', defaultPackPrice: 70, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'كيسات (Caissettes) عادية', unit: 'حبة', defaultPackPrice: 2, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'كيسات فاخرة / دانتيل', unit: 'حبة', defaultPackPrice: 8, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'أكياس سيلوفان شفافة', unit: 'حبة', defaultPackPrice: 5, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'شريط ساتان / زينة', unit: 'حبة', defaultPackPrice: 15, defaultPackQty: 1),
  PresetIngredient(category: 'مواد التغليف', name: 'ملصق شعار المحل (Sticker)', unit: 'حبة', defaultPackPrice: 5, defaultPackQty: 1),

  // 12. مصاريف التشغيل
  PresetIngredient(category: 'مصاريف التشغيل', name: 'غاز (فرن)', unit: 'علبة', defaultPackPrice: 150, defaultPackQty: 1),
  PresetIngredient(category: 'مصاريف التشغيل', name: 'كهرباء وماء', unit: 'علبة', defaultPackPrice: 100, defaultPackQty: 1),
  PresetIngredient(category: 'مصاريف التشغيل', name: 'يد عاملة / تحضير', unit: 'علبة', defaultPackPrice: 500, defaultPackQty: 1),
];

// ============================================================
//  نموذج المكون والوصفة
// ============================================================
class CalcIngredient {
  String name;
  double qty;
  String unit;
  double packPrice;
  double packQty;

  CalcIngredient({
    required this.name,
    required this.qty,
    required this.unit,
    required this.packPrice,
    required this.packQty,
  });

  double get cost => packQty <= 0 ? 0 : (qty / packQty) * packPrice;

  Map<String, dynamic> toMap() => {
        'name': name,
        'qty': qty,
        'unit': unit,
        'pack_price': packPrice,
        'pack_qty': packQty,
      };

  factory CalcIngredient.fromMap(Map<String, dynamic> m) => CalcIngredient(
        name: '${m['name'] ?? ''}',
        qty: (m['qty'] as num?)?.toDouble() ?? 0,
        unit: '${m['unit'] ?? 'غ'}',
        packPrice: (m['pack_price'] as num?)?.toDouble() ?? 0,
        packQty: (m['pack_qty'] as num?)?.toDouble() ?? 1000,
      );
}

class SavedRecipe {
  final int? id;
  final String name;
  final int basePieces;
  final List<CalcIngredient> ingredients;
  final double extraCost;
  final double profitMargin;
  final String notes;

  const SavedRecipe({
    this.id,
    required this.name,
    required this.basePieces,
    required this.ingredients,
    this.extraCost = 0,
    this.profitMargin = 40,
    this.notes = '',
  });

  double get ingredientsCost =>
      ingredients.fold<double>(0, (sum, i) => sum + i.cost);

  double get totalCost => ingredientsCost + extraCost;

  double get unitCost => basePieces <= 0 ? 0 : totalCost / basePieces;

  double get suggestedUnitPrice => unitCost * (1 + profitMargin / 100);

  factory SavedRecipe.fromMap(Map<String, dynamic> m) {
    final raw = (m['ingredients'] as List?) ?? const [];
    return SavedRecipe(
      id: (m['id'] as num?)?.toInt(),
      name: '${m['name'] ?? ''}',
      basePieces: (m['base_pieces'] as num?)?.toInt() ?? 1,
      ingredients: raw
          .map((e) => CalcIngredient.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      extraCost: (m['extra_cost'] as num?)?.toDouble() ?? 0,
      profitMargin: (m['profit_margin'] as num?)?.toDouble() ?? 40,
      notes: '${m['notes'] ?? ''}',
    );
  }
}

String _fmtNum(double v) {
  if (v == v.roundToDouble()) return v.round().toString();
  return v.toStringAsFixed(1);
}

String _fmtDzd(double v) => dzd(v.round());

// ============================================================
//  الشاشة الرئيسية: 4 بطاقات كما في التصميم المطلوب
// ============================================================
class BakerCalculatorScreen extends StatelessWidget {
  const BakerCalculatorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حاسبة الحلواني')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '🧁 حاسبة الحلواني',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: kBrown),
            ),
            const SizedBox(height: 4),
            const Text(
              'أدوات حساب دقيقة لصناعة الحلويات وتسعيرها',
              style: TextStyle(color: kMuted, fontSize: 14),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.92,
                children: [
                  _CalcCard(
                    bg: const Color(0xFFFDF3E7),
                    iconColor: const Color(0xFFB36B1E),
                    icon: Icons.balance,
                    title: 'حساب المقادير',
                    subtitle: 'تعديل كميات الوصفات حسب عدد القطع',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const RecipeScalerScreen()),
                    ),
                  ),
                  _CalcCard(
                    bg: const Color(0xFFEBF6EE),
                    iconColor: const Color(0xFF2E7D32),
                    icon: Icons.calculate_outlined,
                    title: 'حساب التكلفة',
                    subtitle: 'تكلفة كل وصفة وقطعة بدقة',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const CostCalculatorScreen()),
                    ),
                  ),
                  _CalcCard(
                    bg: const Color(0xFFEBF3FC),
                    iconColor: const Color(0xFF1565C0),
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'سعر البيع والربح',
                    subtitle: 'تحديد السعر وهامش الربح الصافي',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ProfitCalculatorScreen()),
                    ),
                  ),
                  _CalcCard(
                    bg: const Color(0xFFFCEBF0),
                    iconColor: kPrimary,
                    icon: Icons.menu_book_outlined,
                    title: 'وصفات محفوظة',
                    subtitle: 'تخزين الوصفات وتكاليفها في Supabase',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SavedRecipesScreen()),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalcCard extends StatelessWidget {
  final Color bg;
  final Color iconColor;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _CalcCard({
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
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 40, color: iconColor),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: kBrown,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: iconColor.withOpacity(0.9), height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
//  منتقي المكونات من المكتبة الثرية (120+ مادة)
// ============================================================
Future<CalcIngredient?> _pickIngredientDialog(BuildContext context) async {
  return showModalBottomSheet<CalcIngredient>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => const _IngredientPickerSheet(),
  );
}

class _IngredientPickerSheet extends StatefulWidget {
  const _IngredientPickerSheet();

  @override
  State<_IngredientPickerSheet> createState() => _IngredientPickerSheetState();
}

class _IngredientPickerSheetState extends State<_IngredientPickerSheet> {
  String _query = '';
  String _category = 'الكل';

  void _openCustom() {
    Navigator.of(context).pop(
      CalcIngredient(name: 'مكون مخصص', qty: 100, unit: 'غ', packPrice: 500, packQty: 1000),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = kPresetIngredients.where((p) {
      final okCat = _category == 'الكل' || p.category == _category;
      final okQ = _query.isEmpty ||
          p.name.contains(_query) ||
          p.category.contains(_query);
      return okCat && okQ;
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, ctrl) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'اختر مكونًا',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton.icon(
                  onPressed: _openCustom,
                  icon: const Icon(Icons.add),
                  label: const Text('مكون مخصص'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: InputDecoration(
                hintText: 'ابحث: لوز، ملون، نكهة، جيلاتين، علب...',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                fillColor: kCream,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final c in kIngredientCategories)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      label: Text(c, style: const TextStyle(fontSize: 12)),
                      selected: _category == c,
                      onSelected: (_) => setState(() => _category = c),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 12),
          Expanded(
            child: ListView.builder(
              controller: ctrl,
              itemCount: list.length,
              itemBuilder: (_, i) {
                final p = list[i];
                return ListTile(
                  title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    '${p.category} · ${_fmtDzd(p.defaultPackPrice)} لكل ${_fmtNum(p.defaultPackQty)} ${p.unit}',
                    style: const TextStyle(fontSize: 12, color: kMuted),
                  ),
                  trailing: const Icon(Icons.add_circle_outline, color: kPrimary),
                  onTap: () => Navigator.of(context).pop(
                    CalcIngredient(
                      name: p.name,
                      qty: p.unit == 'غ' || p.unit == 'مل' ? 100 : 1,
                      unit: p.unit,
                      packPrice: p.defaultPackPrice,
                      packQty: p.defaultPackQty,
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
//  1) شاشة حساب المقادير (تحجيم الوصفات حسب عدد القطع)
// ============================================================
class RecipeScalerScreen extends StatefulWidget {
  final SavedRecipe? initialRecipe;
  const RecipeScalerScreen({super.key, this.initialRecipe});

  @override
  State<RecipeScalerScreen> createState() => _RecipeScalerScreenState();
}

class _RecipeScalerScreenState extends State<RecipeScalerScreen> {
  final _baseCtrl = TextEditingController(text: '30');
  final _targetCtrl = TextEditingController(text: '60');
  final List<CalcIngredient> _items = [];
  String _recipeName = 'وصفة مخصصة';

  @override
  void initState() {
    super.initState();
    final r = widget.initialRecipe;
    if (r != null) {
      _recipeName = r.name;
      _baseCtrl.text = '${r.basePieces}';
      _targetCtrl.text = '${r.basePieces * 2}';
      _items.addAll(
        r.ingredients.map((e) => CalcIngredient.fromMap(e.toMap())),
      );
    }
  }

  @override
  void dispose() {
    _baseCtrl.dispose();
    _targetCtrl.dispose();
    super.dispose();
  }

  double get _factor {
    final b = double.tryParse(_baseCtrl.text.trim()) ?? 1;
    final t = double.tryParse(_targetCtrl.text.trim()) ?? 1;
    return b <= 0 ? 1 : t / b;
  }

  void _copyShoppingList() {
    final buf = StringBuffer();
    buf.writeln('مقادير "$_recipeName" لـ ${_targetCtrl.text} حبة:');
    for (final it in _items) {
      buf.writeln('• ${it.name}: ${_fmtNum(it.qty * _factor)} ${it.unit}');
    }
    Clipboard.setData(ClipboardData(text: buf.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ المقادير الجديدة للحافظة!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final factor = _factor;
    return Scaffold(
      appBar: AppBar(
        title: const Text('حساب المقادير'),
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              tooltip: 'نسخ قائمة المقادير',
              icon: const Icon(Icons.copy),
              onPressed: _copyShoppingList,
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final ing = await _pickIngredientDialog(context);
          if (ing != null && mounted) setState(() => _items.add(ing));
        },
        icon: const Icon(Icons.add),
        label: const Text('إضافة مكون'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        children: [
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_recipeName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _baseCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'العدد الأساسي (حبة)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _targetCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'العدد المطلوب (حبة)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'معامل الضرب: × ${factor.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: Text('أضف مكونات الوصفة من الزر أدناه أو افتح وصفة محفوظة.'),
              ),
            )
          else
            for (var i = 0; i < _items.length; i++)
              Card(
                elevation: 0,
                color: Colors.white,
                margin: const EdgeInsets.symmetric(vertical: 4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                child: ListTile(
                  title: Text(_items[i].name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    'الأصل: ${_fmtNum(_items[i].qty)} ${_items[i].unit}  ←  الجديد: ${_fmtNum(_items[i].qty * factor)} ${_items[i].unit}',
                    style: const TextStyle(color: kPrimary, fontWeight: FontWeight.w600),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => setState(() => _items.removeAt(i)),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

// ============================================================
//  2) شاشة حساب التكلفة الدقيقة + حفظ الوصفة في Supabase
// ============================================================
class CostCalculatorScreen extends StatefulWidget {
  final SavedRecipe? initialRecipe;
  const CostCalculatorScreen({super.key, this.initialRecipe});

  @override
  State<CostCalculatorScreen> createState() => _CostCalculatorScreenState();
}

class _CostCalculatorScreenState extends State<CostCalculatorScreen> {
  final _nameCtrl = TextEditingController();
  final _piecesCtrl = TextEditingController(text: '30');
  final _extraCtrl = TextEditingController(text: '0');
  final List<CalcIngredient> _items = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.initialRecipe;
    if (r != null) {
      _nameCtrl.text = r.name;
      _piecesCtrl.text = '${r.basePieces}';
      _extraCtrl.text = _fmtNum(r.extraCost);
      _items.addAll(
        r.ingredients.map((e) => CalcIngredient.fromMap(e.toMap())),
      );
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _piecesCtrl.dispose();
    _extraCtrl.dispose();
    super.dispose();
  }

  double get _ingredientsCost => _items.fold<double>(0, (s, i) => s + i.cost);
  double get _extraCost => double.tryParse(_extraCtrl.text.trim()) ?? 0;
  double get _totalCost => _ingredientsCost + _extraCost;
  int get _pieces => int.tryParse(_piecesCtrl.text.trim()) ?? 1;
  double get _unitCost => _pieces <= 0 ? 0 : _totalCost / _pieces;

  Future<void> _editIngredient(int index) async {
    final it = _items[index];
    final nameCtrl = TextEditingController(text: it.name);
    final qtyCtrl = TextEditingController(text: _fmtNum(it.qty));
    final packPriceCtrl = TextEditingController(text: _fmtNum(it.packPrice));
    final packQtyCtrl = TextEditingController(text: _fmtNum(it.packQty));
    var unit = it.unit;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('تعديل المكون'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'اسم المكون'),
                ),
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
                      items: [
                        for (final u in kCalcUnits) DropdownMenuItem(value: u, child: Text(u)),
                      ],
                      onChanged: (v) => setLocal(() => unit = v ?? unit),
                    ),
                  ],
                ),
                TextField(
                  controller: packPriceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'سعر العبوة / الكيلو (د.ج)'),
                ),
                TextField(
                  controller: packQtyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'وزن/عدد العبوة (مثال: 1000 غ)'),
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
        it.packPrice = double.tryParse(packPriceCtrl.text.trim()) ?? it.packPrice;
        it.packQty = double.tryParse(packQtyCtrl.text.trim()) ?? it.packQty;
      });
    }
  }

  Future<void> _saveToSupabase() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل اسم الوصفة أولًا')),
      );
      return;
    }
    setState(() => _saving = true);
    final payload = {
      'name': name,
      'base_pieces': _pieces <= 0 ? 1 : _pieces,
      'ingredients': _items.map((e) => e.toMap()).toList(),
      'extra_cost': _extraCost,
      'profit_margin': widget.initialRecipe?.profitMargin ?? 40,
    };
    try {
      if (widget.initialRecipe?.id != null) {
        await db.from('recipes').update(payload).eq('id', widget.initialRecipe!.id!);
      } else {
        await db.from('recipes').insert(payload);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الوصفة بنجاح في Supabase!')),
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر الحفظ. تأكد من إنشاء جدول recipes في Supabase.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('حساب التكلفة'),
        actions: [
          IconButton(
            tooltip: 'حفظ الوصفة',
            icon: const Icon(Icons.save_outlined),
            onPressed: _saving ? null : _saveToSupabase,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final ing = await _pickIngredientDialog(context);
          if (ing != null && mounted) setState(() => _items.add(ing));
        },
        icon: const Icon(Icons.add),
        label: const Text('إضافة مكون'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 100),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'اسم الوصفة (مثال: دزيريات، بقلاوة)',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderSide: BorderSide.none),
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
                    labelText: 'عدد الحبات الناتج',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _extraCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'مصاريف إضافية (د.ج)',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderSide: BorderSide.none),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEBF6EE),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('تكلفة المكونات:'),
                    Text(_fmtDzd(_ingredientsCost), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('إجمالي تكلفة الوصفة:'),
                    Text(_fmtDzd(_totalCost), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('تكلفة الحبة الواحدة:', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text(
                      _fmtDzd(_unitCost),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF2E7D32)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _items.length; i++)
            Card(
              elevation: 0,
              color: Colors.white,
              margin: const EdgeInsets.symmetric(vertical: 4),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: ListTile(
                title: Text(_items[i].name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '${_fmtNum(_items[i].qty)} ${_items[i].unit} (العبوة: ${_fmtDzd(_items[i].packPrice)} / ${_fmtNum(_items[i].packQty)} ${_items[i].unit})',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _fmtDzd(_items[i].cost),
                      style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () => setState(() => _items.removeAt(i)),
                    ),
                  ],
                ),
                onTap: () => _editIngredient(i),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
//  3) شاشة سعر البيع والربح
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
  double _margin = 50;

  @override
  void initState() {
    super.initState();
    _costCtrl = TextEditingController(text: _fmtNum(widget.initialUnitCost));
  }

  @override
  void dispose() {
    _costCtrl.dispose();
    _qtyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unitCost = double.tryParse(_costCtrl.text.trim()) ?? 0;
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 1;
    final sellPrice = unitCost * (1 + _margin / 100);
    final profitPerUnit = sellPrice - unitCost;
    final totalProfit = profitPerUnit * qty;

    return Scaffold(
      appBar: AppBar(title: const Text('سعر البيع والربح')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _costCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'تكلفة الحبة الواحدة (د.ج)',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _qtyCtrl,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'عدد الحبات في الطلبية',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'هامش الربح المطلوب: ${_margin.round()}%',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          Slider(
            value: _margin,
            min: 5,
            max: 200,
            divisions: 39,
            label: '${_margin.round()}%',
            onChanged: (v) => setState(() => _margin = v),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFEBF3FC),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('سعر البيع المقترح للحبة:'),
                    Text(
                      _fmtDzd(sellPrice),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1565C0)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('الربح الصافي للحبة:'),
                    Text(_fmtDzd(profitPerUnit), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const Divider(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('إجمالي الربح لـ $qty حبة:', style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(
                      _fmtDzd(totalProfit),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF2E7D32)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
//  4) شاشة الوصفات المحفوظة (Supabase)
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
      _recipes = List<Map<String, dynamic>>.from(rows)
          .map(SavedRecipe.fromMap)
          .toList();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تحميل الوصفات. تأكد من إنشاء جدول recipes في Supabase.')),
        );
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _delete(SavedRecipe r) async {
    if (r.id == null) return;
    try {
      await db.from('recipes').delete().eq('id', r.id!);
      _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر حذف الوصفة')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('وصفات محفوظة')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final changed = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => const CostCalculatorScreen()),
          );
          if (changed == true) _load();
        },
        icon: const Icon(Icons.add),
        label: const Text('وصفة جديدة'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _recipes.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(child: Text('لا توجد وصفات محفوظة بعد')),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                      itemCount: _recipes.length,
                      itemBuilder: (_, i) {
                        final r = _recipes[i];
                        return Card(
                          elevation: 0,
                          color: Colors.white,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: kPrimarySoft,
                              child: Icon(Icons.menu_book, color: kPrimary),
                            ),
                            title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(
                              '${r.basePieces} حبة · تكلفة الحبة: ${_fmtDzd(r.unitCost)}',
                            ),
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) async {
                                if (v == 'scale') {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => RecipeScalerScreen(initialRecipe: r),
                                    ),
                                  );
                                } else if (v == 'profit') {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ProfitCalculatorScreen(initialUnitCost: r.unitCost),
                                    ),
                                  );
                                } else if (v == 'edit') {
                                  final changed = await Navigator.of(context).push<bool>(
                                    MaterialPageRoute(
                                      builder: (_) => CostCalculatorScreen(initialRecipe: r),
                                    ),
                                  );
                                  if (changed == true) _load();
                                } else if (v == 'delete') {
                                  _delete(r);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'scale', child: Text('تعديل المقادير')),
                                PopupMenuItem(value: 'profit', child: Text('سعر البيع والربح')),
                                PopupMenuItem(value: 'edit', child: Text('تعديل الوصفة')),
                                PopupMenuItem(value: 'delete', child: Text('حذف', style: TextStyle(color: Colors.red))),
                              ],
                            ),
                            onTap: () async {
                              final changed = await Navigator.of(context).push<bool>(
                                MaterialPageRoute(
                                  builder: (_) => CostCalculatorScreen(initialRecipe: r),
                                ),
                              );
                              if (changed == true) _load();
                            },
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
