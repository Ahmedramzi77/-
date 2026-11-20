import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';
import 'deposit_screen.dart';

/// قائمة العمليات مع بحث وفلترة حسب النوع
class TxnListScreen extends StatefulWidget {
  final String title;
  final String? filterType;
  final String? userId;
  const TxnListScreen({
    super.key,
    required this.title,
    this.filterType,
    this.userId,
  });

  @override
  State<TxnListScreen> createState() => _TxnListScreenState();
}

class _TxnListScreenState extends State<TxnListScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final uid = widget.userId ?? context.watch<AuthService>().user!.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SearchField(
              hint: 'ابحث برقم الهاتف أو اسم العملية...',
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: StreamView<List<Txn>>(
              stream: Db.instance.userTxns(uid, limit: 250),
              builder: (context, list) {
                var items = list;
                if (widget.filterType != null) {
                  items =
                      items.where((t) => t.type == widget.filterType).toList();
                }
                if (_q.isNotEmpty) {
                  items = items
                      .where((t) =>
                          t.title.contains(_q) ||
                          t.target.contains(_q) ||
                          (t.cardCode ?? '').contains(_q))
                      .toList();
                }
                if (items.isEmpty) {
                  return const EmptyView(
                      text: 'لا توجد عمليات مطابقة', icon: Icons.receipt_long);
                }
                return ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final t = items[i];
                    return TxnTile(
                      title: t.title,
                      subtitle: '${t.target}  •  ${fmtDate(t.createdAt)}',
                      amount: t.isCredit ? t.amount : t.charged,
                      credit: t.isCredit,
                      icon: TxnTypes.icon(t.type),
                      status: t.status,
                      onTap: () => push(context, TxnDetailsScreen(txn: t)),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// شاشة تفاصيل العملية (إيصال العملية + كود الكرت إن وجد)
class TxnDetailsScreen extends StatelessWidget {
  final Txn txn;
  const TxnDetailsScreen({super.key, required this.txn});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthService>().user;
    final isAdminPanel = me?.hasAdminPanel == true;
    final canSeeProfit = me != null && (me.isAdmin || me.adminCan(AdminPerms.reports));
    final isSanaa = txn.details['sanaacash'] == true ||
        '${txn.details['trans_id'] ?? ''}'.isNotEmpty;
    final canCheckSanaa = txn.status == TxnStatus.pending && isSanaa;
    final canResolve =
        isAdminPanel && txn.type == TxnTypes.topup && txn.status == TxnStatus.pending;
    final effectiveCost = txn.sanaacashCost > 0 ? txn.sanaacashCost : txn.costAmount;
    final computedNet = effectiveCost > 0
        ? (txn.charged - effectiveCost - txn.bankFee)
        : (txn.netProfit != 0 ? txn.netProfit : txn.profitAmount);
    final costSourceLabel = switch (txn.costSource) {
      'sanaacash_api' || 'api_response' => 'مباشر من رد بوابة صنعاء كاش',
      'catalog' || 'catalog_package' => 'من تكلفة الباقة المسجلة',
      'catalog_offer' => 'من تكلفة العرض المسجل',
      'estimated' => 'تقديري من النظام',
      _ => effectiveCost > 0 ? 'مسجل بالعملية' : 'غير محدد بعد',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل العملية')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          WhiteCard(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor:
                      TxnStatus.color(txn.status).withValues(alpha: .15),
                  child: Icon(TxnTypes.icon(txn.type),
                      color: TxnStatus.color(txn.status), size: 34),
                ),
                const SizedBox(height: 10),
                Text(txn.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                StatusChip(txn.status),
                const SizedBox(height: 14),
                Text(
                  '${txn.isCredit ? '+' : '-'}${money(txn.isCredit ? txn.amount : txn.charged)} ريال',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: txn.isCredit ? AppColors.success : AppColors.danger,
                  ),
                ),
                if (txn.cardCode != null && txn.cardCode!.isNotEmpty) ...[
                  const Divider(height: 24),
                  const Text('كود الكرت',
                      style: TextStyle(
                          color: AppColors.muted, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.primary),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SelectableText(
                          txn.cardCode!,
                          style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2,
                              color: AppColors.primary),
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          icon:
                              const Icon(Icons.copy, color: AppColors.primary),
                          onPressed: () {
                            Clipboard.setData(
                                ClipboardData(text: txn.cardCode!));
                            showMsg(context, 'تم نسخ كود الكرت');
                          },
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 28),
                InfoRow('رقم العملية', txn.id),
                if ('${txn.details['trans_id'] ?? ''}'.isNotEmpty)
                  InfoRow('المرجع (TransID)', '${txn.details['trans_id']}'),
                InfoRow('النوع', TxnTypes.label(txn.type)),
                InfoRow('الهدف / الرقم', txn.target),
                if (txn.accountRegion.isNotEmpty)
                  InfoRow(
                    'نوع الحساب',
                    txn.accountRegion == 'south' ? 'جنوب (ريال جديد)' : 'شمال (ريال قديم)',
                  ),
                if (txn.gatewayRegion.isNotEmpty)
                  InfoRow(
                    'البوابة المستخدمة',
                    txn.gatewayRegion == 'south' ? 'بوابة الجنوب' : 'بوابة الشمال',
                  ),
                if (txn.originalAmount > 0 && txn.originalAmount != txn.amount)
                  InfoRow('المبلغ الأصلي', '${money(txn.originalAmount)} ريال'),
                if (txn.gatewayAmount > 0 && txn.gatewayAmount != txn.amount)
                  InfoRow('قيمة البوابة', '${money(txn.gatewayAmount)} ريال قديم'),
                if (txn.conversionRate > 1)
                  InfoRow('معامل التحويل المسجل', '1 قديم = ${txn.conversionRate.toStringAsFixed(2)} جديد'),
                InfoRow('قيمة الخدمة', '${money(txn.amount)} ريال'),
                if (txn.commission > 0)
                  InfoRow('العمولة المكتسبة', '${money(txn.commission)} ريال',
                      valueColor: AppColors.success),
                InfoRow('الصافي', '${money(txn.charged)} ريال'),
                InfoRow('الرصيد بعد العملية', '${money(txn.balanceAfter)} ريال'),
                InfoRow('التاريخ والوقت', fmtDate(txn.createdAt)),
                if (txn.note.isNotEmpty) InfoRow('ملاحظة', txn.note),
                if (txn.adminNote.isNotEmpty)
                  InfoRow('ملاحظة الإدارة', txn.adminNote),
              ],
            ),
          ),
          if (canSeeProfit && !txn.isCredit) ...[
            const SizedBox(height: 12),
            WhiteCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.analytics_outlined, color: AppColors.primary),
                      SizedBox(width: 8),
                      Text(
                        'تحليل التكلفة والربح (للإدارة)',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  InfoRow(
                    'كلف في صنعاء كاش',
                    effectiveCost > 0
                        ? '${money(effectiveCost)} ريال'
                        : 'غير مسجل',
                    valueColor: AppColors.accent,
                  ),
                  InfoRow('بكم بعناه للعميل', '${money(txn.charged)} ريال'),
                  if (txn.commission > 0)
                    InfoRow('عمولة العميل', '${money(txn.commission)} ريال'),
                  if (txn.bankFee > 0)
                    InfoRow('رسوم إضافية', '${money(txn.bankFee)} ريال'),
                  InfoRow(
                    'كم استفدنا (صافي الربح)',
                    effectiveCost > 0 || txn.netProfit != 0
                        ? '${money(computedNet)} ريال'
                        : 'غير محسوب (أضف تكلفة الباقة)',
                    valueColor: computedNet >= 0
                        ? AppColors.success
                        : AppColors.danger,
                  ),
                  InfoRow('مصدر التكلفة', costSourceLabel),
                ],
              ),
            ),
          ],
          if (canCheckSanaa) ...[
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () async {
                final nav = Navigator.of(context);
                final res = await runBusyValue(
                  context,
                  () => Db.instance.checkSanaaOrderStatus(
                    transId: '${txn.details['trans_id'] ?? ''}',
                    txnId: txn.id,
                  ),
                );
                if (res != null && context.mounted) {
                  showMsg(context,
                      '${res['message'] ?? 'الحالة: ${res['status'] ?? ''}'}');
                  if ('${res['status']}' != TxnStatus.pending) {
                    nav.pop();
                  }
                }
              },
              icon: const Icon(Icons.sync),
              label: const Text('فحص وتحديث حالة العملية من المزود (SanaaCash)'),
            ),
          ],
          if (canResolve) ...[
            const SizedBox(height: 14),
            WhiteCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.admin_panel_settings,
                          color: AppColors.primary),
                      SizedBox(width: 8),
                      Text('حسم العملية المعلّقة (إدارة)',
                          style: TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 15)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'هذه العملية بانتظار تأكيد شركة الاتصالات. يمكنك اعتماد نجاحها أو رفضها واسترجاع المبلغ لحساب العميل.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: AppColors.success),
                          onPressed: () async {
                            final ok = await confirmDialog(
                              context,
                              title: 'تأكيد نجاح التسديد',
                              message:
                                  'هل تأكدت من وصول التسديد للرقم ${txn.target}؟',
                              ok: 'تأكيد النجاح',
                              okColor: AppColors.success,
                            );
                            if (!ok || !context.mounted) return;
                            final nav = Navigator.of(context);
                            final done = await runBusy(
                              context,
                              () => Db.instance.resolveTopup(
                                  txn.id, true, 'تم التأكيد يدوياً'),
                              success: 'تم تأكيد نجاح العملية',
                            );
                            if (done) nav.pop();
                          },
                          icon: const Icon(Icons.check_circle, size: 18),
                          label: const Text('تأكيد نجاح التسديد'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.danger,
                              side: const BorderSide(color: AppColors.danger)),
                          onPressed: () async {
                            final note = await promptText(
                              context,
                              title: 'فشل واسترجاع المبلغ',
                              label: 'سبب الفشل (يظهر للعميل)',
                              required: true,
                            );
                            if (note == null || !context.mounted) return;
                            final nav = Navigator.of(context);
                            final done = await runBusy(
                              context,
                              () => Db.instance
                                  .resolveTopup(txn.id, false, note),
                              success: 'تم تسجيل الفشل واسترجاع المبلغ للعميل',
                            );
                            if (done) nav.pop();
                          },
                          icon: const Icon(Icons.undo, size: 18),
                          label: const Text('فشل واسترجاع'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// شاشة طلباتي (طلبات شحن البرامج والألعاب وطلبات التغذية)
class MyRequestsScreen extends StatelessWidget {
  const MyRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final u = auth.user!;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('طلباتي'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: AppColors.yellow,
            tabs: [
              Tab(text: 'طلبات البرامج والألعاب'),
              Tab(text: 'طلبات التغذية'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            StreamView<List<ServiceRequest>>(
              stream: Db.instance.userRequests(u.id),
              builder: (context, reqs) {
                if (reqs.isEmpty) {
                  return const EmptyView(
                      text: 'لا توجد طلبات شحن برامج أو ألعاب');
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: reqs.length,
                  itemBuilder: (c, i) {
                    final r = reqs[i];
                    return WhiteCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(r.productName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16)),
                              ),
                              StatusChip(r.status),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text('الرقم / المعرف: ${r.target}'),
                          Text('الكمية / المبلغ المطلوب: ${r.quantity}'),
                          if (r.note.isNotEmpty) Text('ملاحظة: ${r.note}'),
                          if (r.adminNote.isNotEmpty)
                            Text('رد الإدارة: ${r.adminNote}',
                                style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(fmtDate(r.createdAt),
                                  style: const TextStyle(
                                      color: AppColors.muted, fontSize: 12)),
                              TextButton.icon(
                                onPressed: () => openWhatsApp(
                                  context,
                                  phone: auth.settings.whatsapp,
                                  message:
                                      'مرحباً، أتابع طلبي لشحن (${r.productName}) - المعرف: ${r.target} - الكمية: ${r.quantity}',
                                ),
                                icon: const Icon(Icons.chat, size: 18),
                                label: const Text('متابعة واتساب'),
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
            StreamView<List<DepositRequest>>(
              stream: Db.instance.userDeposits(u.id),
              builder: (context, deps) {
                if (deps.isEmpty) {
                  return const EmptyView(text: 'لا توجد طلبات تغذية');
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: deps.length,
                  itemBuilder: (c, i) {
                    final d = deps[i];
                    final isRejected = d.status == TxnStatus.failed;
                    final reason = d.rejectionReason.isNotEmpty
                        ? d.rejectionReason
                        : d.adminNote;
                    return WhiteCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: .1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  d.displayNumber,
                                  style: const TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(d.methodName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15)),
                              ),
                              StatusChip(d.status),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'المبلغ: ${money(d.amount)} ${d.currency}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 15),
                          ),
                          const SizedBox(height: 3),
                          Text('رقم الإشعار / الحوالة: ${d.reference}'),
                          if (d.bankName.isNotEmpty)
                            Text('البنك: ${d.bankName}${d.bankAccountNumber.isNotEmpty ? ' (${d.bankAccountNumber})' : ''}'),
                          if (d.exchangeCompanyName.isNotEmpty)
                            Text('شركة الصرافة: ${d.exchangeCompanyName}'),
                          if (d.receiverName.isNotEmpty)
                            Text('المستلم: ${d.receiverName}'),
                          if (d.reviewedByName.isNotEmpty)
                            Text(
                              'المراجع: ${d.reviewedByName}',
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 12),
                            ),
                          if (reason.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.danger.withValues(alpha: .08),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: AppColors.danger
                                        .withValues(alpha: .35)),
                              ),
                              child: Text(
                                'سبب الرفض / ملاحظة الإدارة: $reason',
                                style: const TextStyle(
                                    color: AppColors.danger,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(fmtDate(d.createdAt),
                                  style: const TextStyle(
                                      color: AppColors.muted, fontSize: 12)),
                              if (isRejected)
                                TextButton.icon(
                                  onPressed: () =>
                                      push(context, const DepositScreen()),
                                  icon: const Icon(Icons.replay, size: 17),
                                  label: const Text('إعادة تقديم الطلب'),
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
          ],
        ),
      ),
    );
  }
}
