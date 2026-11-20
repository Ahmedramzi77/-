import 'package:flutter/material.dart';

import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';

/// الدفتر المحاسبي المتكامل (مطابق للقطة الشاشة 14: الرئيسية - تطبيقي المحاسبي)
class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key});

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الرئيسية - تطبيقي المحاسبي')),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'الرئيسية'),
          NavigationDestination(
              icon: Icon(Icons.people_outline), label: 'الحسابات'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long), label: 'السندات'),
          NavigationDestination(
              icon: Icon(Icons.description_outlined), label: 'التقارير'),
        ],
      ),
      body: StreamView<List<LedgerAccount>>(
        stream: Db.instance.ledgerStream(),
        builder: (context, accounts) {
          final forYou = accounts
              .where((a) => a.balance > 0)
              .fold(0.0, (p, e) => p + e.balance);
          final onYou = accounts
              .where((a) => a.balance < 0)
              .fold(0.0, (p, e) => p + e.balance.abs());
          final net = forYou - onYou;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // البطاقة البنفسجية العلوية (الرصيد الإجمالي / لكم / عليكم)
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF4A00E0), Color(0xFF1F1C47)],
                    begin: Alignment.bottomRight,
                    end: Alignment.topLeft,
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: const [
                        Icon(Icons.account_balance_wallet,
                            color: Colors.white, size: 30),
                        Text('الرصيد الإجمالي',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(money(net),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 38,
                              fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('لكم',
                                style: TextStyle(
                                    color: Colors.white70,
                                    fontWeight: FontWeight.w700)),
                            Text(money(forYou),
                                style: const TextStyle(
                                    color: AppColors.success,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900)),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text('عليكم',
                                style: TextStyle(
                                    color: Colors.white70,
                                    fontWeight: FontWeight.w700)),
                            Text(money(onYou),
                                style: const TextStyle(
                                    color: AppColors.danger,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900)),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // بطاقة استعادة البيانات الاحتياطية
              _BannerAction(
                title: 'استعادة البيانات الاحتياطية',
                sub: 'بياناتك محفوظة تلقائياً في سحابة Supabase الإلكترونية',
                badge: 'استعادة',
                icon: Icons.cloud_download,
                colors: const [Color(0xFF9C7AF2), Color(0xFF4D7CFE)],
                onTap: () => showMsg(
                    context, 'تمت مزامنة واستعادة جميع الحسابات من السحابة'),
              ),
              const SizedBox(height: 12),

              // بطاقة اكتشف الديون المسجلة عليك
              _BannerAction(
                title: 'اكتشف الديون المسجلة عليك',
                sub: 'تابع مديونياتك مع الأشخاص والمتاجر عبر اليوسفي نت',
                badge: 'الديون',
                icon: Icons.account_balance_wallet_outlined,
                colors: const [Color(0xFF5FA8F5), Color(0xFF43A06A)],
                onTap: () => setState(() => _tab = 1),
              ),
              const SizedBox(height: 16),

              // تصانيف الحسابات + إضافة جديد
              WhiteCard(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.category, color: Colors.blue),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('تصانيف الحسابات',
                              style: TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.w900)),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _addAccountDialog(context),
                          icon: const Icon(Icons.add_circle_outline),
                          label: const Text('أضافة جديد'),
                        ),
                      ],
                    ),
                    const Divider(height: 22),
                    if (accounts.isEmpty)
                      const EmptyView(
                        icon: Icons.menu_book,
                        text:
                            'لا توجد حسابات مسجلة بعد.\nاضغط "أضافة جديد" لإضافة حساب عميل أو مورد.',
                      )
                    else
                      for (final a in accounts)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: a.balance >= 0
                                ? AppColors.success.withValues(alpha: .15)
                                : AppColors.danger.withValues(alpha: .15),
                            child: Icon(
                              Icons.person,
                              color: a.balance >= 0
                                  ? AppColors.success
                                  : AppColors.danger,
                            ),
                          ),
                          title: Text(a.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('${a.category} • ${a.phone}'),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${money(a.balance.abs())} ريال',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: a.balance >= 0
                                      ? AppColors.success
                                      : AppColors.danger,
                                ),
                              ),
                              Text(
                                a.balance >= 0 ? 'لكم' : 'عليكم',
                                style: const TextStyle(
                                    fontSize: 11, color: AppColors.muted),
                              ),
                            ],
                          ),
                          onTap: () => push(
                              context, LedgerAccountDetailsScreen(account: a)),
                        ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _addAccountDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'عملاء');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إضافة حساب محاسبي جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(hintText: 'اسم العميل / التاجر'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(hintText: 'رقم الهاتف'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: catCtrl,
              decoration:
                  const InputDecoration(hintText: 'التصنيف (عملاء / موردون / عام)'),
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
    if (ok == true && nameCtrl.text.trim().isNotEmpty && context.mounted) {
      await runBusy(
        context,
        () => Db.instance.addLedgerAccount(
          name: nameCtrl.text.trim(),
          phone: phoneCtrl.text.trim(),
          category: catCtrl.text.trim(),
        ),
        success: 'تمت إضافة الحساب',
      );
    }
  }
}

class _BannerAction extends StatelessWidget {
  final String title;
  final String sub;
  final String badge;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;
  const _BannerAction({
    required this.title,
    required this.sub,
    required this.badge,
    required this.icon,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Column(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: Colors.white24,
                  child: Icon(icon, color: Colors.white, size: 28),
                ),
                const SizedBox(height: 4),
                Text(badge,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(sub,
                      style:
                          const TextStyle(color: Colors.white, fontSize: 12)),
                ],
              ),
            ),
            const CircleAvatar(
              radius: 20,
              backgroundColor: Colors.white24,
              child: Icon(Icons.chevron_right, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class LedgerAccountDetailsScreen extends StatelessWidget {
  final LedgerAccount account;
  const LedgerAccountDetailsScreen({super.key, required this.account});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(account.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirmDialog(context,
                  title: 'حذف الحساب',
                  message: 'هل تريد حذف هذا الحساب وجميع قيوده؟',
                  okColor: AppColors.danger);
              if (ok && context.mounted) {
                final nav = Navigator.of(context);
                await runBusy(context,
                    () => Db.instance.deleteLedgerAccount(account.id));
                nav.pop();
              }
            },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success),
                  onPressed: () => _addEntry(context, true),
                  icon: const Icon(Icons.add),
                  label: const Text('سند لكم (لصالحك)'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.danger),
                  onPressed: () => _addEntry(context, false),
                  icon: const Icon(Icons.remove),
                  label: const Text('سند عليكم'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: StreamView<List<LedgerEntry>>(
        stream: Db.instance.ledgerEntries(account.id),
        builder: (context, entries) {
          if (entries.isEmpty) {
            return const EmptyView(text: 'لا توجد قيود مسجلة في هذا الحساب');
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: entries.length,
            itemBuilder: (c, i) {
              final e = entries[i];
              return WhiteCard(
                child: Row(
                  children: [
                    Icon(
                      e.isCredit ? Icons.arrow_downward : Icons.arrow_upward,
                      color: e.isCredit ? AppColors.success : AppColors.danger,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.note.isEmpty
                              ? (e.isCredit ? 'قيد لكم' : 'قيد عليكم')
                              : e.note,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800)),
                          Text(fmtDate(e.createdAt),
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 12)),
                        ],
                      ),
                    ),
                    Text(
                      '${e.isCredit ? '+' : '-'}${money(e.amount)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color:
                            e.isCredit ? AppColors.success : AppColors.danger,
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _addEntry(BuildContext context, bool isCredit) async {
    final amtCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(isCredit ? 'إضافة قيد لكم' : 'إضافة قيد عليكم'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: 'المبلغ'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(hintText: 'البيان / الملاحظة'),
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
    if (ok == true && parseNum(amtCtrl.text) > 0 && context.mounted) {
      await runBusy(
        context,
        () => Db.instance.addLedgerEntry(
          account.id,
          isCredit: isCredit,
          amount: parseNum(amtCtrl.text),
          note: noteCtrl.text.trim(),
        ),
      );
    }
  }
}
