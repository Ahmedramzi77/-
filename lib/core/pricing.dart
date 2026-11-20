import '../models/models.dart';

/// أسعار الصرف ومعاملات التحويل (تُدار من لوحة المدير فقط - جدول exchange_rates)
class ExchangeRate {
  final String id;
  final String regionName;
  final String currency;
  final double buyRate;
  final double sellRate;
  final DateTime? updatedAt;
  final String updatedBy;
  final String updatedByName;

  ExchangeRate({
    required this.id,
    required this.regionName,
    required this.currency,
    required this.buyRate,
    required this.sellRate,
    this.updatedAt,
    this.updatedBy = '',
    this.updatedByName = '',
  });

  factory ExchangeRate.fromMap(Json m) => ExchangeRate(
        id: '${m['id'] ?? ''}',
        regionName: '${m['region_name'] ?? m['regionName'] ?? 'north'}',
        currency: '${m['currency'] ?? 'SAR'}',
        buyRate: toD(m['buy_rate'] ?? m['buyRate']),
        sellRate: toD(m['sell_rate'] ?? m['sellRate']),
        updatedAt: parseDate(m['updated_at'] ?? m['updatedAt']),
        updatedBy: '${m['updated_by'] ?? m['updatedBy'] ?? ''}',
        updatedByName: '${m['updated_by_name'] ?? m['updatedByName'] ?? ''}',
      );

  String get label => switch (id) {
        'old_to_new_rate' =>
          'معامل تحويل الريال القديم إلى الريال الجديد (1 قديم = ? جديد)',
        'south_gateway_ratio' =>
          'معامل بوابة الجنوب المعتمد (1 قديم = ? جديد)',
        'north_sar' => 'صرف السعودي - صنعاء (الريال القديم)',
        'south_sar' => 'صرف السعودي - عدن (الريال الجديد)',
        'yer_factor' => 'معامل التحويل الإضافي',
        _ => '$regionName - $currency',
      };
}

/// سجل تعديلات أسعار الصرف ومعامل التحويل
class ExchangeRateLog {
  final String id;
  final String rateId;
  final double? oldBuy;
  final double? oldSell;
  final double newBuy;
  final double newSell;
  final String changedBy;
  final String changedByName;
  final String note;
  final DateTime createdAt;

  ExchangeRateLog({
    required this.id,
    required this.rateId,
    this.oldBuy,
    this.oldSell,
    required this.newBuy,
    required this.newSell,
    this.changedBy = '',
    this.changedByName = '',
    this.note = '',
    required this.createdAt,
  });

  factory ExchangeRateLog.fromMap(Json m) => ExchangeRateLog(
        id: '${m['id'] ?? ''}',
        rateId: '${m['rate_id'] ?? ''}',
        oldBuy: m['old_buy'] == null ? null : toD(m['old_buy']),
        oldSell: m['old_sell'] == null ? null : toD(m['old_sell']),
        newBuy: toD(m['new_buy']),
        newSell: toD(m['new_sell']),
        changedBy: '${m['changed_by'] ?? ''}',
        changedByName: '${m['changed_by_name'] ?? ''}',
        note: '${m['note'] ?? ''}',
        createdAt: parseDate(m['created_at']) ?? DateTime.now(),
      );
}

/// إعدادات التسعير الإقليمي (شمال/جنوب) ومعامل التحويل الديناميكي بدون تحويل مزدوج
class PricingConfig {
  /// المعامل الافتراضي: 1 ريال قديم = 2.96 ريال جديد
  static const double defaultConversionRate = 2.96;

  /// علاقة التسعير المعتمدة: 1 سبأفون = 10 YOO
  /// (1 وحدة يو = 1.21 ريال قديم => 1 وحدة سبأفون = 12.10 ريال قديم)
  static const double youUnitBaseOld = 1.21;
  static const double sabafonUnitBaseOld = 12.10;

  final double northSar; // 140
  final double southSar; // 414.4
  final double yerFactor; // مرجعي فقط
  final double southRatio; // 2.96
  final double conversionRate; // المعامل الديناميكي (old_to_new_rate)

  const PricingConfig({
    this.northSar = 140,
    this.southSar = 414.4,
    this.yerFactor = 2.96,
    this.southRatio = defaultConversionRate,
    this.conversionRate = defaultConversionRate,
  });

  factory PricingConfig.fromRates(List<ExchangeRate> rates) {
    double pick(String id, double def) {
      for (final r in rates) {
        if (r.id == id && r.sellRate > 0) return r.sellRate;
      }
      return def;
    }

    final ratio = pick('south_gateway_ratio', defaultConversionRate);
    final conv = pick('old_to_new_rate', ratio);
    return PricingConfig(
      northSar: pick('north_sar', 140),
      southSar: pick('south_sar', 414.4),
      yerFactor: pick('yer_factor', conv),
      southRatio: ratio,
      conversionRate: conv > 0 ? conv : defaultConversionRate,
    );
  }

  /// تحويل صحيح: الريال القديم × معامل التحويل = الريال الجديد
  double oldToNew(double oldAmount) => _r2(oldAmount * effectiveConversionRate);

  /// التحويل العكسي للعرض المرجعي فقط: الريال الجديد ÷ معامل التحويل = الريال القديم
  double newToOld(double newAmount) =>
      effectiveConversionRate > 0 ? _r2(newAmount / effectiveConversionRate) : newAmount;

  double get effectiveConversionRate =>
      conversionRate > 0 ? conversionRate : defaultConversionRate;

  double get sarRatio => effectiveConversionRate;

  /// هل الباقة من باقات يو السعر الموحد (للأرقام الجنوبية فقط)؟
  bool isYouSouthUnified(Package pkg, [String? providerId]) {
    final pid = providerId ?? pkg.providerId;
    return pid == 'you' &&
        (pkg.regionTarget == 'south' ||
            pkg.category.contains('الموحد') ||
            pkg.name.contains('موحد'));
  }

  /// معامل التحويل المعروض للمستخدم بحسب الحساب والبوابة والشركة
  double rateFor({
    required bool northGateway,
    String providerId = '',
    String userCurrency = 'old_yer',
  }) {
    if (userCurrency != 'new_yer') return 0;
    if (providerId == 'yemen_mobile' && !northGateway) return 0;
    return _r2(effectiveConversionRate);
  }

  /// السعر النهائي بالعملة الفعلية لمحفظة العميل (مطابق تماماً لـ _execute_buy_package)
  double packagePriceFor(
    Package pkg, {
    required String accountRegion,
    required String gatewayRegion,
  }) {
    final isSouthAccount = accountRegion == 'south';
    final isSouthGateway = gatewayRegion == 'south';

    if (isYouSouthUnified(pkg)) {
      final southFixed = pkg.southPrice > 0 ? pkg.southPrice : pkg.price;
      if (isSouthAccount) return southFixed; // سعر موحد ثابت بالريال الجديد
      return _r2(southFixed / effectiveConversionRate);
    }

    if (pkg.providerId == 'yemen_mobile') {
      // يمن موبايل: السعر واحد في الشمال والجنوب إلا عند استخدام حساب الجنوب للبوابة الشمالية
      if (!isSouthAccount || isSouthGateway) return pkg.price;
      return _r2(pkg.price * effectiveConversionRate);
    }

    // بقية الشركات (سبأفون، يو العادية، عدن نت، يمن نت، ثابت، واي، يمن 4G):
    // سعر القاعدة مخزن بالريال القديم؛ حساب الجنوب يضرب بمعامل التحويل مرة واحدة فقط
    return isSouthAccount ? _r2(pkg.price * effectiveConversionRate) : pkg.price;
  }

  /// واجهة متوافقة مع الاستدعاءات القائمة
  double priceFor({
    required Package pkg,
    required String providerId,
    required bool northGateway,
    required String userCurrency,
  }) {
    final accRegion = userCurrency == 'new_yer' ? 'south' : 'north';
    final gwRegion = accRegion == 'north' ? 'north' : (northGateway ? 'north' : 'south');
    return packagePriceFor(
      pkg,
      accountRegion: accRegion,
      gatewayRegion: gwRegion,
    );
  }

  /// تسعير المبلغ المخصص / الوحدات (بما فيها علاقة 1 سبأفون = 10 YOO)
  double customAmountFor({
    required double amount,
    required String providerId,
    required bool northGateway,
    required String userCurrency,
    bool unitMode = false,
  }) {
    final isSouthAccount = userCurrency == 'new_yer';

    if (unitMode && providerId == 'sabafon') {
      // 1 وحدة سبأفون = 10 وحدات YOO = 12.10 ريال قديم
      final baseOld = _r2(amount * sabafonUnitBaseOld);
      return isSouthAccount ? _r2(baseOld * effectiveConversionRate) : baseOld;
    }

    if (providerId == 'yemen_mobile') {
      if (!isSouthAccount || !northGateway) return amount;
      return _r2(amount * effectiveConversionRate);
    }

    return isSouthAccount ? _r2(amount * effectiveConversionRate) : amount;
  }

  /// تسعير عروض الألعاب والتطبيقات والبطاقات
  double offerPriceFor(double baseOldPrice, {required String accountRegion}) {
    if (accountRegion == 'south') return _r2(baseOldPrice * effectiveConversionRate);
    return baseOldPrice;
  }

  /// سعر وحدة سبأفون بالعملة القديمة (12.10 = 10 × 1.21)
  double get sabafonUnitPrice => sabafonUnitBaseOld;

  static double _r2(double v) => (v * 100).roundToDouble() / 100;
}

/// نتيجة التوجيه الذكي للبوابة
class GatewayDecision {
  final bool allowed;
  final String accountRegion;
  final String gatewayRegion;
  final String gatewayProfile; // 'default' (south) | 'north'
  final bool appliesConversion;
  final double effectiveRate;
  final String? blockReason;

  const GatewayDecision({
    required this.allowed,
    required this.accountRegion,
    required this.gatewayRegion,
    required this.gatewayProfile,
    required this.appliesConversion,
    required this.effectiveRate,
    this.blockReason,
  });

  bool get isNorthGateway => gatewayRegion == 'north';
}

/// الموجّه الذكي بين بوابة الجنوب والشمال وفق صلاحيات الحساب وقواعد الأرقام
class SmartGatewayRouter {
  static const String yemenMobileNorthBlockedMsg =
      'هذا الرقم تابع للشمال، لا يمكن تسديده عبر بوابة الجنوب. يرجى استخدام بوابة الشمال.';
  static const String youUnifiedSouthOnlyMsg =
      'باقات السعر الموحد الخاصة بـ YOO متاحة للأرقام التابعة للجنوب فقط.';
  static const String sabafonSouthOnlyGatewayMsg =
      'هذه الباقة مخصصة لبوابة الجنوب فقط ولا تدعمها البوابة الشمالية.';

  static GatewayDecision resolve({
    required String accountRegion,
    required String providerId,
    required String numberRegion,
    String? requestedGatewayRegion,
    Package? pkg,
    PricingConfig pricing = const PricingConfig(),
  }) {
    final accReg = accountRegion == 'south' ? 'south' : 'north';

    // حساب الشمال مقفل على بوابة الشمال فقط
    var gwReg = accReg == 'north'
        ? 'north'
        : (requestedGatewayRegion == 'north' ? 'north' : 'south');

    final isYouUnified = pkg != null && pricing.isYouSouthUnified(pkg, providerId);
    if (isYouUnified && accReg == 'south') {
      gwReg = 'south';
    }

    final profile = gwReg == 'north' ? 'north' : 'default';

    // 1) حارس يمن موبايل: رقم الشمال ممنوع عبر بوابة الجنوب
    if (providerId == 'yemen_mobile' && gwReg == 'south' && numberRegion == 'north') {
      return GatewayDecision(
        allowed: false,
        accountRegion: accReg,
        gatewayRegion: gwReg,
        gatewayProfile: profile,
        appliesConversion: false,
        effectiveRate: 1.0,
        blockReason: yemenMobileNorthBlockedMsg,
      );
    }

    // 2) حارس باقات يو السعر الموحد: للأرقام الجنوبية فقط
    if (isYouUnified && numberRegion != 'south') {
      return GatewayDecision(
        allowed: false,
        accountRegion: accReg,
        gatewayRegion: gwReg,
        gatewayProfile: profile,
        appliesConversion: false,
        effectiveRate: 1.0,
        blockReason: youUnifiedSouthOnlyMsg,
      );
    }

    // 3) حارس باقات سبأفون الجنوبية الخاصة (sbay*) على بوابة الشمال
    if (pkg != null &&
        providerId == 'sabafon' &&
        pkg.operatorCode.startsWith('sbay') &&
        gwReg == 'north') {
      return GatewayDecision(
        allowed: false,
        accountRegion: accReg,
        gatewayRegion: gwReg,
        gatewayProfile: profile,
        appliesConversion: false,
        effectiveRate: 1.0,
        blockReason: sabafonSouthOnlyGatewayMsg,
      );
    }

    // حساب معامل التحويل الفعلي
    final converts = accReg == 'south' &&
        !isYouUnified &&
        (providerId != 'yemen_mobile' || gwReg == 'north');

    return GatewayDecision(
      allowed: true,
      accountRegion: accReg,
      gatewayRegion: gwReg,
      gatewayProfile: profile,
      appliesConversion: converts,
      effectiveRate: converts ? pricing.effectiveConversionRate : 1.0,
    );
  }
}

/// قواعد التوجيه الإقليمي (البوابة / موقع الرقم) - واجهة موحدة مع SmartGatewayRouter
class RegionRules {
  static String? check({
    required String providerId,
    required bool northGateway,
    required String numberRegion,
    String accountRegion = 'south',
    Package? pkg,
  }) {
    final decision = SmartGatewayRouter.resolve(
      accountRegion: accountRegion,
      providerId: providerId,
      numberRegion: numberRegion,
      requestedGatewayRegion: northGateway ? 'north' : 'south',
      pkg: pkg,
    );
    return decision.blockReason;
  }
}

/// تحويل الأرقام إلى كلمات عربية (مثال: 242 => مائتان واثنان وأربعون)
String arabicNumberWords(num value) {
  if (value.isNaN || value.isInfinite) return '';
  final neg = value < 0;
  var v = value.abs();
  final intPart = v.floor();
  final frac = ((v - intPart) * 100).round();
  var words = _intToWords(intPart);
  if (words.isEmpty) words = 'صفر';
  if (frac > 0) words = '$words فاصل ${_intToWords(frac)}';
  return neg ? 'سالب $words' : words;
}

const _ones = [
  '',
  'واحد',
  'اثنان',
  'ثلاثة',
  'أربعة',
  'خمسة',
  'ستة',
  'سبعة',
  'ثمانية',
  'تسعة',
  'عشرة',
  'أحد عشر',
  'اثنا عشر',
  'ثلاثة عشر',
  'أربعة عشر',
  'خمسة عشر',
  'ستة عشر',
  'سبعة عشر',
  'ثمانية عشر',
  'تسعة عشر',
];
const _tens = [
  '',
  '',
  'عشرون',
  'ثلاثون',
  'أربعون',
  'خمسون',
  'ستون',
  'سبعون',
  'ثمانون',
  'تسعون',
];
const _hundreds = [
  '',
  'مائة',
  'مائتان',
  'ثلاثمائة',
  'أربعمائة',
  'خمسمائة',
  'ستمائة',
  'سبعمائة',
  'ثمانمائة',
  'تسعمائة',
];

String _below1000(int n) {
  final parts = <String>[];
  final h = n ~/ 100;
  final r = n % 100;
  if (h > 0) parts.add(_hundreds[h]);
  if (r > 0) {
    if (r < 20) {
      parts.add(_ones[r]);
    } else {
      final o = r % 10;
      final t = r ~/ 10;
      parts.add(o > 0 ? '${_ones[o]} و${_tens[t]}' : _tens[t]);
    }
  }
  return parts.join(' و');
}

String _intToWords(int n) {
  if (n == 0) return '';
  final parts = <String>[];
  final millions = n ~/ 1000000;
  final thousands = (n % 1000000) ~/ 1000;
  final rest = n % 1000;
  if (millions > 0) {
    parts.add(millions == 1
        ? 'مليون'
        : millions == 2
            ? 'مليونان'
            : (millions <= 10
                ? '${_below1000(millions)} ملايين'
                : '${_below1000(millions)} مليون'));
  }
  if (thousands > 0) {
    parts.add(thousands == 1
        ? 'ألف'
        : thousands == 2
            ? 'ألفان'
            : (thousands <= 10
                ? '${_below1000(thousands)} آلاف'
                : '${_below1000(thousands)} ألف'));
  }
  if (rest > 0) parts.add(_below1000(rest));
  return parts.join(' و');
}
