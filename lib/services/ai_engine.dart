import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/pricing.dart';
import '../core/utils.dart';
import '../models/models.dart';

/// سياق البيانات المحلية/المخزنة مؤقتاً لتشغيل المساعد الذكي بدون إنترنت
class AiOfflineContext {
  final AppUser? user;
  final AppSettings? settings;
  final double conversionRate;
  final double northSar;
  final double southSar;
  final List<Package> packages;
  final List<Txn> recentTxns;
  final List<DepositBank> banks;
  final List<DepositBankAccount> bankAccounts;
  final List<ExchangeCompany> exchangeCompanies;
  final List<TransferReceiver> receivers;
  final Map<String, dynamic>? adminSummary;

  const AiOfflineContext({
    this.user,
    this.settings,
    this.conversionRate = PricingConfig.defaultConversionRate,
    this.northSar = 140,
    this.southSar = 414.4,
    this.packages = const [],
    this.recentTxns = const [],
    this.banks = const [],
    this.bankAccounts = const [],
    this.exchangeCompanies = const [],
    this.receivers = const [],
    this.adminSummary,
  });

  AiOfflineContext copyWith({
    AppUser? user,
    AppSettings? settings,
    double? conversionRate,
    double? northSar,
    double? southSar,
    List<Package>? packages,
    List<Txn>? recentTxns,
    List<DepositBank>? banks,
    List<DepositBankAccount>? bankAccounts,
    List<ExchangeCompany>? exchangeCompanies,
    List<TransferReceiver>? receivers,
    Map<String, dynamic>? adminSummary,
  }) =>
      AiOfflineContext(
        user: user ?? this.user,
        settings: settings ?? this.settings,
        conversionRate: conversionRate ?? this.conversionRate,
        northSar: northSar ?? this.northSar,
        southSar: southSar ?? this.southSar,
        packages: packages ?? this.packages,
        recentTxns: recentTxns ?? this.recentTxns,
        banks: banks ?? this.banks,
        bankAccounts: bankAccounts ?? this.bankAccounts,
        exchangeCompanies: exchangeCompanies ?? this.exchangeCompanies,
        receivers: receivers ?? this.receivers,
        adminSummary: adminSummary ?? this.adminSummary,
      );
}

/// محرك الذكاء الاصطناعي المدرّب والمدمج داخل التطبيق («اليوسفي AI»)
/// يعمل محلياً بسرعة فائقة حتى عند انقطاع الإنترنت بالكامل، ويدعم الفصحى واللهجة اليمنية.
class AlYousifiAiEngine {
  static const _cacheKey = '__alyousifi_ai_cache_v1';

  // ---- تطبيع النصوص العربية واللهجة اليمنية ----
  static String normalizeArabic(String input) {
    var s = input.trim();
    // إزالة التشكيل والتطويل
    s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');
    // توحيد الألف والهمزات والتاء المربوطة والألف المقصورة
    s = s
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي');
    // تحويل الأرقام الهندية والفواصل العربية
    const arNums = '٠١٢٣٤٥٦٧٨٩';
    for (var i = 0; i < 10; i++) {
      s = s.replaceAll(arNums[i], '$i');
    }
    s = s.replaceAll('٫', '.').replaceAll('،', ',');
    return s.toLowerCase();
  }

  static double? extractFirstNumber(String input) {
    final norm = normalizeArabic(input).replaceAll(',', '');
    final m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(norm);
    if (m == null) return null;
    return double.tryParse(m.group(1)!);
  }

  static String _fmt(num n) => money(n);

  // ---- حفظ وقراءة الذاكرة المحلية المؤقتة للذكاء الاصطناعي ----
  static Future<void> saveCache({
    required String userId,
    required double conversionRate,
    double? northSar,
    double? southSar,
    List<Package>? packages,
    List<Txn>? recentTxns,
    List<DepositBank>? banks,
    List<DepositBankAccount>? bankAccounts,
    List<ExchangeCompany>? exchangeCompanies,
    List<TransferReceiver>? receivers,
    Map<String, dynamic>? adminSummary,
    bool allowAdminSummary = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final prev = await loadCache(userId: userId, allowAdminSummary: allowAdminSummary);
      final data = <String, dynamic>{
        'user_id': userId,
        'saved_at': DateTime.now().toIso8601String(),
        'conversion_rate': conversionRate > 0 ? conversionRate : prev.conversionRate,
        'north_sar': (northSar != null && northSar > 0) ? northSar : prev.northSar,
        'south_sar': (southSar != null && southSar > 0) ? southSar : prev.southSar,
        'packages': (packages != null && packages.isNotEmpty)
            ? packages.take(120).map((e) => e.toMap()).toList()
            : prev.packages.map((e) => e.toMap()).toList(),
        'recent_txns': (recentTxns != null && recentTxns.isNotEmpty)
            ? recentTxns.take(15).map((e) => e.toMap()).toList()
            : prev.recentTxns.map((e) => e.toMap()).toList(),
        'banks': (banks != null && banks.isNotEmpty)
            ? banks.map((e) => e.toMap()).toList()
            : prev.banks.map((e) => e.toMap()).toList(),
        'bank_accounts': (bankAccounts != null && bankAccounts.isNotEmpty)
            ? bankAccounts.map((e) => e.toMap()).toList()
            : prev.bankAccounts.map((e) => e.toMap()).toList(),
        'exchange_companies':
            (exchangeCompanies != null && exchangeCompanies.isNotEmpty)
                ? exchangeCompanies.map((e) => e.toMap()).toList()
                : prev.exchangeCompanies.map((e) => e.toMap()).toList(),
        'receivers': (receivers != null && receivers.isNotEmpty)
            ? receivers.map((e) => e.toMap()).toList()
            : prev.receivers.map((e) => e.toMap()).toList(),
        if (allowAdminSummary)
          'admin_summary': adminSummary ?? prev.adminSummary,
      };
      await prefs.setString('${_cacheKey}_$userId', jsonEncode(data));
    } catch (_) {
      // تجاهل أي خطأ تخزين غير حرج
    }
  }

  static Future<AiOfflineContext> loadCache({
    required String userId,
    bool allowAdminSummary = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('${_cacheKey}_$userId');
      if (raw == null || raw.isEmpty) return const AiOfflineContext();
      final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      List<T> parseList<T>(String k, T Function(Json) fn) {
        final l = m[k];
        if (l is! List) return const [];
        return l.map((e) => fn(Map<String, dynamic>.from(e as Map))).toList();
      }

      return AiOfflineContext(
        conversionRate: toD(m['conversion_rate']) > 0
            ? toD(m['conversion_rate'])
            : PricingConfig.defaultConversionRate,
        northSar: toD(m['north_sar']) > 0 ? toD(m['north_sar']) : 140,
        southSar: toD(m['south_sar']) > 0 ? toD(m['south_sar']) : 414.4,
        packages: parseList('packages', Package.fromMap),
        recentTxns: parseList('recent_txns', Txn.fromMap),
        banks: parseList('banks', DepositBank.fromMap),
        bankAccounts: parseList('bank_accounts', DepositBankAccount.fromMap),
        exchangeCompanies:
            parseList('exchange_companies', ExchangeCompany.fromMap),
        receivers: parseList('receivers', TransferReceiver.fromMap),
        adminSummary: allowAdminSummary && m['admin_summary'] is Map
            ? Map<String, dynamic>.from(m['admin_summary'] as Map)
            : null,
      );
    } catch (_) {
      return const AiOfflineContext();
    }
  }

  // ---- القيم المدرّبة الافتراضية لقنوات التغذية إذا لم يتوفر كاش بعد ----
  static List<Map<String, String>> _trainedBankChannels(AiOfflineContext ctx) {
    if (ctx.bankAccounts.isNotEmpty) {
      final bankNames = <String, String>{
        for (final b in ctx.banks) b.id: b.name,
      };
      return [
        for (final a in ctx.bankAccounts.where((e) => e.active).take(6))
          {
            'label': '${bankNames[a.bankId] ?? 'بنك'} (${a.currencyLabel})',
            'number': a.accountNumber,
            'owner': a.accountName,
          },
      ];
    }
    return const [
      {
        'label': 'بنك الكريمي (ريال يمني - قديم/شمال)',
        'number': '1590343',
        'owner': 'أحمد رمزي رشاد أحمد طربوش',
      },
      {
        'label': 'بنك الكريمي (ريال جديد - جنوب)',
        'number': '1590343',
        'owner': 'أحمد رمزي رشاد أحمد طربوش',
      },
    ];
  }

  static List<Map<String, String>> _trainedReceivers(AiOfflineContext ctx) {
    if (ctx.receivers.isNotEmpty) {
      return [
        for (final r in ctx.receivers.where((e) => e.active).take(3))
          {
            'name': r.fullName,
            'phone': r.phoneAlt.isNotEmpty ? '${r.phone} / ${r.phoneAlt}' : r.phone,
            'copy': '${r.fullName} - ${r.phone}',
          },
      ];
    }
    return const [
      {
        'name': 'أحمد رمزي رشاد أحمد طربوش',
        'phone': '733957912 / 715332877',
        'copy': 'أحمد رمزي رشاد أحمد طربوش - 733957912',
      },
    ];
  }

  /// توليد رد ذكي متكامل يعمل 100% محلياً بدون إنترنت
  static Map<String, dynamic> answer(
    String question, {
    AiOfflineContext ctx = const AiOfflineContext(),
    bool isOfflineFallback = true,
  }) {
    final qRaw = question.trim();
    final q = normalizeArabic(qRaw);
    final u = ctx.user;
    final isSouth = u?.isSouth == true;
    final currShort = u?.currencyShort ?? 'ريال قديم';
    final regLabel = u?.regionLabel ?? 'صنعاء (الشمال)';
    final isAdminOrReports =
        u != null && (u.isAdmin || u.adminCan(AdminPerms.reports));
    final rate = ctx.conversionRate > 0
        ? ctx.conversionRate
        : PricingConfig.defaultConversionRate;
    final pricing = PricingConfig(
      northSar: ctx.northSar > 0 ? ctx.northSar : 140,
      southSar: ctx.southSar > 0 ? ctx.southSar : 414.4,
      southRatio: rate,
      conversionRate: rate,
    );

    final cards = <Map<String, dynamic>>[];
    final copyItems = <Map<String, String>>[];
    final suggestions = <String>[
      if (u != null) 'كم رصيدي الحالي؟',
      'احسب تحويل 1000 قديم إلى جديد',
      'أسعار سبأفون وYOO',
      'طرق التغذية البنكية والحوالات',
      'شروط تسديد يمن موبايل',
      if (isAdminOrReports) 'كم كلفنا في صنعاء كاش وكم استفدنا اليوم؟',
    ];

    bool hasAny(List<String> keys) => keys.any((k) => q.contains(normalizeArabic(k)));
    final numVal = extractFirstNumber(qRaw);

    String reply;

    // 1) التحية والترحيب والتعريف بالمساعد
    if (q.isEmpty ||
        hasAny(['السلام عليكم', 'مرحبا', 'اهلا', 'هلا', 'صباح الخير', 'مساء الخير', 'من انت', 'عرفني عليك', 'ايش تسوي'])) {
      final balStr = u != null ? '${_fmt(u.balance)} $currShort' : 'يرجى تسجيل الدخول';
      reply =
          'أهلاً وسهلاً${u != null ? ' بك يا ${u.name}' : ''} في «اليوسفي AI» المساعد الذكي المدمج في التطبيق.\n'
          'أنا مدرَّب على العمل حتى لو انقطع الإنترنت للرد الفوري على:\n'
          '• حسابات التحويل (المعامل الحالي: 1 قديم = $rate جديد)\n'
          '• قواعد وأسعار سبأفون وYOO ويمن موبايل والبوابات\n'
          '• قنوات التغذية اليدوية (البنوك ومستلم الحوالة) مع النسخ بضغطة زر\n'
          '• استعراض رصيدك وآخر عملياتك المحفوظة${isAdminOrReports ? '\n• تقارير الإدارة: تكلفة صنعاء كاش vs البيع vs صافي الربح' : ''}';
      if (u != null) {
        cards.addAll([
          {'title': 'رصيدك المحفوظ', 'value': balStr, 'tone': 'success'},
          {'title': 'نوع الحساب والعملة', 'value': '$regLabel • $currShort', 'tone': 'info'},
          {'title': 'معامل التحويل', 'value': '1 قديم = $rate جديد', 'tone': 'warning'},
        ]);
      }
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 2) الشكر
    if (hasAny(['شكرا', 'مشكور', 'يعطيك العافيه', 'تسلم', 'بارك الله'])) {
      reply = 'العفو يا ${u?.name ?? 'صديقي'}، أنا في خدمتك دائماً داخل تطبيق اليوسفي نت سواء بالاتصال المباشر أو عند انقطاع الإنترنت.';
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 3) انقطاع الإنترنت / الوضع المحلي
    if (hasAny(['انقطع', 'ضاع الانترنت', 'بدون نت', 'اوفلاين', 'مقطوع', 'مافي نت', 'ما في نت', 'لا يوجد انترنت'])) {
      reply =
          'لا تقلق! عند ضياع أو انقطاع الإنترنت يعمل «اليوسفي AI» تلقائياً بالوضع المحلي المدرَّب داخل التطبيق:\n'
          '• متاح بدون نت: حاسبة التحويل ($rate)، أسعار وقواعد سبأفون وYOO ويمن موبايل، عرض الحسابات البنكية ومستلمي الحوالات، وعرض آخر رصيد وعمليات مخزنة لك.\n'
          '• يحتاج إنترنت: تنفيذ عمليات التسديد المباشر عبر صنعاء كاش، إرسال طلب تغذية جديد، ومزامنة الرصيد اللحظي.';
      cards.addAll([
        {'title': 'حالة الذكاء الاصطناعي', 'value': 'شغّال 100% بدون نت', 'tone': 'success'},
        {'title': 'معامل الصرف المحفوظ', 'value': '1 قديم = $rate جديد', 'tone': 'info'},
      ]);
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 4) تحليل الإدارة: كم كلف في صنعاء كاش، بكم بعناه، كم استفدنا
    if (hasAny(['تكلف', 'كلف', 'صنعاء كاش', 'بعنا', 'بعناه', 'استفدنا', 'ربح', 'ارباح', 'اقفال', 'هامش', 'تقرير'])) {
      if (!isAdminOrReports) {
        reply = 'تفاصيل تكلفة صنعاء كاش والمبيعات وصافي الربح مخصصة لحسابات الإدارة وصلاحية التقارير فقط.';
        cards.add({'title': 'الصلاحية', 'value': 'للإدارة والتقارير فقط', 'tone': 'warning'});
        return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
      }
      final sum = ctx.adminSummary;
      if (sum != null && sum.isNotEmpty) {
        final scCost = toD(sum['total_sanaacash_cost'] ?? sum['total_cost']);
        final sales = toD(sum['total_sales']);
        final net = toD(sum['net_profit']);
        final margin = toD(sum['profit_margin_pct']);
        final okCount = toI(sum['success_count']);
        final pendCount = toI(sum['pending_count']);
        cards.addAll([
          {'title': 'كلف في صنعاء كاش', 'value': '${_fmt(scCost)} ريال', 'tone': 'warning'},
          {'title': 'بكم بعناه', 'value': '${_fmt(sales)} ريال', 'subtitle': '$okCount عملية ناجحة', 'tone': 'info'},
          {'title': 'كم استفدنا (صافي)', 'value': '${_fmt(net)} ريال', 'subtitle': 'هامش ${margin.toStringAsFixed(1)}%', 'tone': net >= 0 ? 'success' : 'danger'},
          {'title': 'عمليات معلقة', 'value': '$pendCount', 'tone': 'warning'},
        ]);
        reply =
            '📊 ملخص التكلفة والمبيعات والأرباح (${isOfflineFallback ? 'من آخر مزامنة محفوظة' : 'مباشر'}):\n'
            '• كلف في صنعاء كاش: ${_fmt(scCost)} ريال\n'
            '• بكم بعناه للعملاء: ${_fmt(sales)} ريال ($okCount عملية ناجحة)\n'
            '• كم استفدنا (صافي الربح): ${_fmt(net)} ريال (هامش ${margin.toStringAsFixed(1)}%)\n'
            '• عمليات معلقة: $pendCount\n'
            'ولرؤية ربح كل عملية بالتفصيل ادخل: لوحة الإدارة ← المحاسبة والإقفال ← تبويب «ربح كل عملية».';
      } else {
        final salesTxns = ctx.recentTxns
            .where((t) => !t.isCredit && t.status == TxnStatus.success)
            .toList();
        if (salesTxns.isNotEmpty) {
          final totCost = salesTxns.fold<double>(
              0, (p, t) => p + (t.sanaacashCost > 0 ? t.sanaacashCost : t.costAmount));
          final totSales = salesTxns.fold<double>(0, (p, t) => p + t.charged);
          final totNet = salesTxns.fold<double>(0, (p, t) => p + (t.sanaacashCost > 0 ? (t.charged - t.sanaacashCost - t.bankFee) : t.netProfit));
          cards.addAll([
            {'title': 'كلف في صنعاء كاش', 'value': '${_fmt(totCost)} ريال', 'tone': 'warning'},
            {'title': 'بكم بعناه', 'value': '${_fmt(totSales)} ريال', 'tone': 'info'},
            {'title': 'كم استفدنا', 'value': '${_fmt(totNet)} ريال', 'tone': totNet >= 0 ? 'success' : 'danger'},
          ]);
          reply =
              'ملخص العمليات المحفوظة محلياً (${salesTxns.length} عملية):\n'
              '• كلف في صنعاء كاش: ${_fmt(totCost)} ريال\n'
              '• بكم بعناه: ${_fmt(totSales)} ريال\n'
              '• كم استفدنا (صافي): ${_fmt(totNet)} ريال';
        } else {
          reply =
              'أنت غير متصل حالياً ولا توجد مزامنة تقارير مالية محفوظة بعد.\n'
              'بمجرد توفر اتصال بالإنترنت، يتم حفظ ملخص «تكلفة صنعاء كاش / المبيعات / صافي الربح» تلقائياً للرجوع إليه حتى بدون نت.';
        }
      }
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 5) الرصيد والحساب وتقييد العملة
    if (hasAny(['رصيد', 'كم معي', 'حسابي', 'رقمي', 'عملت', 'العمله', 'تغيير العمله', 'اغير العمله', 'تعديل العمله', 'نوع الحساب'])) {
      if (u == null) {
        reply = 'يرجى تسجيل الدخول لعرض بيانات رصيدك ونوع حسابك. ملاحظة: نوع العملة (شمال قديم / جنوب جديد) يُحدَّد من المدير فقط ولا يستطيع صاحب الحساب تغييره.';
        return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
      }
      cards.addAll([
        {'title': 'الرصيد', 'value': '${_fmt(u.balance)} $currShort', 'subtitle': isOfflineFallback ? 'آخر رصيد مزامن' : 'محدث', 'tone': 'success'},
        {'title': 'رقم الحساب', 'value': '${u.accountNumber}', 'tone': 'info'},
        {'title': 'العملة والمنطقة', 'value': '$regLabel • $currShort', 'subtitle': 'مقفل للمدير فقط', 'tone': 'warning'},
      ]);
      reply =
          'بيانات حسابك يا ${u.name}:\n'
          '• رقم الحساب: ${u.accountNumber}\n'
          '• الرصيد: ${_fmt(u.balance)} $currShort${isOfflineFallback ? ' (آخر مزامنة محفوظة)' : ''}\n'
          '• نوع الحساب: $regLabel ($currShort)\n'
          '• نسبة العمولة: ${u.commissionRate}%\n'
          'تنبيه: نوع الحساب والعملة مقيدان من قاعدة البيانات؛ لا يمكن لصاحب الحساب أو الموظف تغيير عملته إلا عبر المدير فقط.';
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 6) آخر العمليات
    if (hasAny(['عملياتي', 'اخر عملي', 'سجل', 'حوالاتي', 'فحص العمليه', 'تاريخ العمليات'])) {
      if (ctx.recentTxns.isEmpty) {
        reply = isOfflineFallback
            ? 'لا توجد عمليات محفوظة في الذاكرة المحلية حالياً. افتح سجل العمليات عند توفر الإنترنت لمزامنتها تلقائياً.'
            : 'لا توجد عمليات مسجلة في حسابك حتى الآن.';
      } else {
        final top = ctx.recentTxns.take(5).toList();
        final lines = ['آخر ${top.length} عمليات محفوظة لك:'];
        for (final t in top) {
          final stAr = t.status == TxnStatus.success
              ? 'ناجحة'
              : (t.status == TxnStatus.pending ? 'معلقة' : 'مرفوضة');
          lines.add('• ${t.title} (${t.target.isEmpty ? '-' : t.target}) — ${_fmt(t.charged)} $currShort [$stAr]');
        }
        reply = lines.join('\n');
        cards.add({
          'title': 'آخر عملية محفوظة',
          'value': top.first.title,
          'subtitle': '${top.first.target} • ${_fmt(top.first.charged)} $currShort',
          'tone': 'info',
        });
      }
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 7) العمليات المعلقة أو الفاشلة والاسترجاع التلقائي
    if (hasAny(['معلق', 'مرفوض', 'فشل', 'ما وصل', 'تاخر', 'تأخر', 'استرجاع', 'خصم بدون'])) {
      reply =
          'آلية متابعة العمليات المعلقة أو الملغاة:\n'
          '1. افتح «العمليات» ثم اضغط على العملية المعلقة.\n'
          '2. اضغط زر «فحص وتحديث حالة العملية من المزود (SanaaCash)».\n'
          '3. إذا رفضتها بوابة صنعاء كاش أو أُلغيت، يُرجَع المبلغ المخصوم إلى رصيدك تلقائياً بالكامل مع إشعار فوري.';
      cards.add({'title': 'الاسترجاع التلقائي', 'value': 'فوري عند تأكيد الفشل', 'tone': 'success'});
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 8) الدخول وكلمة المرور وعنوان السيرفر
    if (hasAny(['دخول', 'كلمه السر', 'كلمه المرور', 'ضعيف', 'نسيت', 'العنوان', 'سيرفر', 'رابط السيرفر'])) {
      reply =
          'إرشادات الدخول وأمان الحساب:\n'
          '• تغيير العنوان: من شاشة تسجيل الدخول اضغط النقاط الثلاث (⋮) في الأعلى ثم «تغيير العنوان» (مثلاً عنوان البوابة الرسمي) وأعد المحاولة.\n'
          '• نسيت كلمة المرور: استخدم «نسيت كلمة المرور» في شاشة الدخول ليصِل طلبك للمدير لإعادة تعيينها فوراً.\n'
          '• تنبيه: كلمة المرور الأقل من 6 أحرف تُرفَض من نظام الأمان، وبإمكان المدير تحديثها لأي حساب.';
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 9) قنوات التغذية اليدوية (بنوك، كريمي، حوالات، مستلم، صرافة)
    if (hasAny(['تغذيه', 'غذي', 'ايداع', 'بنك', 'كريمي', 'حواله', 'حوالات', 'صرافه', 'مستلم', 'طربوش', 'سند', 'ايصال'])) {
      final banks = _trainedBankChannels(ctx);
      final recvs = _trainedReceivers(ctx);
      final lines = ['طرق التغذية المتاحة حالياً في التطبيق (حوالة مالية أو إيداع بنكي مع إرفاق صورة السند/الإيصال):'];
      if (banks.isNotEmpty) {
        lines.add('\n🏦 الحسابات البنكية المعتمدة:');
        for (final b in banks) {
          lines.add('• ${b['label']}: ${b['number']} — باسم: ${b['owner']}');
          copyItems.add({'label': b['label']!, 'value': b['number']!});
        }
      }
      if (recvs.isNotEmpty) {
        lines.add('\n💸 بيانات مستلم الحوالات:');
        for (final r in recvs) {
          lines.add('• ${r['name']} — هاتف: ${r['phone']}');
          copyItems.add({'label': 'مستلم الحوالة: ${r['name']}', 'value': r['copy']!});
        }
      }
      if (ctx.exchangeCompanies.isNotEmpty) {
        lines.add('\n🏢 شركات الصرافة: ${ctx.exchangeCompanies.where((e) => e.active).map((e) => e.name).join('، ')}');
      }
      lines.add('\nملاحظة: بعد التحويل افتح «غذي حسابك» وارفع صورة الإيصال ليتم اعتماده من الإدارة.');
      reply = lines.join('\n');
      cards.addAll([
        {'title': 'أنواع التغذية', 'value': 'إيداع بنكي / حوالة مالية', 'tone': 'info'},
        {'title': 'الإيصال', 'value': 'صورة السند مطلوبة للاعتماد', 'tone': 'warning'},
      ]);
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 10) سبأفون وYOO (1 سبأفون = 10 YOO) والباقات الموحدة
    if (hasAny(['سبافون', 'سبأفون', 'yoo', 'ييو', 'وحدات يو', 'موحد', 'موحده']) &&
        !hasAny(['باقه', 'باقات'])) {
      final n = numVal ?? 1;
      final sabaOld = PricingConfig.sabafonUnitBaseOld * n;
      final sabaNew = pricing.oldToNew(sabaOld);
      final youOld = PricingConfig.youUnitBaseOld * n;
      final youNew = pricing.oldToNew(youOld);
      cards.addAll([
        {'title': 'معادلة التسعير', 'value': '1 سبأفون = 10 YOO', 'tone': 'info'},
        {'title': '${_fmt(n)} وحدة سبأفون', 'value': '${_fmt(sabaOld)} قديم', 'subtitle': '${_fmt(sabaNew)} جديد', 'tone': 'success'},
        {'title': 'باقات YOO الموحدة', 'value': 'للأرقام الجنوبية فقط', 'tone': 'warning'},
      ]);
      reply =
          'نظام التسعير المعتمد لسبأفون وYOO:\n'
          '• 1 سبأفون = 10 YOO (وحدة سبأفون = 12.10 قديم | وحدة YOO = 1.21 قديم).\n'
          '• ${_fmt(n)} وحدة سبأفون = ${_fmt(sabaOld)} ريال قديم (${_fmt(sabaNew)} ريال جديد).\n'
          '• ${_fmt(n)} وحدة YOO = ${_fmt(youOld)} ريال قديم (${_fmt(youNew)} ريال جديد).\n'
          '• هام: الباقات والأسعار الموحدة في YOO تظهر وتعمل للأرقام الجنوبية فقط، وتُمنَع تلقائياً من السيرفر والتطبيق للأرقام الشمالية.';
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 11) يمن موبايل وقواعد المنطقة والبوابات
    if (hasAny(['يمن موبايل', 'موبايل', 'سلفه', 'بوابه', 'بوابات', 'تضاعف', 'مزدوج', 'شرط', 'شروط'])) {
      reply =
          'قواعد يمن موبايل والبوابات المعتمدة في التطبيق:\n'
          '• سعر يمن موبايل متطابق في الشمال والجنوب ولا يتضاعف للحساب الشمالي (القديم).\n'
          '• رقم يمن موبايل شمالي: ممنوع تسديده عبر بوابة الجنوب (تظهر رسالة: «${SmartGatewayRouter.yemenMobileNorthBlockedMsg}»)، ويُسدَّد عبر بوابة الشمال.\n'
          '• صاحب الحساب الجنوبي (ريال جديد) إذا سدد رقماً عبر البوابة الشمالية يُحتسَب له بالمعامل المعتمد (1 قديم = $rate جديد) مرة واحدة فقط دون تكرار التحويل.';
      cards.addAll([
        {'title': 'سعر يمن موبايل', 'value': 'موحد شمالاً وجنوباً', 'tone': 'success'},
        {'title': 'تحويل بوابة الشمال للجنوب', 'value': '1 قديم = $rate جديد', 'tone': 'info'},
      ]);
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 12) خدمات التطبيق الأخرى (واي فاي، ألعاب، برامج، دفتر، تحويل، عملاء)
    if (hasAny(['واي فاي', 'wifi', 'كروت', 'كرت شبكه', 'العاب', 'ببجي', 'فري فاير', 'برامج', 'تيكتوك', 'دفتر', 'تحويل لحساب', 'عملاء', 'نقاط'])) {
      reply =
          'دليل الخدمات الإضافية في تطبيق اليوسفي نت:\n'
          '• كبينة WIFI: شراء كروت الشبكات المحلية أو ربط كبينة صنعاء كاش للشبكات.\n'
          '• معرض الألعاب والبرامج: شحن فوري (ببجي، تيكتوك وغيرها) عبر أكواد الفئات أو طلبات يدوية للمراجعة.\n'
          '• التحويل لحساب: تحويل رصيد فوري بين حسابات اليوسفي نت برقم الحساب.\n'
          '• الدفتر المحاسبي: تسجيل ومتابعة ديون عملائك ودفعاتهم محلياً وسحابياً.';
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 13) البحث عن الباقات في الكاش/القاعدة
    if (hasAny(['باقه', 'باقات', 'مزايا', 'فورجي', '4g', 'ثابت', 'عدن نت', 'ادسل', 'adsl', 'نت'])) {
      final stopWords = {'كم', 'بكم', 'سعر', 'اسعار', 'باقه', 'باقات', 'اريد', 'عرض', 'عروض'};
      final tokens = q.split(RegExp(r'\s+')).where((t) => t.length >= 2 && !stopWords.contains(t)).toList();
      final matches = ctx.packages.where((p) {
        if (!p.active) return false;
        if (!isSouth && pricing.isYouSouthUnified(p)) return false;
        if (tokens.isEmpty) return true;
        final hay = normalizeArabic('${p.name} ${p.providerId} ${p.category}');
        return tokens.any(hay.contains);
      }).take(6).toList();

      if (matches.isNotEmpty) {
        final lines = ['نتائج الباقات المحفوظة (${isSouth ? 'بسعر الريال الجديد' : 'بسعر الريال القديم'}):'];
        for (final p in matches) {
          final pr = pricing.priceFor(
            pkg: p,
            providerId: p.providerId,
            northGateway: !isSouth,
            userCurrency: isSouth ? 'new_yer' : 'old_yer',
          );
          lines.add('• ${p.name} (${p.providerId}): ${_fmt(pr)} $currShort${p.validityInfo.isNotEmpty ? ' • ${p.validityInfo}' : ''}');
        }
        reply = lines.join('\n');
        cards.add({'title': 'باقات مطابقة', 'value': '${matches.length} باقات', 'tone': 'info'});
      } else {
        reply =
            'لم أجد باقة مطابقة في الذاكرة المحلية الحالية. '
            'تتوزع الباقات في التطبيق على: يمن موبايل (الريال القديم 1:1)، سبأفون (1:10 YOO)، YOO (الباقات الموحدة للأرقام الجنوبية فقط)، يمن 4G، عدن نت، والهاتف الثابت/ADSL.';
      }
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 14) حاسبة تحويل العملة (قديم <-> جديد) وأي سؤال رقمي
    if (hasAny(['حول', 'تحويل', 'قديم', 'جديد', 'صرف', 'سعودي', 'معامل']) || numVal != null) {
      final n = numVal ?? 1000;
      final oldToNew = pricing.oldToNew(n);
      final newToOld = pricing.newToOld(n);
      cards.addAll([
        {'title': '${_fmt(n)} قديم → جديد', 'value': '${_fmt(oldToNew)} ريال جديد', 'tone': 'success'},
        {'title': '${_fmt(n)} جديد → قديم', 'value': '${_fmt(newToOld)} ريال قديم', 'tone': 'info'},
      ]);
      reply =
          'حاسبة التحويل الفورية (المعامل المعتمد حالياً: 1 قديم = $rate جديد):\n'
          '• ${_fmt(n)} ريال قديم × $rate = ${_fmt(oldToNew)} ريال جديد\n'
          '• ${_fmt(n)} ريال جديد ÷ $rate = ${_fmt(newToOld)} ريال قديم\n'
          '• سعر السعودي المرجعي: الشمال ${_fmt(pricing.northSar)} قديم | الجنوب ${_fmt(pricing.southSar)} جديد';
      return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
    }

    // 15) الرد الذكي الشامل لأي سؤال غير متوقع
    reply =
        'أهلاً ${u?.name ?? ''}، لم أفهم الكلمة المفتاحية بدقة لأن سؤالك مختصر، لكن يمكنني مساعدتك فوراً حتى بدون إنترنت إذا اخترت أحد المواضيع التالية:\n'
        '• اكتب مبلغاً (مثل: 5000) لحساب تحويل الريال القديم ⇄ الجديد بالمعامل ($rate)\n'
        '• اسأل عن: «رصيدي»، «طرق التغذية»، «أسعار سبأفون وYOO»، «شروط يمن موبايل»${isAdminOrReports ? '، أو «كم كلفنا في صنعاء كاش وكم استفدنا اليوم»' : ''}.';
    if (u != null) {
      cards.addAll([
        {'title': 'رصيدك المحفوظ', 'value': '${_fmt(u.balance)} $currShort', 'tone': 'success'},
        {'title': 'معامل الصرف', 'value': '$rate', 'tone': 'info'},
      ]);
    }
    return _out(reply, cards, copyItems, suggestions, isOfflineFallback);
  }

  static Map<String, dynamic> _out(
    String reply,
    List<Map<String, dynamic>> cards,
    List<Map<String, String>> copyItems,
    List<String> suggestions,
    bool offline,
  ) =>
      {
        'reply': reply,
        'cards': cards,
        'copy_items': copyItems,
        'suggestions': suggestions,
        'used_llm': false,
        'offline': offline,
      };
}
