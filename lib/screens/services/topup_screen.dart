import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/pricing.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../services/prefs.dart';
import '../../widgets/common.dart';
import '../../widgets/order_confirm.dart';

/// كبينة السداد (مطابقة للتطبيق المرجعي في مجلد "التعديل"):
/// ترويسة ملونة بلون الشركة + بطاقة رقم الهاتف + بوابة الشمال
/// + تبويبات (رصيد | فوري | باقات | جملة | فوترة) + فلاتر (شمال | جنوب | دفع مسبق | فوترة)
/// + أقسام باقات قابلة للطي + بطاقات باقات كبيرة ملونة + نافذة تأكيد الطلب.
class TopupScreen extends StatefulWidget {
  final String? initialProviderId;
  const TopupScreen({super.key, this.initialProviderId});

  @override
  State<TopupScreen> createState() => _TopupScreenState();
}

class _TopupScreenState extends State<TopupScreen> {
  static const _balancePaymentNumber = '77123456';

  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController();
  String? _selectedProviderId;
  bool _northGateway = true;
  String _numberRegion = 'north'; // north | south (موقع الرقم)
  String? _syncedAccountRegion;
  String _lineType = 'prepaid'; // prepaid | postpaid
  String _simFilter = 'all'; // all | sim | prog | 4g
  bool _solfa = false;
  String _offerMethod = 'New';
  String _yem4gType = '2';
  int _tab = 2; // 0 رصيد | 1 فوري | 2 باقات | 3 جملة | 4 فوترة
  Json? _queryResult;
  String? _queryTitle;
  final Set<String> _openCats = {};
  List<TelecomProvider> _lastProviders = const [];
  PricingConfig _pricing = const PricingConfig();

  @override
  void initState() {
    super.initState();
    _selectedProviderId = widget.initialProviderId;
    _phoneCtrl.addListener(_onPhoneChanged);
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _qtyCtrl.dispose();
    super.dispose();
  }

  void _onPhoneChanged() {
    final p = normalizePhone(_phoneCtrl.text);
    if (p.length >= 2) {
      for (final prov in _lastProviders) {
        for (final pre in prov.prefixes) {
          if (p.startsWith(pre)) {
            if (_selectedProviderId != prov.id) {
              setState(() {
                _selectedProviderId = prov.id;
                _queryResult = null;
              });
            }
            return;
          }
        }
      }
    }
    setState(() {});
  }

  String get _target => normalizePhone(_phoneCtrl.text);

  bool _checkTarget() {
    if (_target.length < 6) {
      showMsg(context, 'أدخل رقم الهاتف أو رقم المشترك أولاً', error: true);
      return false;
    }
    return true;
  }

  Map<String, dynamic> _options(
      {bool unitMode = false, String accountRegion = 'south'}) {
    final northGw = accountRegion == 'north' ? true : _northGateway;
    return {
      'gateway_region': northGw ? 'north' : 'south',
      'north_gateway': northGw,
      'number_region': _numberRegion,
      'solfa': _solfa ? 'Y' : 'N',
      'method': _offerMethod,
      'line_type': _lineType,
      'yem4g_type': _yem4gType,
      if (unitMode) 'unit_mode': true,
    };
  }

  /// ألوان الشركات المطابقة تماماً لملف CSS في صنعاء كاش
  Color _providerColor(TelecomProvider p) => switch (p.id) {
        'yemen_mobile' => const Color(0xFFB20042),
        'you' => const Color(0xFFF8C600),
        'sabafon' => const Color(0xFF004D99),
        'y' => const Color(0xFF6D35A1),
        'aden_net' => const Color(0xFF00BAC6),
        'yemen_net' => const Color(0xFF302C81),
        'landline' => const Color(0xFFE67E22),
        'yemen_4g' => const Color(0xFF1565C0),
        _ => Color(p.color),
      };

  /// لون البطاقة والخلفيات الفاتحة لكل شركة (--sub-color في صنعاء كاش)
  Color _providerSubColor(TelecomProvider p) => switch (p.id) {
        'yemen_mobile' => const Color(0xFFFEE0BA),
        'you' => const Color(0xFFFBE8BA),
        'sabafon' => const Color(0xFFC7EAFD),
        'y' => const Color(0xFFEDE2FA),
        'aden_net' => const Color(0xFFE0FAFB),
        'yemen_net' => const Color(0xFFC6CCE6),
        'landline' => const Color(0xFFFDEBD0),
        'yemen_4g' => const Color(0xFFD6EAF8),
        _ => Color.lerp(Color(p.color), Colors.white, .84)!,
      };

  bool _isYouUnifiedPkg(String providerId, Package pkg) =>
      providerId == 'you' &&
      (pkg.regionTarget == 'south' ||
          pkg.category.contains('الموحد') ||
          pkg.name.contains('موحد'));

  Color _onColor(Color c) =>
      c.computeLuminance() > .55 ? const Color(0xFF4E2A12) : Colors.white;

  // ---------------------------------------------------------------------------
  // العمليات
  // ---------------------------------------------------------------------------
  Future<void> _runQuery(String queryType, String title,
      {String numVal = ''}) async {
    if (!_checkTarget()) return;
    final u = context.read<AuthService>().user;
    final accReg = u?.region == 'north' ? 'north' : 'south';
    final gwProfile =
        (accReg == 'north' || _northGateway) ? 'north' : 'default';
    final res = await runBusyValue(
      context,
      () => Db.instance.queryTelecom(
        queryType: queryType,
        mobile: _target,
        num: numVal,
        gatewayProfile: gwProfile,
      ),
    );
    if (res != null && mounted) {
      setState(() {
        _queryTitle = '$title ($_target)';
        _queryResult = res;
      });
    }
  }

  Future<void> _confirmAndPay({
    required TelecomProvider prov,
    required AppUser user,
    Package? pkg,
    double amount = 0,
    double baseAmount = 0,
    String itemLabel = '',
    bool unitMode = false,
  }) async {
    if (!_checkTarget()) return;
    final decision = SmartGatewayRouter.resolve(
      accountRegion: user.region,
      providerId: prov.id,
      numberRegion: _numberRegion,
      requestedGatewayRegion: _northGateway ? 'north' : 'south',
      pkg: pkg,
      pricing: _pricing,
    );
    if (!decision.allowed) {
      final canSwitchNorth = user.region == 'south' &&
          prov.id == 'yemen_mobile' &&
          decision.gatewayRegion == 'south' &&
          _numberRegion == 'north';
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: const Row(children: [
            Icon(Icons.block, color: AppColors.danger),
            SizedBox(width: 8),
            Expanded(child: Text('تنبيه البوابة')),
          ]),
          content: Text(decision.blockReason ?? 'العملية غير مسموحة'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('إغلاق'),
            ),
            if (canSwitchNorth)
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(c);
                  setState(() => _northGateway = true);
                },
                icon: const Icon(Icons.swap_horiz),
                label: const Text('استخدام بوابة الشمال'),
              ),
          ],
        ),
      );
      return;
    }

    final isUnified = pkg != null && _pricing.isYouSouthUnified(pkg, prov.id);
    final total = pkg != null
        ? _pricing.packagePriceFor(
            pkg,
            accountRegion: decision.accountRegion,
            gatewayRegion: decision.gatewayRegion,
          )
        : _pricing.customAmountFor(
            amount: baseAmount,
            providerId: prov.id,
            northGateway: decision.isNorthGateway,
            userCurrency: user.currency,
            unitMode: unitMode,
          );
    final base = unitMode && prov.id == 'sabafon'
        ? _pricing.customAmountFor(
            amount: baseAmount,
            providerId: prov.id,
            northGateway: true,
            userCurrency: 'old_yer',
            unitMode: true,
          )
        : (isUnified ? total : (pkg?.price ?? baseAmount));

    final action = await showOrderConfirm(
      context,
      service: prov.name,
      item: pkg?.name ?? itemLabel,
      phone: _target,
      baseAmount: base,
      ratePercent: decision.appliesConversion ? decision.effectiveRate : 0.0,
      total: total,
      currencyLabel: user.isNewCurrency ? 'ريال جديد' : 'ريال قديم',
      gatewayLabel:
          decision.gatewayRegion == 'south' ? 'بوابة الجنوب' : 'بوابة الشمال',
      conversionRate:
          decision.appliesConversion ? decision.effectiveRate : 1.0,
      color: _providerColor(prov),
    );
    if (action == null || !mounted) return;

    final res = await runBusyValue(
      context,
      () => Db.instance.buyPackage(
        providerId: prov.id,
        packageId: pkg?.id,
        target: _target,
        amount: pkg == null ? baseAmount : 0,
        options: _options(unitMode: unitMode, accountRegion: user.region),
      ),
    );
    if (res == null || !mounted) return;
    _amountCtrl.clear();
    _qtyCtrl.clear();
    final pending = '${res['status']}' == 'pending';
    final title = pkg != null ? '${prov.name} - ${pkg.name}' : itemLabel;
    final charged = toD(res['charged'] ?? total);
    final receipt =
        'اليوسفي نت ✅\n$title\nالرقم: $_target\nالمبلغ: ${money(charged)}\nالحالة: ${pending ? 'قيد التنفيذ' : 'تم التسديد بنجاح'}${'${res['trans_id'] ?? ''}'.isNotEmpty ? '\nالمرجع: ${res['trans_id']}' : ''}';
    if (action == OrderAction.sms) {
      await shareViaSms(context, phone: _target, message: receipt);
    } else if (action == OrderAction.whatsapp) {
      await openWhatsApp(context, phone: _target, message: receipt);
    }
    if (!mounted) return;
    _showReceipt(
      title: title,
      amount: charged,
      txnId: '${res['txn_id'] ?? ''}',
      transId: '${res['trans_id'] ?? ''}',
      pending: pending,
      message: '${res['message'] ?? ''}',
    );
  }

  void _showReceipt({
    required String title,
    required double amount,
    required String txnId,
    String transId = '',
    bool pending = false,
    String message = '',
  }) {
    final color = pending ? AppColors.accent : AppColors.success;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Row(
          children: [
            Icon(pending ? Icons.hourglass_top : Icons.check_circle,
                color: color, size: 30),
            const SizedBox(width: 8),
            Expanded(
                child: Text(
                    pending ? 'العملية قيد المعالجة' : 'تم التسديد بنجاح')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('الخدمة: $title',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('الرقم المسدد: $_target'),
            Text('المبلغ المخصوم: ${money(amount)}'),
            Text('البوابة: ${_northGateway ? 'الشمال (صنعاء)' : 'الجنوب (عدن)'}'),
            if (transId.isNotEmpty) Text('الرقم المرجعي: $transId'),
            if (txnId.isNotEmpty)
              Text('رقم العملية: $txnId',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            const SizedBox(height: 8),
            Text(
                message.isNotEmpty
                    ? message
                    : (pending
                        ? 'تم إرسال الطلب للمزود وبانتظار التأكيد.'
                        : 'تم التنفيذ تلقائياً وفورياً.'),
                style: TextStyle(color: color, fontSize: 13)),
          ],
        ),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(c), child: const Text('تم')),
        ],
      ),
    );
  }

  void _openPackageSheet(TelecomProvider prov, Package pkg, AppUser user,
      Color color) {
    final isUnified = _isYouUnifiedPkg(prov.id, pkg);
    final price = _pricing.priceFor(
        pkg: pkg,
        providerId: prov.id,
        northGateway: _northGateway,
        userCurrency: user.currency);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(pkg.name,
                                style: TextStyle(
                                    color: color.computeLuminance() > .55
                                        ? const Color(0xFFB0284A)
                                        : color,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 30),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (pkg.description.isNotEmpty)
                            Text(pkg.description,
                                style: const TextStyle(
                                    fontSize: 15, height: 1.5)),
                          if (pkg.ussdCode.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text('كود التفعيل: ${pkg.ussdCode}',
                                  textDirection: TextDirection.ltr,
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                      color: AppColors.info,
                                      fontWeight: FontWeight.w800)),
                            ),
                          if (prov.id == 'yemen_mobile')
                            CheckboxListTile(
                              value: _solfa,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              onChanged: (v) {
                                setState(() => _solfa = v ?? false);
                                setSheet(() {});
                              },
                              title: const Text('تسديد مبلغ السلفة مع الباقة',
                                  style: TextStyle(
                                      color: AppColors.info,
                                      fontWeight: FontWeight.w800)),
                            ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text('سعر الباقة:',
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 28, vertical: 10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.black87),
                                ),
                                child: Text(money(price),
                                    style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w900)),
                              ),
                              const SizedBox(width: 8),
                              Text(user.isNewCurrency ? 'ريال جديد' : 'ريال',
                                  style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${pkg.validityInfo.isNotEmpty ? 'الصلاحية: ${pkg.validityInfo} • ' : ''}البوابة: ${_northGateway ? 'الشمال' : 'الجنوب'} • موقع الرقم: ${isUnified ? 'جنوب (السعر الموحد)' : (_numberRegion == 'south' ? 'جنوب' : 'شمال')}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: isUnified
                                    ? AppColors.danger
                                    : AppColors.muted,
                                fontWeight: isUnified
                                    ? FontWeight.w800
                                    : FontWeight.normal,
                                fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () {
                    Navigator.pop(ctx);
                    _confirmAndPay(prov: prov, user: user, pkg: pkg);
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle,
                            color: AppColors.success, size: 34),
                        Expanded(
                          child: Text('تسديد + تفعيل',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: Color(0xFF1565C0),
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900)),
                        ),
                        SizedBox(width: 34),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // الواجهة
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final u = context.watch<AuthService>().user!;
    final prefs = context.watch<Prefs>();
    if (_syncedAccountRegion != u.region) {
      _syncedAccountRegion = u.region;
      final isNorthAcc = u.region != 'south';
      _northGateway = isNorthAcc;
      _numberRegion = isNorthAcc ? 'north' : 'south';
    }

    return StreamBuilder<List<ExchangeRate>>(
      stream: Db.instance.exchangeRatesStream(),
      builder: (context, rs) {
        if (rs.hasData) _pricing = PricingConfig.fromRates(rs.data!);
        return StreamView<List<TelecomProvider>>(
          stream: Db.instance.providersStream(),
          builder: (context, providers) {
            _lastProviders = providers;
            if (providers.isEmpty) {
              return const Scaffold(
                  body: EmptyView(text: 'لا توجد شركات مضافة'));
            }
            final prov = providers.firstWhere(
              (p) => p.id == _selectedProviderId,
              orElse: () => providers.first,
            );
            _selectedProviderId ??= prov.id;
            final color = _providerColor(prov);
            final onColor = _onColor(color);
            final light = _providerSubColor(prov);

            return Scaffold(
              backgroundColor: const Color(0xFFF0F1F5),
              body: Column(
                children: [
                  _header(u, color, onColor),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        Stack(
                          children: [
                            Container(height: 70, color: color),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 6, 14, 0),
                              child: _phoneCard(prov, u, color, prefs),
                            ),
                          ],
                        ),
                        _providersStrip(providers, prov),
                        _mainTabs(prov, color, onColor, light),
                        const SizedBox(height: 6),
                        if (_queryResult != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 4),
                            child: _QueryResultCard(
                              title: _queryTitle ?? 'نتيجة الاستعلام',
                              number: _target,
                              data: _queryResult!,
                              onClose: () =>
                                  setState(() => _queryResult = null),
                            ),
                          ),
                        _tabBody(prov, u, color, onColor, light),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _header(AppUser u, Color color, Color onColor) {
    Widget circleBtn(IconData icon, VoidCallback onTap) => Material(
          color: Colors.white,
          shape: const CircleBorder(),
          elevation: 4,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(icon,
                    color: color.computeLuminance() > .55
                        ? const Color(0xFFE0A800)
                        : color,
                    size: 22)),
          ),
        );
    return Container(
      color: color,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
          child: Row(
            children: [
              circleBtn(Icons.arrow_back, () => Navigator.maybePop(context)),
              Expanded(
                child: Text(
                  'رصيدي ${money(u.balance)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: onColor,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      shadows: onColor == Colors.white
                          ? const [Shadow(color: Colors.black26, blurRadius: 3)]
                          : null),
                ),
              ),
              circleBtn(Icons.refresh, () => setState(() {})),
            ],
          ),
        ),
      ),
    );
  }

  Widget _phoneCard(
      TelecomProvider prov, AppUser u, Color color, Prefs prefs) {
    final digits = _target.length;
    final isFav = prefs.favPhones.contains(_target);
    final accent =
        color.computeLuminance() > .55 ? const Color(0xFFF2B705) : color;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4))
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              InkWell(
                onTap: () {
                  if (_target.isNotEmpty) prefs.toggleFavPhone(_target);
                },
                child: Icon(isFav ? Icons.favorite : Icons.favorite_border,
                    color: accent, size: 24),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF2F2F4),
                    border: Border(
                        bottom: BorderSide(color: Colors.black54, width: 1.2)),
                  ),
                  child: Row(
                    children: [
                      LetterLogo(
                        text: prov.shortName,
                        color: color,
                        size: 40,
                        providerId: prov.id,
                      ),
                      Container(
                          width: 1.2,
                          height: 38,
                          color: Colors.black26,
                          margin: const EdgeInsets.symmetric(horizontal: 6)),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('رقم الهاتف',
                                style: TextStyle(
                                    color: accent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700)),
                            TextField(
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.w600),
                              decoration: const InputDecoration(
                                isDense: true,
                                filled: false,
                                contentPadding: EdgeInsets.zero,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                hintText: '7xxxxxxxx',
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('$digits',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 13)),
                          Row(
                            children: [
                              const Text('+967',
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                      color: AppColors.muted, fontSize: 14)),
                              const SizedBox(width: 5),
                              InkWell(
                                onTap: () {
                                  _phoneCtrl.clear();
                                  setState(() => _queryResult = null);
                                },
                                child: CircleAvatar(
                                  radius: 11,
                                  backgroundColor: accent,
                                  child: const Icon(Icons.close,
                                      size: 14, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              PopupMenuButton<String>(
                tooltip: 'الأرقام المفضلة',
                icon: Icon(Icons.contact_page, color: accent, size: 26),
                onSelected: (v) => setState(() => _phoneCtrl.text = v),
                itemBuilder: (_) => prefs.favPhones.isEmpty
                    ? [
                        const PopupMenuItem(
                            enabled: false,
                            child: Text('لا توجد أرقام مفضلة بعد'))
                      ]
                    : [
                        for (final ph in prefs.favPhones)
                          PopupMenuItem(value: ph, child: Text(ph)),
                      ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (u.region == 'south')
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(color: Colors.black12, blurRadius: 4)
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _northGateway ? 'بوابة الشمال' : 'بوابة الجنوب',
                        style: const TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                      Switch(
                        value: _northGateway,
                        activeTrackColor: const Color(0xFF34C759),
                        onChanged: (v) => setState(() {
                          _northGateway = v;
                        }),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: AppColors.primary.withValues(alpha: .25)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_outline,
                          size: 16, color: AppColors.primary),
                      SizedBox(width: 5),
                      Text(
                        'بوابة الشمال (حساب شمال)',
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: AppColors.primary),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    u.isNewCurrency
                        ? 'حساب جنوب • ريال جديد'
                        : 'حساب شمال • ريال قديم',
                    style: TextStyle(
                      color:
                          u.isNewCurrency ? Colors.teal.shade700 : AppColors.muted,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                    ),
                  ),
                  if (u.region == 'south' && _northGateway)
                    Text(
                      'تحويل: 1 قديم = ${_pricing.effectiveConversionRate.toStringAsFixed(2)} جديد',
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w800,
                        fontSize: 10.5,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _providersStrip(List<TelecomProvider> providers, TelecomProvider sel) {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 10, 16, 2),
          child: Text(
            'تسديد شبكات الاتصالات اليمنية',
            style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                color: AppColors.text),
          ),
        ),
        SizedBox(
          height: 62,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            children: [
              for (final p in providers)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => setState(() {
                      _selectedProviderId = p.id;
                      _queryResult = null;
                    }),
                    child: Column(
                      children: [
                        LetterLogo(
                          text: p.shortName,
                          color: _providerColor(p),
                          size: 34,
                          selected: p.id == sel.id,
                          providerId: p.id,
                        ),
                        const SizedBox(height: 2),
                        Text(p.shortName,
                            style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: p.id == sel.id
                                    ? FontWeight.w900
                                    : FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<String> _tabLabels(TelecomProvider prov) => [
        'رصيد',
        'فوري',
        'باقات',
        'جملة',
        prov.id == 'yemen_mobile' ? 'ريال' : 'فوترة',
      ];

  Widget _mainTabs(
      TelecomProvider prov, Color color, Color onColor, Color light) {
    final labels = _tabLabels(prov);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: light,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _tab = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: _tab == i ? color : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: _tab == i
                        ? const [
                            BoxShadow(color: Colors.black26, blurRadius: 6)
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(labels[i],
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: _tab == i
                              ? onColor
                              : (color.computeLuminance() > .55
                                  ? const Color(0xFF4E2A12)
                                  : color))),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tabBody(TelecomProvider prov, AppUser u, Color color, Color onColor,
      Color light) {
    switch (_tab) {
      case 0:
        return _balanceTab(prov, u, color, light);
      case 1:
        return _instantTab(prov, u, color, onColor, light);
      case 3:
        return _bulkTab(prov, u, color, light);
      case 4:
        return _postpaidTab(prov, u, color, light);
      default:
        return _packagesTab(prov, u, color, onColor, light);
    }
  }

  // ---------------- تبويب الرصيد ----------------
  Widget _amountField(TextEditingController ctrl, String hint, Color accent,
      {ValueChanged<String>? onChanged}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF3F3F5),
        border: Border(bottom: BorderSide(color: accent, width: 1.6)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          Icon(Icons.monetization_on_outlined, color: accent, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: ctrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (v) {
                setState(() {});
                onChanged?.call(v);
              },
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                labelText: hint,
                labelStyle:
                    const TextStyle(fontSize: 15, color: AppColors.muted),
              ),
            ),
          ),
          InkWell(
            onTap: () => setState(() => ctrl.clear()),
            child: CircleAvatar(
              radius: 11,
              backgroundColor: accent,
              child: const Icon(Icons.close, color: Colors.white, size: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _softButton(String label, Color light, Color text, VoidCallback onTap) {
    return Material(
      color: light,
      borderRadius: BorderRadius.circular(14),
      elevation: 3,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Center(
            child: Text(label,
                style: TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w900, color: text)),
          ),
        ),
      ),
    );
  }

  Color _textOn(Color color) =>
      color.computeLuminance() > .55 ? const Color(0xFF4E2A12) : color;

  Widget _balancePaymentCard(Color accent) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: .35)),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.account_balance_wallet_outlined, color: accent),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('رقم تسديد الرصيد',
                    style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
                SizedBox(height: 3),
                Text(_balancePaymentNumber,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'نسخ رقم التسديد',
            onPressed: () async {
              await Clipboard.setData(
                  const ClipboardData(text: _balancePaymentNumber));
              if (mounted) showMsg(context, 'تم نسخ رقم التسديد');
            },
            icon: Icon(Icons.copy, color: accent),
          ),
        ],
      ),
    );
  }

  String? _queryTypeFor(String pid) => switch (pid) {
        'yemen_mobile' => 'yem_balance',
        'yemen_4g' => 'yem4g_query',
        'yemen_net' || 'landline' => 'post_query',
        'aden_net' => 'adenet_query',
        _ => null,
      };

  Widget _balanceTab(TelecomProvider prov, AppUser u, Color color, Color light) {
    final accent =
        color.computeLuminance() > .55 ? const Color(0xFFF2B705) : color;
    final isSaba = prov.id == 'sabafon';
    final raw = parseNum(_amountCtrl.text);
    final total = _pricing.customAmountFor(
      amount: raw,
      providerId: prov.id,
      northGateway: u.region == 'north' ? true : _northGateway,
      userCurrency: u.currency,
      unitMode: isSaba,
    );
    final net = raw * (1 - 0.1701);
    final qType = _queryTypeFor(prov.id);

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isSaba)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      for (final lt in [
                        ('prepaid', 'دفع مسبق'),
                        ('postpaid', 'فوترة')
                      ])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            label: Text(lt.$2),
                            selected: _lineType == lt.$1,
                            onSelected: (_) =>
                                setState(() => _lineType = lt.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              Text(isSaba ? '*ادخل عدد الوحدات' : '*ادخل المبلغ',
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              _amountField(
                  _amountCtrl, isSaba ? 'عدد الوحدات' : 'المبلغ', accent),
              if (raw > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(arabicNumberWords(raw),
                      style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w700)),
                ),
              const SizedBox(height: 16),
              if (isSaba) ...[
                Text('اجمالي المبلغ: ${money(total)} ${u.isNewCurrency ? 'ريال جديد' : 'ريال قديم'}',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(
                  'معادلة التسعير: 1 وحدة سبأفون = 10 وحدات YOO (${PricingConfig.sabafonUnitBaseOld.toStringAsFixed(2)} قديم'
                  '${u.isNewCurrency ? ' = ${money(_pricing.oldToNew(PricingConfig.sabafonUnitBaseOld))} جديد' : ''})',
                  style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700),
                ),
              ]
              else ...[
                const Text('صافي الرصيد بعد خصم الضريبه',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF555555))),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF3F3F5),
                    border: Border(
                        bottom: BorderSide(color: Colors.black87, width: 1.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.monetization_on_outlined,
                          color: accent, size: 22),
                      const SizedBox(width: 8),
                      Text(raw > 0 ? net.toStringAsFixed(2) : 'صافي المبلغ',
                          style: TextStyle(
                              fontSize: raw > 0 ? 18 : 14.5,
                              color: raw > 0 ? Colors.black : AppColors.muted,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                if (raw > 0 && total != raw)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                        'المبلغ الذي سيخصم من محفظتك: ${money(total)}',
                        style: const TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w800)),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        _balancePaymentCard(accent),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Row(
            children: [
              Expanded(
                child: _softButton('تسديد', light, _textOn(color), () {
                  if (raw <= 0) {
                    showMsg(context, 'أدخل المبلغ أولاً', error: true);
                    return;
                  }
                  _confirmAndPay(
                    prov: prov,
                    user: u,
                    amount: total,
                    baseAmount: raw,
                    itemLabel: isSaba
                        ? '${money(raw)} وحدة'
                        : 'رصيد ${money(raw)}',
                    unitMode: isSaba,
                  );
                }),
              ),
              if (qType != null) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: _softButton('استعلام', light, _textOn(color),
                      () => _runQuery(qType, 'استعلام ${prov.name}',
                          numVal: prov.id == 'aden_net'
                              ? (raw > 0 ? raw.toStringAsFixed(0) : '3000')
                              : '')),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ---------------- تبويب فوري ----------------
  Widget _instantTab(TelecomProvider prov, AppUser u, Color color,
      Color onColor, Color light) {
    final isSaba = prov.id == 'sabafon';
    return StreamView<List<Package>>(
      stream: Db.instance.packagesStream(prov.id),
      builder: (context, all) {
        var items = all.where((p) => p.isInstant).toList();
        if (isSaba) {
          items = items.where((p) {
            final sbay = p.operatorCode.startsWith('sbay');
            return _northGateway ? !sbay : sbay;
          }).toList();
        }
        items.sort((a, b) => a.price.compareTo(b.price));

        return Column(
          children: [
            if (isSaba && u.region == 'south')
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
                child: Row(
                  children: [
                    _filterChip(
                      'بوابة الشمال',
                      _northGateway,
                      color,
                      () => setState(() {
                        _northGateway = true;
                        _numberRegion = 'north';
                      }),
                    ),
                    _filterChip(
                      'بوابة الجنوب',
                      !_northGateway,
                      color,
                      () => setState(() {
                        _northGateway = false;
                        _numberRegion = 'south';
                      }),
                    ),
                  ],
                ),
              ),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: EmptyView(
                    text:
                        'لا توجد فئات شحن فوري لهذه الشركة.\nاستخدم تبويب "رصيد" للمبلغ المفتوح.'),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.all(10),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: .76,
                ),
                itemCount: items.length,
                itemBuilder: (c, i) {
                  final p = items[i];
                  final price = _pricing.priceFor(
                      pkg: p,
                      providerId: prov.id,
                      northGateway: _northGateway,
                      userCurrency: u.currency);
                  final cleanLabel = p.name.replaceFirst('فئة', '').trim();
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _confirmAndPay(prov: prov, user: u, pkg: p),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: color.withValues(alpha: .22), width: 1),
                        boxShadow: const [
                          BoxShadow(color: Colors.black12, blurRadius: 5)
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              children: [
                                Text(p.name.startsWith('فئة') ? 'فئة' : 'باقة',
                                    style: TextStyle(
                                        color: _onColor(color),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800)),
                                FittedBox(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6),
                                    child: Text(
                                        cleanLabel.isNotEmpty
                                            ? cleanLabel
                                            : money(p.price),
                                        style: TextStyle(
                                            color: _onColor(color),
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          Text('السعر',
                              style: TextStyle(
                                  color: _textOn(color),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12)),
                          FittedBox(
                            child: Text(
                                '${money(price)} ${u.isNewCurrency ? 'جديد' : 'ريال'}',
                                style: TextStyle(
                                    color: color.computeLuminance() > .55
                                        ? const Color(0xFFB46900)
                                        : color,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14)),
                          ),
                          const Spacer(),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            decoration: BoxDecoration(
                              color: light,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                                p.validityInfo.isEmpty
                                    ? 'غير محدد'
                                    : p.validityInfo,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: _textOn(color),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  // ---------------- تبويب الباقات ----------------
  Widget _filterChip(String label, bool active, Color color, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: active ? color : Colors.white,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
                color: active ? Colors.white : const Color(0xFFE6E6E6),
                width: 1.5),
            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 3)],
          ),
          alignment: Alignment.center,
          child: FittedBox(
            child: Text(label,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: active
                        ? (color.computeLuminance() > .55
                            ? const Color(0xFF4E2A12)
                            : Colors.white)
                        : (color.computeLuminance() > .55
                            ? const Color(0xFF4E2A12)
                            : color))),
          ),
        ),
      ),
    );
  }

  Widget _packagesTab(TelecomProvider prov, AppUser u, Color color,
      Color onColor, Color light) {
    final isYm = prov.id == 'yemen_mobile';
    return Column(
      children: [
        if (isYm) _ymSummaryCard(color),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
          child: Row(
            children: isYm
                ? [
                    _filterChip('دفع مسبق', _lineType == 'prepaid', color,
                        () => setState(() => _lineType = 'prepaid')),
                    _filterChip('فوترة', _lineType == 'postpaid', color,
                        () => setState(() => _lineType = 'postpaid')),
                    _filterChip('شريحة', _simFilter == 'sim', color,
                        () => setState(() => _simFilter =
                            _simFilter == 'sim' ? 'all' : 'sim')),
                    _filterChip('برمجة', _simFilter == 'prog', color,
                        () => setState(() => _simFilter =
                            _simFilter == 'prog' ? 'all' : 'prog')),
                    _filterChip('4G', _simFilter == '4g', color,
                        () => setState(() =>
                            _simFilter = _simFilter == '4g' ? 'all' : '4g')),
                  ]
                : [
                    _filterChip(
                        'رقم شمال',
                        prov.id == 'sabafon' && u.region == 'south'
                            ? _northGateway
                            : _numberRegion == 'north',
                        color,
                        () => setState(() {
                              _numberRegion = 'north';
                              if (prov.id == 'sabafon') _northGateway = true;
                            })),
                    if (!(prov.id == 'sabafon' && u.region == 'north'))
                      _filterChip(
                          'رقم جنوب',
                          prov.id == 'sabafon' && u.region == 'south'
                              ? !_northGateway
                              : _numberRegion == 'south',
                          color,
                          () => setState(() {
                                _numberRegion = 'south';
                                if (prov.id == 'sabafon') _northGateway = false;
                              })),
                    _filterChip('دفع مسبق', _lineType == 'prepaid', color,
                        () => setState(() => _lineType = 'prepaid')),
                    _filterChip('فوترة', _lineType == 'postpaid', color,
                        () => setState(() => _lineType = 'postpaid')),
                  ],
          ),
        ),
        if (isYm)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              children: [
                const Text('موقع الرقم:',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('شمال'),
                  selected: _numberRegion == 'north',
                  onSelected: (_) => setState(() => _numberRegion = 'north'),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('جنوب'),
                  selected: _numberRegion == 'south',
                  onSelected: (_) => setState(() => _numberRegion = 'south'),
                ),
                const Spacer(),
                ChoiceChip(
                  label: const Text('تجديد'),
                  selected: _offerMethod == 'Renew',
                  onSelected: (v) =>
                      setState(() => _offerMethod = v ? 'Renew' : 'New'),
                ),
              ],
            ),
          ),
        if (prov.id == 'yemen_4g')
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Wrap(
              spacing: 6,
              children: [
                for (final t in [
                  ('2', 'سداد رصيد'),
                  ('1', 'تفعيل باقة'),
                  ('3', 'تغيير باقة')
                ])
                  ChoiceChip(
                    label: Text(t.$2),
                    selected: _yem4gType == t.$1,
                    onSelected: (_) => setState(() => _yem4gType = t.$1),
                  ),
              ],
            ),
          ),
        if (isYm &&
            u.region == 'south' &&
            !_northGateway &&
            _numberRegion == 'north')
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.danger.withValues(alpha: .4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: AppColors.danger, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    SmartGatewayRouter.yemenMobileNorthBlockedMsg,
                    style: TextStyle(
                        color: AppColors.danger,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _northGateway = true),
                  child: const Text('تبديل للشمال'),
                ),
              ],
            ),
          ),
        if (prov.id == 'you' && _numberRegion != 'south')
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.shade700),
            ),
            child: const Row(
              children: [
                Icon(Icons.verified_user_outlined,
                    color: Color(0xFF8D6E00), size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'باقات السعر الموحد الخاصة بـ YOO متاحة لأرقام الجنوب فقط (اختر "رقم جنوب" لعرضها وتنفيذها).',
                    style: TextStyle(
                        color: Color(0xFF5D4037),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        StreamView<List<Package>>(
          stream: Db.instance.packagesStream(prov.id),
          builder: (context, all) {
            var pkgs = all.where((p) => !p.isInstant).toList();
            final effectiveNorthGw =
                u.region == 'north' ? true : _northGateway;
            pkgs = pkgs.where((p) {
              final sbay = p.operatorCode.startsWith('sbay');
              if (prov.id == 'sabafon' && sbay && effectiveNorthGw) {
                return false;
              }
              if (prov.id == 'sabafon' &&
                  !sbay &&
                  !effectiveNorthGw &&
                  all.any((x) => x.operatorCode.startsWith('sbay'))) {
                return false;
              }
              if (prov.id == 'you' &&
                  _pricing.isYouSouthUnified(p, prov.id) &&
                  _numberRegion != 'south') {
                return false;
              }
              if (prov.id != 'you' &&
                  prov.id != 'sabafon' &&
                  p.regionTarget != 'all' &&
                  p.regionTarget != _numberRegion) {
                return false;
              }
              if (p.lineType != 'both' &&
                  p.lineType != _lineType &&
                  !(p.lineType == 'prepaid' && _lineType == 'prepaid')) {
                return false;
              }
              if (isYm &&
                  _simFilter != 'all' &&
                  p.simType != 'all' &&
                  p.simType != _simFilter) {
                return false;
              }
              return true;
            }).toList();
            if (pkgs.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: EmptyView(
                    text: 'لا توجد باقات مطابقة للفلاتر المحددة حالياً'),
              );
            }
            final cats = <String, List<Package>>{};
            for (final p in pkgs) {
              cats.putIfAbsent(p.category, () => []).add(p);
            }
            return Column(
              children: [
                for (final e in cats.entries)
                  _categorySection(prov, u, e.key, e.value, color, light),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _ymSummaryCard(Color color) {
    final d = _queryResult ?? const {};
    final bal = d['balance'] ?? d['remainAmount'];
    final type = d['mobileType'] == null
        ? '-'
        : ('${d['mobileType']}' == '1' ? 'فوترة' : 'دفع مسبق');
    final solfaSt = d['status'] == null
        ? null
        : ('${d['status']}' == '1' ? 'متسلف' : 'غير متسلف');
    Widget head(String t) => Text(t,
        style: TextStyle(
            color: color, fontSize: 17, fontWeight: FontWeight.w900));
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 5)],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                onTap: () =>
                    _runQuery('yem_balance', 'استعلام رصيد يمن موبايل'),
                child: head('رصيد الرقم'),
              ),
              head('نوع الرقم'),
              InkWell(
                onTap: () => _runQuery('yem_solfa', 'فحص السلفة'),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFE0B2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text('فحص السلفة',
                      style: TextStyle(
                          color: Color(0xFFE65100),
                          fontWeight: FontWeight.w900,
                          fontSize: 16)),
                ),
              ),
            ],
          ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(bal == null ? '—' : '$bal',
                  style: const TextStyle(
                      color: Color(0xFF1565C0),
                      fontWeight: FontWeight.w900,
                      fontSize: 17)),
              Text(type,
                  style: const TextStyle(
                      color: Color(0xFF1565C0),
                      fontWeight: FontWeight.w900,
                      fontSize: 17)),
              Row(
                children: [
                  Icon(
                      solfaSt == 'متسلف'
                          ? Icons.sentiment_dissatisfied
                          : Icons.sentiment_satisfied_alt,
                      color: solfaSt == 'متسلف'
                          ? AppColors.danger
                          : AppColors.success),
                  const SizedBox(width: 4),
                  Text(solfaSt ?? '—',
                      style: TextStyle(
                          color: solfaSt == 'متسلف'
                              ? AppColors.danger
                              : AppColors.success,
                          fontWeight: FontWeight.w900)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _categorySection(TelecomProvider prov, AppUser u, String cat,
      List<Package> pkgs, Color color, Color subColor) {
    final open = _openCats.contains('${prov.id}|$cat');
    final onCol = _onColor(color);
    final headBg = open ? color : subColor;
    final headText = open ? onCol : const Color(0xFF0F172A);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: .55), width: 1),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: .06),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() {
              final k = '${prov.id}|$cat';
              open ? _openCats.remove(k) : _openCats.add(k);
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: headBg,
                borderRadius: open
                    ? const BorderRadius.vertical(top: Radius.circular(11))
                    : BorderRadius.circular(11),
                border: open
                    ? null
                    : Border(right: BorderSide(color: color, width: 4)),
              ),
              child: Row(
                children: [
                  LetterLogo(
                    text: prov.shortName,
                    color: color,
                    size: 30,
                    providerId: prov.id,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(cat,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: headText,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w900)),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: open
                          ? Colors.white.withValues(alpha: .22)
                          : color.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('${pkgs.length}',
                        style: TextStyle(
                            color: open ? onCol : _textOn(color),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 4),
                  Icon(open ? Icons.expand_less : Icons.expand_more,
                      color: headText, size: 22),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
              child: Column(
                children: [
                  for (final pkg in pkgs)
                    _packageCard(prov, u, pkg, color, subColor),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// بطاقة الباقة (.offer-card المطابقة لتصميم صنعاء كاش)
  Widget _packageCard(TelecomProvider prov, AppUser u, Package p, Color color,
      Color subColor) {
    final price = _pricing.priceFor(
        pkg: p,
        providerId: prov.id,
        northGateway: _northGateway,
        userCurrency: u.currency);
    final isUnified = _isYouUnifiedPkg(prov.id, p);
    final isNorthTag = !isUnified && prov.id == 'you' && p.regionTarget == 'north';
    final lt = p.lineType == 'both'
        ? 'دفع مسبق + فوترة'
        : (p.lineType == 'postpaid' ? 'فوترة' : 'دفع مسبق');
    final priceColor =
        color.computeLuminance() > .55 ? const Color(0xFFB46900) : color;

    Widget metric(String label, String v) => Expanded(
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(v.isEmpty ? '--' : v,
                    style: const TextStyle(
                        color: Color(0xFF111827),
                        fontWeight: FontWeight.w800,
                        fontSize: 14)),
              ),
              const SizedBox(height: 2),
              Text(label,
                  style: const TextStyle(
                      color: Color(0xFF6B7280),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        );

    return GestureDetector(
      onTap: () => _openPackageSheet(prov, p, u, color),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: subColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: .35)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: .04),
                blurRadius: 6,
                offset: const Offset(0, 2)),
          ],
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            p.validityInfo.isNotEmpty
                                ? '$lt • ${p.validityInfo}'
                                : lt,
                            style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 12,
                                fontWeight: FontWeight.w600),
                          ),
                          if (isUnified)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text('للجنوب فقط',
                                  style: TextStyle(
                                      color: AppColors.primaryDark,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900)),
                            ),
                          if (isNorthTag)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1565C0)
                                    .withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text('لصنعاء فقط',
                                  style: TextStyle(
                                      color: Color(0xFF1565C0),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      money(price),
                      style: TextStyle(
                        color: priceColor,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      u.isNewCurrency ? 'ريال جديد' : 'ريال',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 20, thickness: 1, color: Colors.black12),
            Row(
              children: [
                metric('مكالمات', p.callsInfo),
                metric('رسائل', p.smsInfo),
                metric('إنترنت', p.dataInfo),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- تبويب الجملة ----------------
  Widget _bulkTab(TelecomProvider prov, AppUser u, Color color, Color light) {
    final accent =
        color.computeLuminance() > .55 ? const Color(0xFFF2B705) : color;
    final raw = parseNum(_qtyCtrl.text);
    final total = _pricing.customAmountFor(
        amount: raw,
        providerId: prov.id,
        northGateway: _northGateway,
        userCurrency: u.currency);
    final qType = _queryTypeFor(prov.id);
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('*ادخل الكمية',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              _amountField(_qtyCtrl, 'الكمية', accent),
              if (raw > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                      '${arabicNumberWords(raw)} • سيخصم: ${money(total)}',
                      style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w700)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Row(
            children: [
              Expanded(
                child: _softButton('تسديد', light, _textOn(color), () {
                  if (raw <= 0) {
                    showMsg(context, 'أدخل الكمية أولاً', error: true);
                    return;
                  }
                  _confirmAndPay(
                      prov: prov,
                      user: u,
                      amount: total,
                      baseAmount: raw,
                      itemLabel: 'جملة ${money(raw)}');
                }),
              ),
              if (qType != null) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: _softButton('استعلام', light, _textOn(color),
                      () => _runQuery(qType, 'استعلام ${prov.name}')),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ---------------- تبويب الفوترة / ريال ----------------
  Widget _postpaidTab(
      TelecomProvider prov, AppUser u, Color color, Color light) {
    final accent =
        color.computeLuminance() > .55 ? const Color(0xFFF2B705) : color;
    final raw = parseNum(_amountCtrl.text);
    final total = _pricing.customAmountFor(
        amount: raw,
        providerId: prov.id,
        northGateway: _northGateway,
        userCurrency: u.currency);
    final qType = _queryTypeFor(prov.id);
    final isYm = prov.id == 'yemen_mobile';
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(isYm ? '*ادخل المبلغ بالريال' : '*ادخل مبلغ الفاتورة',
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              _amountField(_amountCtrl, 'المبلغ', accent),
              if (raw > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                      '${arabicNumberWords(raw)} • سيخصم: ${money(total)}',
                      style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w700)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Row(
            children: [
              Expanded(
                child: _softButton('تسديد', light, _textOn(color), () {
                  if (raw <= 0) {
                    showMsg(context, 'أدخل المبلغ أولاً', error: true);
                    return;
                  }
                  if (!isYm) _lineType = 'postpaid';
                  _confirmAndPay(
                      prov: prov,
                      user: u,
                      amount: total,
                      baseAmount: raw,
                      itemLabel:
                          isYm ? 'ريال ${money(raw)}' : 'فاتورة ${money(raw)}');
                }),
              ),
              if (qType != null) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: _softButton('استعلام', light, _textOn(color),
                      () => _runQuery(qType, 'استعلام ${prov.name}')),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _QueryResultCard extends StatelessWidget {
  final String title;
  final String number;
  final Json data;
  final VoidCallback onClose;
  const _QueryResultCard({
    required this.title,
    required this.number,
    required this.data,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final location = data['location'] is Map
        ? Map<String, dynamic>.from(data['location'] as Map)
        : const <String, dynamic>{};
    String? valueFor(List<String> keys) {
      for (final key in keys) {
        final value = data[key] ?? location[key];
        if (value != null && '$value'.trim().isNotEmpty) return '$value';
      }
      return null;
    }

    final governorate = valueFor([
      'governorate',
      'province',
      'governorateName',
      'provinceName',
      'المحافظة',
      'المحافظه',
    ]);
    final district = valueFor([
      'district',
      'directorate',
      'districtName',
      'directorateName',
      'المديرية',
      'المديريه',
    ]);
    final locationText = data['location'] is String
        ? '${data['location']}'.trim()
        : valueFor(['city', 'area', 'cityName', 'areaName', 'المدينة', 'المنطقة']);
    final offers = data['offers'] is List
        ? (data['offers'] as List).whereType<Map>().toList()
        : const <Map>[];
    final rows = <(String, String)>[];
    if (number.trim().isNotEmpty) rows.add(('رقم المشترك', number));
    if (governorate != null) rows.add(('المحافظة', governorate));
    if (district != null) rows.add(('المديرية', district));
    if (governorate == null && district == null && locationText != null) {
      rows.add(('الموقع', locationText));
    }
    if (data['balance'] != null) rows.add(('الرصيد', '${data['balance']}'));
    if (data['remainAmount'] != null) {
      rows.add(('المتبقي', '${data['remainAmount']}'));
    }
    if (data['availableCredit'] != null) {
      rows.add(('الائتمان المتاح', '${data['availableCredit']}'));
    }
    if (data['loan_amount'] != null) {
      rows.add(('مبلغ السلفة', '${data['loan_amount']}'));
    }
    if (data['status'] != null) {
      rows.add((
        'حالة السلفة',
        '${data['status']}' == '1' ? 'متسلف حالياً' : 'غير متسلف'
      ));
    }
    if (data['mobileType'] != null) {
      rows.add((
        'نوع الخط',
        '${data['mobileType']}' == '1' ? 'فوترة / آجل' : 'دفع مسبق'
      ));
    }
    if (data['message'] != null && '${data['message']}'.isNotEmpty) {
      rows.add(('البيان', '${data['message']}'));
    }
    if (data['resultDesc'] != null && '${data['resultDesc']}'.isNotEmpty) {
      rows.add(('الحالة', '${data['resultDesc']}'));
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            decoration: const BoxDecoration(
              color: Color(0xFFAE2A4C),
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          color: Color(0xFFFFE0B2),
                          fontWeight: FontWeight.w900,
                          fontSize: 16)),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final r in rows) InfoRow(r.$1, r.$2),
                if (offers.isNotEmpty) ...[
                  const Text('الاشتراكات الحالية',
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFAE2A4C),
                          fontSize: 16)),
                  const SizedBox(height: 6),
                  for (var i = 0; i < offers.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: i.isOdd
                            ? const Color(0xFFFBE3D9)
                            : const Color(0xFFF7F7F7),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '${offers[i]['offerName'] ?? offers[i]['offerId'] ?? ''}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF0D2B6B),
                                  fontSize: 16)),
                          if (offers[i]['startDate'] != null)
                            Text('الإشتراك: ${offers[i]['startDate']}',
                                style: const TextStyle(
                                    color: AppColors.success,
                                    fontWeight: FontWeight.w700)),
                          if (offers[i]['expireDate'] != null ||
                              offers[i]['endDate'] != null)
                            Text(
                                'الإنتهاء: ${offers[i]['expireDate'] ?? offers[i]['endDate']}',
                                style: const TextStyle(
                                    color: AppColors.danger,
                                    fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
