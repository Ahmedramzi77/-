import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/pricing.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';
import '../auth/auth_gate.dart';

/// تبويب حسابي: بيانات الحساب + الصلاحيات + العمولة
class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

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
            title: const Text('حسابي'),
            automaticallyImplyLeading: false,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          // بطاقة الملف الشخصي المتدرجة (مطابقة لصنعاء كاش)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            decoration: BoxDecoration(
              gradient: AppColors.cardGradient,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: .25),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                      color: Colors.white, shape: BoxShape.circle),
                  child: const CircleAvatar(
                    radius: 44,
                    backgroundColor: Color(0xFF5BC0E8),
                    child: Icon(Icons.person, size: 58, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  u.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18.5,
                      fontWeight: FontWeight.w900),
                ),
                Text(
                  '${Roles.label(u.role)} • ${u.activity}',
                  style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'رقم حسابي: ${u.accountNumber}',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.phone_android,
                        color: Colors.white70, size: 15),
                    const SizedBox(width: 4),
                    Text(u.phone,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700)),
                    if (u.address.isNotEmpty) ...[
                      const Text('  •  ',
                          style: TextStyle(color: Colors.white70)),
                      Flexible(
                        child: Text(u.address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: _Action(
                  icon: Icons.lock_reset,
                  label: 'تحديث كلمة السر',
                  onTap: () => _changePassword(context)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Action(
                  icon: Icons.logout,
                  label: 'تسجيل خروج',
                  color: AppColors.danger,
                  onTap: () => logoutConfirm(context)),
            ),
          ]),
          WhiteCard(
            margin: const EdgeInsets.only(top: 14, bottom: 8),
            child: Row(children: [
              const Icon(Icons.percent, color: AppColors.primary),
              const SizedBox(width: 10),
              const Expanded(
                  child: Text('نسبة العمولة (خصم على كل عملية)',
                      style: TextStyle(fontWeight: FontWeight.w700))),
              Text('${u.commissionRate}%',
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: AppColors.success)),
            ]),
          ),
          StreamBuilder<List<ExchangeRate>>(
            stream: Db.instance.exchangeRatesStream(),
            builder: (context, rs) {
              final cfg = PricingConfig.fromRates(rs.data ?? const []);
              final isSouth = u.region == 'south' || u.isNewCurrency;
              final convTxt = cfg.effectiveConversionRate.toStringAsFixed(2);
              final ratioLabel = isSouth ? '× $convTxt' : '× 1.00 (أساسي)';
              final yemenMobileLabel =
                  isSouth ? '0 % (جنوب) / × $convTxt (شمال)' : '0 % (سعر موحد)';
              final rateItems = [
                ('yemen_mobile', 'يمن موبايل', yemenMobileLabel, 0xFFB20042),
                ('you', 'YOU', ratioLabel, 0xFFF8C600),
                ('sabafon', 'سبأفون', ratioLabel, 0xFF004D99),
                ('y', 'واي', ratioLabel, 0xFF6D35A1),
                ('yemen_net', 'الإنترنت الأرضي', ratioLabel, 0xFF302C81),
                ('landline', 'الهاتف الثابت', ratioLabel, 0xFFE67E22),
              ];
              return Column(
                children: [
                  WhiteCard(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isSouth ? Icons.south_east : Icons.north_east,
                              color: isSouth ? Colors.teal : AppColors.primary,
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'نطاق الحساب والعملة المعتمدة',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: (isSouth
                                        ? Colors.teal
                                        : AppColors.primary)
                                    .withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                isSouth
                                    ? 'حساب الجنوب (ريال جديد)'
                                    : 'حساب الشمال (ريال قديم)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: isSouth
                                      ? Colors.teal.shade700
                                      : AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        InfoRow('نوع الحساب', isSouth ? 'جنوب' : 'شمال'),
                        InfoRow('العملة', u.currencyLabel),
                        InfoRow(
                          'البوابة المعتمدة',
                          isSouth
                              ? 'بوابة الجنوب (+ البوابة الشمالية عند التحويل)'
                              : 'بوابة الشمال فقط',
                        ),
                        InfoRow(
                          'معامل التحويل الحالي',
                          '1 ريال قديم = $convTxt ريال جديد',
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.blueGrey.withValues(alpha: .07),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.lock_outline,
                                  size: 16, color: AppColors.muted),
                              SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'تحديد وتعديل نوع الحساب والعملة من صلاحيات المدير فقط ويُطبّق تلقائياً على كامل النظام.',
                                  style: TextStyle(
                                      fontSize: 11, color: AppColors.muted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  WhiteCard(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.percent_rounded,
                                color: AppColors.primary),
                            const SizedBox(width: 8),
                            const Text('قواعد ومعاملات التسديدات',
                                style: TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w900)),
                            const Spacer(),
                            Text(
                              '1 ر.س: ${isSouth ? cfg.southSar.toStringAsFixed(1) : cfg.northSar.toStringAsFixed(0)}',
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: 3,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: .86,
                      children: [
                        for (final item in rateItems)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFAFAFC),
                              borderRadius: BorderRadius.circular(14),
                              border:
                                  Border.all(color: const Color(0xFFEEEEF2)),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                LetterLogo(
                                  text: item.$2,
                                  color: Color(item.$4),
                                  size: 42,
                                  providerId: item.$1,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  item.$2,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.softPrimary,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    item.$3,
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                      color: AppColors.primaryDark,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          if (u.parentName != null)
            WhiteCard(
              margin: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                const Icon(Icons.account_tree, color: AppColors.primary),
                const SizedBox(width: 10),
                Text('تابع للوكيل: ${u.parentName}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          const SectionTitle('الصلاحيات'),
          WhiteCard(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.zero,
            child: Column(children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: const Row(children: [
                  Expanded(
                      flex: 5,
                      child: Text('الصلاحية',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800))),
                  Expanded(
                      flex: 2,
                      child: Text('الحالة',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800))),
                  Expanded(
                      flex: 2,
                      child: Text('توضيح',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800))),
                ]),
              ),
              for (final e in Perms.labels.entries)
                Container(
                  color: Perms.labels.keys.toList().indexOf(e.key).isEven
                      ? Colors.white
                      : const Color(0xFFFDF7F8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Row(children: [
                    Expanded(
                        flex: 5,
                        child: Text(e.value,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700))),
                    Expanded(
                      flex: 2,
                      child: Icon(
                          u.can(e.key) ? Icons.check_circle : Icons.block,
                          color: u.can(e.key)
                              ? AppColors.success
                              : AppColors.danger),
                    ),
                    Expanded(
                      flex: 2,
                      child: IconButton(
                        icon: const Icon(Icons.info_outline,
                            color: AppColors.primary),
                        onPressed: () => showDialog(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: Text(e.value),
                            content: Text(Perms.descriptions[e.key] ?? ''),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(c),
                                  child: const Text('حسناً'))
                            ],
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
            ]),
          ),
        ],
      ),
    );
  }

  Future<void> _changePassword(BuildContext context) async {
    final cur = TextEditingController();
    final n1 = TextEditingController();
    final n2 = TextEditingController();
    final auth = context.read<AuthService>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تحديث كلمة السر'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: cur,
              obscureText: true,
              decoration: const InputDecoration(hintText: 'كلمة السر الحالية')),
          const SizedBox(height: 10),
          TextField(
              controller: n1,
              obscureText: true,
              decoration: const InputDecoration(hintText: 'كلمة السر الجديدة')),
          const SizedBox(height: 10),
          TextField(
              controller: n2,
              obscureText: true,
              decoration: const InputDecoration(hintText: 'تأكيد كلمة السر')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تحديث')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (n1.text.length < 6 || n1.text != n2.text) {
      showMsg(context, 'كلمة السر الجديدة غير صالحة أو غير متطابقة', error: true);
      return;
    }
    await runBusy(context, () => auth.changePassword(cur.text, n1.text),
        success: 'تم تحديث كلمة السر');
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  const _Action(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.color = AppColors.primary});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .08), blurRadius: 8)],
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Flexible(
                child: Text(label,
                    style: TextStyle(color: color, fontWeight: FontWeight.w800))),
          ]),
        ),
      );
}

// لتفادي تحذير الاستيراد غير المستخدم في بعض الإصدارات
// ignore: unused_element
void _unused(BuildContext c) => push(c, const SizedBox());
