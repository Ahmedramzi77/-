import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/pricing.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';

/// لوحة المحاسبة الشاملة:
/// 1) الإقفال اليومي والإقفال الشهري والأرباح والمصروفات مع التصدير (CSV/Excel وواتساب).
/// 2) إدارة العملات وأسعار الصرف المستقلة لصنعاء (قديم) وعدن (جديد).
class AdminAccountingScreen extends StatefulWidget {
  const AdminAccountingScreen({super.key});

  @override
  State<AdminAccountingScreen> createState() => _AdminAccountingScreenState();
}

class _AdminAccountingScreenState extends State<AdminAccountingScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  String _period = 'daily'; // daily | monthly | custom
  String _region = 'all'; // all | north | south
  String _currency = 'all'; // all | old_yer | new_yer
  DateTime _customFrom = DateTime.now().subtract(const Duration(days: 7));
  DateTime _customTo = DateTime.now();
  int _reload = 0;
  String _txnQuery = '';
  Future<Json>? _cachedSummary;
  String _cachedKey = '';

  Future<Json> _summaryFuture() {
    final (from, to) = _range();
    final key =
        '$_reload|$_period|$_region|$_currency|${_customFrom.millisecondsSinceEpoch}|${_customTo.millisecondsSinceEpoch}';
    if (_cachedSummary == null || _cachedKey != key) {
      _cachedKey = key;
      _cachedSummary = Db.instance.accountingSummary(
        from: from,
        to: to,
        region: _region,
        currency: _currency,
      );
    }
    return _cachedSummary!;
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  (DateTime, DateTime) _range() {
    final now = DateTime.now();
    if (_period == 'daily') {
      final start = DateTime(now.year, now.month, now.day);
      return (start, now);
    }
    if (_period == 'monthly') {
      final start = DateTime(now.year, now.month, 1);
      return (start, now);
    }
    return (_customFrom, _customTo);
  }

  String _buildReportText(Json d) {
    final (from, to) = _range();
    final title = _period == 'daily'
        ? 'تقرير الإقفال اليومي'
        : (_period == 'monthly' ? 'تقرير الإقفال الشهري' : 'التقرير المحاسبي');
    final b = StringBuffer()
      ..writeln('📊 $title - تطبيق اليوسفي نت')
      ..writeln('الفترة: ${fmtDay(from)} إلى ${fmtDay(to)}')
      ..writeln(
          'المنطقة: ${_region == 'north' ? 'صنعاء (الشمال)' : _region == 'south' ? 'عدن (الجنوب)' : 'الكل'}')
      ..writeln(
          'العملة: ${_currency == 'old_yer' ? 'الريال القديم' : _currency == 'new_yer' ? 'الريال الجديد' : 'الكل'}')
      ..writeln('────────────────────')
      ..writeln('• رصيد بداية الفترة: ${money(toD(d['opening_balance']))}')
      ..writeln('• إجمالي التغذية: ${money(toD(d['total_deposits']))}')
      ..writeln('• إجمالي المبيعات: ${money(toD(d['total_sales']))}')
      ..writeln('• إجمالي التسديد: ${money(toD(d['total_topups']))}')
      ..writeln(
          '• العمليات الناجحة: ${toI(d['success_count'])} | الفاشلة: ${toI(d['failed_count'])} | المعلقة: ${toI(d['pending_count'])}')
      ..writeln(
          '• كلف في صنعاء كاش (التكلفة): ${money(toD(d['total_sanaacash_cost'] ?? d['total_cost']))}')
      ..writeln('• بكم بعناه (المبيعات): ${money(toD(d['total_sales']))}')
      ..writeln('• إجمالي الربح: ${money(toD(d['gross_profit']))}')
      ..writeln('• العمولات الممنوحة: ${money(toD(d['total_commissions']))}')
      ..writeln('• رسوم البنوك: ${money(toD(d['bank_fees']))}')
      ..writeln('• المصروفات: ${money(toD(d['total_expenses']))}')
      ..writeln(
          '✅ كم استفدنا (صافي الربح): ${money(toD(d['net_profit']))} (${toD(d['profit_margin_pct']).toStringAsFixed(1)}%)')
      ..writeln('• رصيد نهاية الفترة: ${money(toD(d['closing_balance']))}');
    return b.toString();
  }

  String _buildCsv(Json d) {
    final sCost = toD(d['total_sanaacash_cost'] ?? d['total_cost']);
    final rows = <List<String>>[
      ['البند', 'القيمة'],
      ['رصيد بداية الفترة', '${toD(d['opening_balance'])}'],
      ['إجمالي التغذية', '${toD(d['total_deposits'])}'],
      ['بكم بعناه (إجمالي المبيعات)', '${toD(d['total_sales'])}'],
      ['إجمالي التسديد', '${toD(d['total_topups'])}'],
      ['العمليات الناجحة', '${toI(d['success_count'])}'],
      ['العمليات الفاشلة', '${toI(d['failed_count'])}'],
      ['كلف في صنعاء كاش (التكلفة)', '$sCost'],
      ['إجمالي الربح', '${toD(d['gross_profit'])}'],
      ['العمولات', '${toD(d['total_commissions'])}'],
      ['رسوم البنوك', '${toD(d['bank_fees'])}'],
      ['المصروفات', '${toD(d['total_expenses'])}'],
      ['كم استفدنا (صافي الربح)', '${toD(d['net_profit'])}'],
      ['هامش الربح %', '${toD(d['profit_margin_pct'])}'],
      ['رصيد نهاية الفترة', '${toD(d['closing_balance'])}'],
    ];
    final byProv = (d['by_provider'] is List) ? d['by_provider'] as List : const [];
    if (byProv.isNotEmpty) {
      rows.add(['', '']);
      rows.add(['الشركة', 'العمليات | تكلفة صنعاء كاش | البيع | الربح']);
      for (final p in byProv) {
        rows.add([
          '${p['provider_name'] ?? ''}',
          '${p['txns_count'] ?? 0} | ${toD(p['cost'])} | ${toD(p['sales'])} | ${toD(p['profit'])}',
        ]);
      }
    }
    return rows.map((r) => r.map((c) => '"$c"').join(',')).join('\n');
  }

  Future<void> _addExpenseDialog() async {
    final titleCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'مصروفات تشغيلية');
    final amtCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String reg = 'north';
    String cur = 'old_yer';

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('تسجيل مصروف جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: titleCtrl,
                    decoration:
                        const InputDecoration(hintText: 'بيان المصروف')),
                const SizedBox(height: 8),
                TextField(
                    controller: catCtrl,
                    decoration: const InputDecoration(hintText: 'التصنيف')),
                const SizedBox(height: 8),
                TextField(
                    controller: amtCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: 'المبلغ')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: reg,
                  decoration: const InputDecoration(labelText: 'المنطقة'),
                  items: const [
                    DropdownMenuItem(
                        value: 'north', child: Text('صنعاء (الشمال)')),
                    DropdownMenuItem(
                        value: 'south', child: Text('عدن (الجنوب)')),
                  ],
                  onChanged: (v) => setSt(() => reg = v ?? 'north'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: cur,
                  decoration: const InputDecoration(labelText: 'العملة'),
                  items: const [
                    DropdownMenuItem(
                        value: 'old_yer', child: Text('الريال القديم')),
                    DropdownMenuItem(
                        value: 'new_yer', child: Text('الريال الجديد')),
                  ],
                  onChanged: (v) => setSt(() => cur = v ?? 'old_yer'),
                ),
                const SizedBox(height: 8),
                TextField(
                    controller: noteCtrl,
                    decoration:
                        const InputDecoration(hintText: 'ملاحظة إضافية')),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok == true &&
        titleCtrl.text.trim().isNotEmpty &&
        parseNum(amtCtrl.text) > 0 &&
        mounted) {
      await runBusy(
        context,
        () => Db.instance.addExpense(
          title: titleCtrl.text.trim(),
          category: catCtrl.text.trim(),
          amount: parseNum(amtCtrl.text),
          region: reg,
          currency: cur,
          note: noteCtrl.text.trim(),
        ),
        success: 'تم تسجيل المصروف',
      );
      if (mounted) setState(() => _reload++);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المحاسبة والإقفال وأسعار الصرف'),
        bottom: TabBar(
          controller: _tabs,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: AppColors.yellow,
          tabs: const [
            Tab(icon: Icon(Icons.assessment), text: 'الإقفال والملخص'),
            Tab(icon: Icon(Icons.receipt_long), text: 'ربح كل عملية'),
            Tab(
                icon: Icon(Icons.currency_exchange),
                text: 'العملات والصرف'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              _reload++;
              _cachedSummary = null;
            }),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildClosingTab(),
          _buildProfitPerTxnTab(),
          _buildExchangeRatesTab(),
        ],
      ),
    );
  }

  Widget _filterBar() => Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          children: [
            Row(
              children: [
                for (final p in [
                  ('daily', 'الإقفال اليومي'),
                  ('monthly', 'الإقفال الشهري'),
                  ('custom', 'فترة مخصصة'),
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        label: Center(child: Text(p.$2)),
                        selected: _period == p.$1,
                        onSelected: (_) async {
                          if (p.$1 == 'custom') {
                            final picked = await showDateRangePicker(
                              context: context,
                              firstDate: DateTime(2024),
                              lastDate:
                                  DateTime.now().add(const Duration(days: 1)),
                            );
                            if (picked != null) {
                              setState(() {
                                _period = 'custom';
                                _customFrom = picked.start;
                                _customTo = picked.end.add(
                                    const Duration(hours: 23, minutes: 59));
                              });
                            }
                          } else {
                            setState(() => _period = p.$1);
                          }
                        },
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final r in [
                    ('all', 'كل المناطق'),
                    ('north', 'صنعاء (الشمال)'),
                    ('south', 'عدن (الجنوب)'),
                  ])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: FilterChip(
                        label: Text(r.$2),
                        selected: _region == r.$1,
                        onSelected: (_) => setState(() => _region = r.$1),
                      ),
                    ),
                  for (final c in [
                    ('all', 'كل العملات'),
                    ('old_yer', 'الريال القديم'),
                    ('new_yer', 'الريال الجديد'),
                  ])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: FilterChip(
                        label: Text(c.$2),
                        selected: _currency == c.$1,
                        onSelected: (_) => setState(() => _currency = c.$1),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _buildClosingTab() {
    return Column(
      children: [
        _filterBar(),
        Expanded(
          child: FutureBuilder<Json>(
            future: _summaryFuture(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const LoadingView();
              }
              if (snap.hasError) {
                return EmptyView(text: friendlyError(snap.error!));
              }
              final d = snap.data ?? {};
              final byProv = (d['by_provider'] is List)
                  ? List<Map<String, dynamic>>.from((d['by_provider'] as List)
                      .map((e) => Map<String, dynamic>.from(e)))
                  : const <Map<String, dynamic>>[];
              final byReg = (d['by_region'] is List)
                  ? List<Map<String, dynamic>>.from((d['by_region'] as List)
                      .map((e) => Map<String, dynamic>.from(e)))
                  : const <Map<String, dynamic>>[];
              final byMethod = (d['by_method'] is List)
                  ? List<Map<String, dynamic>>.from((d['by_method'] as List)
                      .map((e) => Map<String, dynamic>.from(e)))
                  : const <Map<String, dynamic>>[];
              final expenses = (d['expenses'] is List)
                  ? List<Map<String, dynamic>>.from((d['expenses'] as List)
                      .map((e) => Map<String, dynamic>.from(e)))
                  : const <Map<String, dynamic>>[];

              final sanaaCost =
                  toD(d['total_sanaacash_cost'] ?? d['total_cost']);
              final totalSales = toD(d['total_sales']);
              final netProfit = toD(d['net_profit']);
              final marginPct = toD(d['profit_margin_pct']);

              return ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: AppColors.gradient,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        const Text('كم استفدنا (صافي الربح للفترة)',
                            style: TextStyle(color: Colors.white70)),
                        Text('${money(netProfit)} ريال',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.w900)),
                        if (totalSales > 0)
                          Text(
                            'هامش الربح: ${marginPct.toStringAsFixed(1)}%',
                            style: const TextStyle(
                                color: AppColors.yellow,
                                fontSize: 12,
                                fontWeight: FontWeight.w800),
                          ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _miniStat('رصيد البداية',
                                money(toD(d['opening_balance']))),
                            _miniStat('رصيد النهاية',
                                money(toD(d['closing_balance']))),
                            _miniStat('مبيعات الفترة السابقة',
                                money(toD(d['prev_sales']))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  WhiteCard(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _costSaleCol(
                                'كلف في صنعاء كاش',
                                money(sanaaCost),
                                Colors.brown,
                              ),
                            ),
                            Container(
                                width: 1, height: 38, color: Colors.black12),
                            Expanded(
                              child: _costSaleCol(
                                'بكم بعناه',
                                money(totalSales),
                                AppColors.primary,
                              ),
                            ),
                            Container(
                                width: 1, height: 38, color: Colors.black12),
                            Expanded(
                              child: _costSaleCol(
                                'كم استفدنا',
                                money(netProfit),
                                netProfit >= 0
                                    ? AppColors.success
                                    : AppColors.danger,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton.icon(
                            onPressed: () => _tabs.animateTo(1),
                            icon: const Icon(Icons.receipt_long, size: 18),
                            label: const Text('عرض تفصيل ربح كل عملية'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _addExpenseDialog,
                          icon: const Icon(Icons.add_circle_outline),
                          label: const Text('تسجيل مصروف'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(
                                ClipboardData(text: _buildCsv(d)));
                            showMsg(context,
                                'تم نسخ التقرير بصيغة Excel (CSV) إلى الحافظة');
                          },
                          icon: const Icon(Icons.table_chart),
                          label: const Text('تصدير Excel'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'مشاركة واتساب / PDF',
                        icon: const Icon(Icons.share),
                        onPressed: () {
                          final wa = context
                              .read<AuthService>()
                              .settings
                              .managerPhone;
                          openWhatsApp(context,
                              phone: wa, message: _buildReportText(d));
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.9,
                    children: [
                      _metricBox('إجمالي التغذية',
                          money(toD(d['total_deposits'])), AppColors.info),
                      _metricBox('إجمالي المبيعات',
                          money(toD(d['total_sales'])), AppColors.primary),
                      _metricBox('إجمالي التسديد',
                          money(toD(d['total_topups'])), AppColors.primaryDark),
                      _metricBox(
                          'كلف في صنعاء كاش',
                          money(toD(
                              d['total_sanaacash_cost'] ?? d['total_cost'])),
                          Colors.brown),
                      _metricBox('إجمالي الربح',
                          money(toD(d['gross_profit'])), AppColors.success),
                      _metricBox(
                          'المصروفات + الرسوم',
                          money(
                              toD(d['total_expenses']) + toD(d['bank_fees'])),
                          AppColors.danger),
                      _metricBox(
                          'العمليات الناجحة / الفاشلة',
                          '${toI(d['success_count'])} / ${toI(d['failed_count'])}',
                          Colors.teal),
                      _metricBox('عمولات العملاء',
                          money(toD(d['total_commissions'])), AppColors.accent),
                    ],
                  ),
                  if (byReg.isNotEmpty) ...[
                    const SectionTitle(
                        'التفصيل حسب المنطقة والعملة (صنعاء / عدن)'),
                    for (final r in byReg)
                      WhiteCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${r['region'] == 'south' ? 'عدن (الجنوب)' : 'صنعاء (الشمال)'} • ${r['currency'] == 'new_yer' ? 'ريال جديد' : 'ريال قديم'}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900),
                                ),
                                Text('عدد العمليات: ${r['txns_count'] ?? 0}',
                                    style: const TextStyle(
                                        color: AppColors.muted, fontSize: 12)),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('تكلفة: ${money(toD(r['cost']))}',
                                    style: const TextStyle(
                                        color: Colors.brown,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700)),
                                Text('مبيعات: ${money(toD(r['sales']))}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800)),
                                Text('استفدنا: ${money(toD(r['profit']))}',
                                    style: const TextStyle(
                                        color: AppColors.success,
                                        fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                  if (byProv.isNotEmpty) ...[
                    const SectionTitle('التفصيل حسب شركات الاتصالات والخدمات'),
                    for (final p in byProv)
                      WhiteCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${p['provider_name']}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w900)),
                          subtitle: Text(
                              'العمليات: ${p['txns_count']} • تكلفة صنعاء كاش: ${money(toD(p['cost']))}'),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('بعنا: ${money(toD(p['sales']))}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                              Text('ربحنا: ${money(toD(p['profit']))}',
                                  style: const TextStyle(
                                      color: AppColors.success,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12)),
                            ],
                          ),
                        ),
                      ),
                  ],
                  if (byMethod.isNotEmpty) ...[
                    const SectionTitle('التغذية حسب البنوك والمحافظ'),
                    for (final m in byMethod)
                      WhiteCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${m['method_name']}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('عدد الحوالات: ${m['count_ok']}'),
                          trailing: Text('${money(toD(m['total_amount']))} ريال',
                              style: const TextStyle(
                                  color: AppColors.success,
                                  fontWeight: FontWeight.w900)),
                        ),
                      ),
                  ],
                  if (expenses.isNotEmpty) ...[
                    const SectionTitle('سجل المصروفات في الفترة'),
                    for (final e in expenses)
                      WhiteCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${e['title']}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle:
                              Text('${e['category']} • ${e['note'] ?? ''}'),
                          trailing: Text('-${money(toD(e['amount']))}',
                              style: const TextStyle(
                                  color: AppColors.danger,
                                  fontWeight: FontWeight.w900)),
                        ),
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _costSaleCol(String label, String value, Color color) => Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(
              '$value ريال',
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      );

  Widget _buildProfitPerTxnTab() => Column(
        children: [
          _filterBar(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SearchField(
              hint: 'ابحث باسم العميل، رقم الهاتف، أو الباقة...',
              onChanged: (v) => setState(() => _txnQuery = v.trim()),
            ),
          ),
          Expanded(
            child: FutureBuilder<Json>(
              future: _summaryFuture(),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const LoadingView();
                }
                if (snap.hasError) {
                  return EmptyView(text: friendlyError(snap.error!));
                }
                final d = snap.data ?? {};
                final raw = (d['recent_txns'] is List)
                    ? List<Map<String, dynamic>>.from(
                        (d['recent_txns'] as List)
                            .map((e) => Map<String, dynamic>.from(e)),
                      )
                    : const <Map<String, dynamic>>[];

                final items = raw.where((t) {
                  if (_txnQuery.isEmpty) return true;
                  final q = _txnQuery.toLowerCase();
                  return '${t['title']}'.toLowerCase().contains(q) ||
                      '${t['target']}'.toLowerCase().contains(q) ||
                      '${t['user_name']}'.toLowerCase().contains(q);
                }).toList();

                if (items.isEmpty) {
                  return const EmptyView(
                      text: 'لا توجد عمليات بيع في الفترة المحددة');
                }

                final sumCost = items.fold<double>(
                    0,
                    (p, t) =>
                        p + toD(t['sanaacash_cost'] ?? t['cost_amount']));
                final sumSales =
                    items.fold<double>(0, (p, t) => p + toD(t['charged']));
                final sumProfit =
                    items.fold<double>(0, (p, t) => p + toD(t['net_profit']));

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  itemCount: items.length + 1,
                  itemBuilder: (c, i) {
                    if (i == 0) {
                      return WhiteCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: _costSaleCol('تكلفة صنعاء كاش',
                                  money(sumCost), Colors.brown),
                            ),
                            Container(
                                width: 1, height: 34, color: Colors.black12),
                            Expanded(
                              child: _costSaleCol('إجمالي البيع',
                                  money(sumSales), AppColors.primary),
                            ),
                            Container(
                                width: 1, height: 34, color: Colors.black12),
                            Expanded(
                              child: _costSaleCol(
                                  'صافي الربح',
                                  money(sumProfit),
                                  sumProfit >= 0
                                      ? AppColors.success
                                      : AppColors.danger),
                            ),
                          ],
                        ),
                      );
                    }
                    final t = items[i - 1];
                    final scCost =
                        toD(t['sanaacash_cost'] ?? t['cost_amount']);
                    final charged = toD(t['charged']);
                    final net = toD(t['net_profit']);
                    final gw = '${t['gateway_region'] ?? ''}' == 'south'
                        ? 'جنوب'
                        : 'شمال';
                    final dt = parseDate(t['created_at']);
                    final srcLabel = switch ('${t['cost_source'] ?? ''}') {
                      'sanaacash_api' || 'api_response' => 'API مباشر',
                      'catalog' || 'catalog_package' => 'تسعير الباقة',
                      'catalog_offer' => 'تسعير العرض',
                      _ => 'تقديري',
                    };
                    return WhiteCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${t['title'] ?? 'عملية'}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.softPrimary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$gw • $srcLabel',
                                  style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primaryDark),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${t['user_name'] ?? ''} • ${t['target'] ?? ''} • ${fmtDate(dt)}',
                            style: const TextStyle(
                                color: AppColors.muted, fontSize: 11.5),
                          ),
                          const Divider(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'كلف: ${money(scCost)}',
                                  style: const TextStyle(
                                      color: Colors.brown,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  'بعناه: ${money(charged)}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: AppColors.primaryDark,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  'ربح: ${money(net)}',
                                  textAlign: TextAlign.end,
                                  style: TextStyle(
                                      color: net >= 0
                                          ? AppColors.success
                                          : AppColors.danger,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      );

  Widget _miniStat(String label, String val) => Column(
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 11)),
          Text(val,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w900)),
        ],
      );

  Widget _metricBox(String label, String val, Color color) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: .25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 4),
            FittedBox(
              child: Text(val,
                  style: TextStyle(
                      color: color, fontSize: 18, fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );

  // ---------------- تبويب العملات وأسعار الصرف ----------------
  Widget _buildExchangeRatesTab() {
    final isAdmin = context.watch<AuthService>().user?.isAdmin == true;
    return StreamView<List<ExchangeRate>>(
      stream: Db.instance.exchangeRatesStream(),
      builder: (context, rates) {
        final cfg = PricingConfig.fromRates(rates);
        final convRate = rates
                .where((x) => x.id == 'old_to_new_rate')
                .firstOrNull ??
            rates.where((x) => x.id == 'south_gateway_ratio').firstOrNull ??
            ExchangeRate(
              id: 'old_to_new_rate',
              regionName: 'system',
              currency: 'OLD_TO_NEW',
              buyRate: cfg.effectiveConversionRate,
              sellRate: cfg.effectiveConversionRate,
            );
        final examples = [100, 500, 1000, 5000, 10000];

        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            // بطاقة معامل تحويل الريال القديم إلى الريال الجديد (المعامل الرئيسي للنظام)
            Container(
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primary, AppColors.primaryDark],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: Colors.white24,
                        child: Icon(Icons.currency_exchange, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'معامل تحويل الريال القديم إلى الريال الجديد',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 15),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '1 ريال قديم = ${convRate.sellRate.toStringAsFixed(2)} ريال جديد',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 20),
                            ),
                            if (convRate.updatedByName.isNotEmpty ||
                                convRate.updatedAt != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'آخر تعديل: ${convRate.updatedByName.isNotEmpty ? convRate.updatedByName : 'المدير'}'
                                  '${convRate.updatedAt != null ? ' • ${fmtDate(convRate.updatedAt)}' : ''}',
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 11.5),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (isAdmin)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.primary,
                          ),
                          onPressed: () => _editConversionRate(convRate),
                          icon: const Icon(Icons.edit, size: 17),
                          label: const Text('تعديل المعامل'),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock, color: Colors.white, size: 15),
                              SizedBox(width: 4),
                              Text('للمدير فقط',
                                  style: TextStyle(
                                      color: Colors.white, fontSize: 11)),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'أمثلة التحويل المعتمدة (القديم × المعامل = الجديد):',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final v in examples)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${money(v)} قديم = ${money(v * convRate.sellRate)} جديد',
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary),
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

            const WhiteCard(
              margin: EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('قواعد التسعير والمناطق المعتمدة في النظام:',
                      style:
                          TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  SizedBox(height: 6),
                  Text(
                    '• 1 سبأفون = 10 YOO (وحدة سبأفون = 12.10 قديم دون مضاعفة مزدوجة).\n'
                    '• باقات YOO السعر الموحد تُعرض وتُنفّذ لأرقام الجنوب فقط.\n'
                    '• يمن موبايل: السعر نفسه في الشمال والجنوب؛ ويُمنع تسديد أرقام الشمال عبر بوابة الجنوب.\n'
                    '• حساب الجنوب عند استخدام البوابة الشمالية يضرب بمعامل التحويل المعتمد أعلاه، ويُحفظ المعامل المستخدم في سجل كل عملية.',
                    style: TextStyle(fontSize: 12.5, height: 1.55),
                  ),
                ],
              ),
            ),

            for (final r in rates)
              WhiteCard(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.primary,
                    child: Icon(Icons.currency_exchange, color: Colors.white),
                  ),
                  title: Text(r.label,
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  subtitle: Text(
                      'الشراء: ${r.buyRate} • البيع/المعامل: ${r.sellRate}'
                      '${r.updatedByName.isNotEmpty ? '\nعدّله: ${r.updatedByName} (${fmtDate(r.updatedAt)})' : ''}'),
                  trailing: isAdmin
                      ? FilledButton.tonalIcon(
                          onPressed: () => r.id == 'old_to_new_rate' ||
                                  r.id == 'south_gateway_ratio'
                              ? _editConversionRate(r)
                              : _editRate(r),
                          icon: const Icon(Icons.edit, size: 18),
                          label: const Text('تعديل'),
                        )
                      : const Icon(Icons.lock_outline, color: AppColors.muted),
                ),
              ),

            const SizedBox(height: 10),
            const DividerTitle('سجل تعديلات أسعار الصرف والتحويل'),
            StreamBuilder<List<ExchangeRateLog>>(
              stream: Db.instance.exchangeRateLogsStream(),
              builder: (context, logSnap) {
                final logs = logSnap.data ?? const [];
                if (logs.isEmpty) {
                  return const WhiteCard(
                    child: Text('لا توجد تعديلات مسجلة بعد',
                        style: TextStyle(color: AppColors.muted)),
                  );
                }
                return Column(
                  children: [
                    for (final l in logs)
                      WhiteCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l.rateId == 'old_to_new_rate' ||
                                            l.rateId == 'south_gateway_ratio'
                                        ? 'معامل تحويل القديم إلى الجديد'
                                        : l.rateId,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w900),
                                  ),
                                ),
                                Text(
                                  fmtDate(l.createdAt),
                                  style: const TextStyle(
                                      color: AppColors.muted, fontSize: 11),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'القيمة السابقة: ${l.oldSell ?? '-'} ← الجديدة: ${l.newSell}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary),
                            ),
                            if (l.changedByName.isNotEmpty)
                              Text('بواسطة: ${l.changedByName}',
                                  style: const TextStyle(
                                      fontSize: 12, color: AppColors.muted)),
                            if (l.note.isNotEmpty)
                              Text('ملاحظة: ${l.note}',
                                  style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _editConversionRate(ExchangeRate r) async {
    final ctrl = TextEditingController(text: '${r.sellRate}');
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) {
          final v = parseNum(ctrl.text);
          return AlertDialog(
            title: const Text('تعديل معامل تحويل القديم إلى الجديد'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: ctrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setD(() {}),
                    decoration: const InputDecoration(
                      labelText: '1 ريال قديم يساوي (بالريال الجديد)',
                      helperText: 'القيمة الافتراضية: 2.96',
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (v > 0)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: .07),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('100 قديم = ${money(100 * v)} جديد'),
                          Text('1,000 قديم = ${money(1000 * v)} جديد'),
                          Text('10,000 قديم = ${money(10000 * v)} جديد'),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                        labelText: 'ملاحظة التعديل (اختياري)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('إلغاء')),
              FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('حفظ المعامل')),
            ],
          );
        },
      ),
    );
    if (ok == true && mounted) {
      final val = parseNum(ctrl.text);
      if (val <= 0) {
        showMsg(context, 'قيمة المعامل يجب أن تكون أكبر من صفر', error: true);
        return;
      }
      await runBusy(
        context,
        () => Db.instance.setExchangeRate(
          r,
          val,
          val,
          note: noteCtrl.text.trim().isEmpty
              ? 'تحديث معامل التحويل'
              : noteCtrl.text.trim(),
        ),
        success: 'تم تحديث معامل التحويل بنجاح وتطبيقه على العمليات الجديدة',
      );
    }
  }

  Future<void> _editRate(ExchangeRate r) async {
    final buyCtrl = TextEditingController(text: '${r.buyRate}');
    final sellCtrl = TextEditingController(text: '${r.sellRate}');
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(r.label),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: buyCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  const InputDecoration(labelText: 'سعر الشراء / المعامل'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: sellCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'سعر البيع / المعامل المعتمد'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration:
                  const InputDecoration(labelText: 'سبب التعديل (اختياري)'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true && mounted) {
      await runBusy(
        context,
        () => Db.instance.setExchangeRate(
          r,
          parseNum(buyCtrl.text),
          parseNum(sellCtrl.text),
          note: noteCtrl.text.trim(),
        ),
        success: 'تم تحديث سعر الصرف',
      );
    }
  }
}
