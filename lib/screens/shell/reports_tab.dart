import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';
import '../services/txn_screens.dart';

/// تبويب التقارير (مطابق للقطتي الشاشة 4 و 5)
class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key});

  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  bool _byAmount = false; // false = كمية، true = مبلغ

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final u = auth.user!;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
          decoration: const BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
          ),
          child: AppBar(
            backgroundColor: Colors.transparent,
            title: const Text('التقارير والإحصائيات'),
            automaticallyImplyLeading: false,
            actions: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: CircleAvatar(
                  radius: 19,
                  backgroundColor: Colors.white,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.refresh,
                        color: AppColors.primaryDark, size: 22),
                    onPressed: () => setState(() {}),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: StreamView<List<Txn>>(
        stream: Db.instance.userTxns(u.id, limit: 300),
        builder: (context, txns) {
          final successTxns =
              txns.where((t) => t.status == TxnStatus.success).toList();
          final topups =
              successTxns.where((t) => t.type == TxnTypes.topup).toList();
          final wifis =
              successTxns.where((t) => t.type == TxnTypes.wifi).toList();
          final wifiSales =
              successTxns.where((t) => t.type == TxnTypes.wifiSale).toList();
          final deposits = successTxns
              .where((t) =>
                  t.type == TxnTypes.deposit || t.type == TxnTypes.adminCredit)
              .toList();
          final debits = successTxns
              .where((t) =>
                  t.type == TxnTypes.topup ||
                  t.type == TxnTypes.wifi ||
                  t.type == TxnTypes.adminDebit)
              .toList();
          final transIn =
              successTxns.where((t) => t.type == TxnTypes.transferIn).toList();
          final transOut =
              successTxns.where((t) => t.type == TxnTypes.transferOut).toList();
          final commTxns =
              successTxns.where((t) => t.commission > 0).toList();

          double sumAmt(List<Txn> l) =>
              l.fold(0.0, (p, e) => p + e.amount);
          double sumComm(List<Txn> l) =>
              l.fold(0.0, (p, e) => p + e.commission);

          final totalSavings = u.savings + sumComm(commTxns);
          final totalPool = (u.balance + totalSavings) <= 0
              ? 1.0
              : (u.balance + totalSavings);
          final balPct = (u.balance / totalPool * 100).clamp(0.0, 100.0);
          final savPct = (totalSavings / totalPool * 100).clamp(0.0, 100.0);

          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              // البطاقة العلوية المتدرجة (رصيدي + حصالة أرباحي - مطابقة لصنعاء كاش)
              Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
                decoration: BoxDecoration(
                  gradient: AppColors.cardGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                        color: AppColors.primary.withValues(alpha: .28),
                        blurRadius: 12,
                        offset: const Offset(0, 6)),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _CircleGauge(
                      label: 'رصيدي',
                      percent: balPct,
                      color: AppColors.yellow,
                      subValue: money(u.balance),
                    ),
                    _CircleGauge(
                      label: 'حصالة ارباحي',
                      percent: savPct,
                      color: Colors.white70,
                      subValue: money(totalSavings),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // التقارير السريعة (شبكة 3×3 بأيقونات دائرية وردية)
              WhiteCard(
                margin: EdgeInsets.zero,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                child: Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'التقارير السريعة',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w900),
                      ),
                    ),
                    Row(
                      children: [
                        _ReportGridItem(
                          icon: Icons.fact_check_outlined,
                          label: 'كشف حساب',
                          onTap: () => push(
                              context, const TxnListScreen(title: 'كشف حساب')),
                        ),
                        _ReportGridItem(
                          icon: Icons.article_outlined,
                          label: 'سجل',
                          onTap: () => push(context,
                              const TxnListScreen(title: 'سجل العمليات')),
                        ),
                        _ReportGridItem(
                          icon: Icons.assessment_outlined,
                          label: 'الأرصدة',
                          onTap: () => push(
                              context, const TxnListScreen(title: 'الأرصدة')),
                        ),
                      ],
                    ),
                    const Divider(height: 18),
                    Row(
                      children: [
                        _ReportGridItem(
                          icon: Icons.receipt_outlined,
                          label: 'التسديدات',
                          onTap: () => push(
                              context,
                              const TxnListScreen(
                                  title: 'التسديدات',
                                  filterType: TxnTypes.topup)),
                        ),
                        _ReportGridItem(
                          icon: Icons.dns_outlined,
                          label: 'تسديدات الفروع',
                          onTap: () => push(
                              context,
                              const TxnListScreen(
                                  title: 'تسديدات الفروع',
                                  filterType: TxnTypes.transferOut)),
                        ),
                        _ReportGridItem(
                          icon: Icons.request_quote_outlined,
                          label: 'الحوالات المالية',
                          onTap: () => push(
                              context,
                              const TxnListScreen(
                                  title: 'الحوالات المالية',
                                  filterType: TxnTypes.deposit)),
                        ),
                      ],
                    ),
                    const Divider(height: 18),
                    Row(
                      children: [
                        _ReportGridItem(
                          icon: Icons.wifi,
                          label: 'كروت الواي فاي',
                          onTap: () => push(
                              context,
                              const TxnListScreen(
                                  title: 'كروت الواي فاي',
                                  filterType: TxnTypes.wifi)),
                        ),
                        _ReportGridItem(
                          icon: Icons.filter_list,
                          label: 'اخرى',
                          onTap: () => push(context, const MyRequestsScreen()),
                        ),
                        _ReportGridItem(
                          icon: Icons.monetization_on_outlined,
                          label: 'عمولة للفروع',
                          onTap: () => push(
                              context,
                              const TxnListScreen(
                                  title: 'مبيعات كروت شبكاتي',
                                  filterType: TxnTypes.wifiSale)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // قسم كمية / مبلغ (لقطة الشاشة 4 و 5)
              WhiteCard(
                margin: EdgeInsets.zero,
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _byAmount = false),
                            child: Column(
                              children: [
                                Icon(Icons.filter_2_outlined,
                                    color: !_byAmount
                                        ? AppColors.primary
                                        : AppColors.muted),
                                const SizedBox(height: 4),
                                Text('كمية',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: !_byAmount
                                            ? AppColors.primary
                                            : AppColors.text)),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _byAmount = true),
                            child: Column(
                              children: [
                                Icon(Icons.monetization_on_outlined,
                                    color: _byAmount
                                        ? AppColors.primary
                                        : AppColors.muted),
                                const SizedBox(height: 4),
                                Text('مبلغ',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: _byAmount
                                            ? AppColors.primary
                                            : AppColors.text)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 18),
                    _SummaryLine(
                      title: 'التسديدات',
                      value: _byAmount
                          ? money(sumAmt(topups))
                          : '${topups.length}',
                      onTap: () => push(
                          context,
                          const TxnListScreen(
                              title: 'التسديدات', filterType: TxnTypes.topup)),
                    ),
                    _SummaryLine(
                      title: 'الشرائح والباقات',
                      value: _byAmount
                          ? money(sumAmt(topups))
                          : '${topups.length}',
                      onTap: () => push(
                          context,
                          const TxnListScreen(
                              title: 'الشرائح والباقات',
                              filterType: TxnTypes.topup)),
                    ),
                    _SummaryLine(
                      title: 'بنك الكروت (الواي فاي)',
                      value: _byAmount
                          ? money(sumAmt(wifis))
                          : '${wifis.length}',
                      onTap: () => push(
                          context,
                          const TxnListScreen(
                              title: 'كروت الواي فاي',
                              filterType: TxnTypes.wifi)),
                    ),
                    _SummaryLine(
                      title: 'مبيعات شبكاتي',
                      value: _byAmount
                          ? money(sumAmt(wifiSales))
                          : '${wifiSales.length}',
                      onTap: () => push(
                          context,
                          const TxnListScreen(
                              title: 'مبيعات شبكاتي',
                              filterType: TxnTypes.wifiSale)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // بطاقات السندات والتحويلات والعمولات (لقطة الشاشة 5)
              Row(
                children: [
                  Expanded(
                    child: _VoucherCard(
                      title: 'سندات قبض',
                      count: deposits.length,
                      amount: sumAmt(deposits),
                      onTap: () => push(
                          context,
                          const TxnListScreen(
                              title: 'سندات قبض',
                              filterType: TxnTypes.deposit)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _VoucherCard(
                      title: 'سندات صرف',
                      count: debits.length,
                      amount: sumAmt(debits),
                      onTap: () => push(
                          context,
                          const TxnListScreen(
                              title: 'سندات صرف', filterType: TxnTypes.topup)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _VoucherCard(
                      title: 'لكم تحويلات',
                      count: transIn.length,
                      amount: sumAmt(transIn),
                      onTap: () => push(
                          context,
                          const TxnListScreen(
                              title: 'لكم تحويلات',
                              filterType: TxnTypes.transferIn)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _VoucherCard(
                      title: 'عليكم تحويلات',
                      count: transOut.length,
                      amount: sumAmt(transOut),
                      onTap: () => push(
                          context,
                          const TxnListScreen(
                              title: 'عليكم تحويلات',
                              filterType: TxnTypes.transferOut)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _VoucherCard(
                title: 'عمولاتي وأرباح شبكاتي',
                count: commTxns.length + wifiSales.length,
                amount: sumComm(commTxns) + sumAmt(wifiSales),
                onTap: () => push(
                    context, const TxnListScreen(title: 'عمولاتي وأرباحي')),
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }
}

class _CircleGauge extends StatelessWidget {
  final String label;
  final double percent;
  final Color color;
  final String subValue;
  const _CircleGauge({
    required this.label,
    required this.percent,
    required this.color,
    required this.subValue,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        SizedBox(
          width: 100,
          height: 100,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: (percent / 100).clamp(0.0, 1.0),
                strokeWidth: 9,
                backgroundColor: Colors.white24,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
              Center(
                child: Text(
                  '${percent.toStringAsFixed(1)}%',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(subValue,
            style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 16)),
      ],
    );
  }
}

class _ReportGridItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ReportGridItem(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: const BoxDecoration(
                  color: AppColors.softPrimary,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: AppColors.primary, size: 26),
              ),
              const SizedBox(height: 8),
              Text(label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 12.5)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  final String title;
  final String value;
  final VoidCallback onTap;
  const _SummaryLine(
      {required this.title, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15)),
            ),
            Text(value,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, color: AppColors.info),
          ],
        ),
      ),
    );
  }
}

class _VoucherCard extends StatelessWidget {
  final String title;
  final int count;
  final double amount;
  final VoidCallback onTap;
  const _VoucherCard({
    required this.title,
    required this.count,
    required this.amount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: .05), blurRadius: 8),
          ],
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                children: [
                  const Icon(Icons.monetization_on_outlined,
                      color: AppColors.info, size: 36),
                  const SizedBox(height: 6),
                  Text(title,
                      style: const TextStyle(
                          color: AppColors.info,
                          fontWeight: FontWeight.w800,
                          fontSize: 16)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: const BoxDecoration(
                color: AppColors.primary,
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(18)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: AppColors.yellow,
                    child: Text('$count',
                        style: const TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.w900,
                            fontSize: 13)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(money(amount),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 15)),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
