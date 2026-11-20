import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';

/// شاشة إدارة قنوات التغذية اليدوية (للمدير / من لديه صلاحية التغذية):
/// - التحكم في طرق التغذية (تفعيل/إيقاف حوالة مالية أو إيداع بنكي + إلزامية الإيصال)
/// - إدارة البنوك والحسابات البنكية متعددة العملات (YER / SAR / USD)
/// - إدارة شركات الصرافة
/// - إدارة بيانات المستلمين
class AdminDepositChannelsScreen extends StatelessWidget {
  const AdminDepositChannelsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final u = context.watch<AuthService>().user!;
    final canManage = u.isAdmin || u.adminCan(AdminPerms.deposits);
    if (!canManage) {
      return const Scaffold(
        body: EmptyView(text: 'ليس لديك صلاحية إدارة طرق وحسابات التغذية'),
      );
    }

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة طرق وحسابات التغذية'),
          bottom: const TabBar(
            isScrollable: true,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: AppColors.yellow,
            tabs: [
              Tab(text: 'طرق التغذية'),
              Tab(text: 'البنوك والحسابات'),
              Tab(text: 'شركات الصرافة'),
              Tab(text: 'المستلمون'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _MethodsTab(),
            _BanksTab(),
            _ExchangesTab(),
            _ReceiversTab(),
          ],
        ),
      ),
    );
  }
}

class _MethodsTab extends StatelessWidget {
  const _MethodsTab();

  @override
  Widget build(BuildContext context) {
    return StreamView<List<DepositMethodSetting>>(
      stream: Db.instance.depositMethodSettingsStream(),
      builder: (context, list) {
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            WhiteCard(
              margin: const EdgeInsets.only(bottom: 10),
              child: const Text(
                'تم إيقاف طرق التغذية التلقائية نهائياً. تتحكم هذه الشاشة بطرق التغذية اليدوية الموثّقة بالإيصال فقط.',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
            ),
            for (final m in list)
              WhiteCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          m.id == 'transfer'
                              ? Icons.send_to_mobile
                              : Icons.account_balance,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16)),
                              if (m.description.isNotEmpty)
                                Text(m.description,
                                    style: const TextStyle(
                                        fontSize: 12, color: AppColors.muted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 18),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('تفعيل هذه الطريقة للعملاء'),
                      value: m.active,
                      onChanged: (v) => runBusy(
                        context,
                        () => Db.instance.saveDepositMethodSetting(
                          DepositMethodSetting(
                            id: m.id,
                            name: m.name,
                            description: m.description,
                            active: v,
                            requiresReceipt: m.requiresReceipt,
                            sortOrder: m.sortOrder,
                          ),
                        ),
                        success: v ? 'تم التفعيل' : 'تم الإيقاف',
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('إلزام إرفاق صورة الإيصال'),
                      value: m.requiresReceipt,
                      onChanged: (v) => runBusy(
                        context,
                        () => Db.instance.saveDepositMethodSetting(
                          DepositMethodSetting(
                            id: m.id,
                            name: m.name,
                            description: m.description,
                            active: m.active,
                            requiresReceipt: v,
                            sortOrder: m.sortOrder,
                          ),
                        ),
                        success: 'تم تحديث إعداد الإيصال',
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _BanksTab extends StatelessWidget {
  const _BanksTab();

  @override
  Widget build(BuildContext context) {
    return StreamView<List<DepositBank>>(
      stream: Db.instance.depositBanksStream(),
      builder: (context, banks) {
        return StreamBuilder<List<DepositBankAccount>>(
          stream: Db.instance.depositBankAccountsStream(),
          builder: (context, accSnap) {
            final accounts = accSnap.data ?? const [];
            return Scaffold(
              floatingActionButton: FloatingActionButton.extended(
                onPressed: () => _editBank(context, null),
                icon: const Icon(Icons.add),
                label: const Text('إضافة بنك'),
              ),
              body: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 80),
                children: [
                  for (final b in banks)
                    WhiteCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.account_balance,
                                  color: AppColors.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(b.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 15)),
                                    if (b.specialNumber.isNotEmpty)
                                      Text('الرقم المميز: ${b.specialNumber}',
                                          style: const TextStyle(
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12)),
                                  ],
                                ),
                              ),
                              Switch(
                                value: b.active,
                                onChanged: (v) => runBusy(
                                  context,
                                  () => Db.instance.saveDepositBank(
                                    DepositBank(
                                      id: b.id,
                                      name: b.name,
                                      shortCode: b.shortCode,
                                      specialNumber: b.specialNumber,
                                      note: b.note,
                                      active: v,
                                      sortOrder: b.sortOrder,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'تعديل البنك',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => _editBank(context, b),
                              ),
                            ],
                          ),
                          const Divider(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('الحسابات البنكية المرتبطة',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13)),
                              TextButton.icon(
                                onPressed: () =>
                                    _editAccount(context, b.id, null),
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('حساب جديد'),
                              ),
                            ],
                          ),
                          for (final a
                              in accounts.where((x) => x.bankId == b.id))
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '${a.currency} • ${a.accountNumber}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                '${a.accountName}${a.accountRegion != 'all' ? ' (${a.accountRegion == 'south' ? 'جنوب' : 'شمال'})' : ''}',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Switch(
                                    value: a.active,
                                    onChanged: (v) => runBusy(
                                      context,
                                      () => Db.instance.saveDepositBankAccount(
                                        DepositBankAccount(
                                          id: a.id,
                                          bankId: a.bankId,
                                          accountNumber: a.accountNumber,
                                          accountName: a.accountName,
                                          currency: a.currency,
                                          currencyLabel: a.currencyLabel,
                                          accountRegion: a.accountRegion,
                                          branch: a.branch,
                                          active: v,
                                          sortOrder: a.sortOrder,
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined,
                                        size: 20),
                                    onPressed: () =>
                                        _editAccount(context, b.id, a),
                                  ),
                                ],
                              ),
                            ),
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

  Future<void> _editBank(BuildContext context, DepositBank? b) async {
    final name = TextEditingController(text: b?.name ?? '');
    final special = TextEditingController(text: b?.specialNumber ?? '');
    final note = TextEditingController(text: b?.note ?? '');
    final sort = TextEditingController(text: '${b?.sortOrder ?? 10}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(b == null ? 'إضافة بنك جديد' : 'تعديل البنك'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppField(controller: name, label: 'اسم البنك', icon: Icons.account_balance),
              AppField(controller: special, label: 'الرقم المميز (اختياري)', icon: Icons.star_outline),
              AppField(controller: note, label: 'ملاحظة', icon: Icons.notes),
              AppField(controller: sort, label: 'الترتيب', icon: Icons.sort, keyboard: TextInputType.number),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (name.text.trim().isEmpty) return;
    await runBusy(
      context,
      () => Db.instance.saveDepositBank(
        DepositBank(
          id: b?.id ?? '',
          name: name.text.trim(),
          shortCode: b?.shortCode ?? '',
          specialNumber: toEnDigits(special.text.trim()),
          note: note.text.trim(),
          active: b?.active ?? true,
          sortOrder: int.tryParse(toEnDigits(sort.text)) ?? 10,
        ),
        isNew: b == null,
      ),
      success: 'تم حفظ بيانات البنك',
    );
  }

  Future<void> _editAccount(
      BuildContext context, String bankId, DepositBankAccount? a) async {
    final accNo = TextEditingController(text: a?.accountNumber ?? '');
    final accName = TextEditingController(
        text: a?.accountName ?? 'أحمد رمزي رشاد أحمد طربوش');
    String curr = a?.currency ?? 'YER';
    String accRegion = a?.accountRegion ?? 'all';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: Text(a == null ? 'إضافة حساب بنكي' : 'تعديل الحساب البنكي'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppField(controller: accNo, label: 'رقم الحساب', icon: Icons.numbers),
                AppField(controller: accName, label: 'اسم صاحب الحساب', icon: Icons.person),
                const Text('العملة', style: TextStyle(fontWeight: FontWeight.w700)),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final item in const ['YER', 'SAR', 'USD'])
                      ChoiceChip(
                        label: Text(item),
                        selected: curr == item,
                        onSelected: (_) => setD(() => curr = item),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('نطاق الظهور', style: TextStyle(fontWeight: FontWeight.w700)),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final rg in const [
                      ('all', 'الجميع'),
                      ('south', 'الجنوب'),
                      ('north', 'الشمال'),
                    ])
                      ChoiceChip(
                        label: Text(rg.$2),
                        selected: accRegion == rg.$1,
                        onSelected: (_) => setD(() => accRegion = rg.$1),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    if (accNo.text.trim().isEmpty || accName.text.trim().isEmpty) return;
    final currLbl = switch (curr) {
      'SAR' => 'ريال سعودي (SAR)',
      'USD' => 'دولار أمريكي (USD)',
      _ => 'ريال يمني (YER)',
    };
    await runBusy(
      context,
      () => Db.instance.saveDepositBankAccount(
        DepositBankAccount(
          id: a?.id ?? '',
          bankId: bankId,
          accountNumber: toEnDigits(accNo.text.trim()),
          accountName: accName.text.trim(),
          currency: curr,
          currencyLabel: currLbl,
          accountRegion: accRegion,
          active: a?.active ?? true,
          sortOrder: a?.sortOrder ?? 10,
        ),
        isNew: a == null,
      ),
      success: 'تم حفظ الحساب البنكي',
    );
  }
}

class _ExchangesTab extends StatelessWidget {
  const _ExchangesTab();

  @override
  Widget build(BuildContext context) {
    return StreamView<List<ExchangeCompany>>(
      stream: Db.instance.exchangeCompaniesStream(),
      builder: (context, list) {
        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(context, null),
            icon: const Icon(Icons.add),
            label: const Text('إضافة صرافة'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 80),
            children: [
              for (final ex in list)
                WhiteCard(
                  child: Row(
                    children: [
                      const Icon(Icons.currency_exchange,
                          color: AppColors.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(ex.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 15)),
                            if (ex.phone.isNotEmpty)
                              Text(ex.phone,
                                  style: const TextStyle(
                                      fontSize: 12, color: AppColors.muted)),
                          ],
                        ),
                      ),
                      Switch(
                        value: ex.active,
                        onChanged: (v) => runBusy(
                          context,
                          () => Db.instance.saveExchangeCompany(
                            ExchangeCompany(
                              id: ex.id,
                              name: ex.name,
                              phone: ex.phone,
                              note: ex.note,
                              active: v,
                              sortOrder: ex.sortOrder,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _edit(context, ex),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _edit(BuildContext context, ExchangeCompany? ex) async {
    final name = TextEditingController(text: ex?.name ?? '');
    final phone = TextEditingController(text: ex?.phone ?? '');
    final note = TextEditingController(text: ex?.note ?? '');
    final sort = TextEditingController(text: '${ex?.sortOrder ?? 10}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(ex == null ? 'إضافة شركة صرافة' : 'تعديل شركة الصرافة'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppField(controller: name, label: 'اسم شركة الصرافة', icon: Icons.business),
              AppField(controller: phone, label: 'الهاتف (اختياري)', icon: Icons.phone),
              AppField(controller: note, label: 'ملاحظة', icon: Icons.notes),
              AppField(controller: sort, label: 'الترتيب', icon: Icons.sort, keyboard: TextInputType.number),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || !context.mounted || name.text.trim().isEmpty) return;
    await runBusy(
      context,
      () => Db.instance.saveExchangeCompany(
        ExchangeCompany(
          id: ex?.id ?? '',
          name: name.text.trim(),
          phone: normalizePhone(phone.text),
          note: note.text.trim(),
          active: ex?.active ?? true,
          sortOrder: int.tryParse(toEnDigits(sort.text)) ?? 10,
        ),
        isNew: ex == null,
      ),
      success: 'تم حفظ شركة الصرافة',
    );
  }
}

class _ReceiversTab extends StatelessWidget {
  const _ReceiversTab();

  @override
  Widget build(BuildContext context) {
    return StreamView<List<TransferReceiver>>(
      stream: Db.instance.transferReceiversStream(),
      builder: (context, list) {
        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(context, null),
            icon: const Icon(Icons.add),
            label: const Text('إضافة مستلم'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 80),
            children: [
              for (final r in list)
                WhiteCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.person_pin,
                              color: AppColors.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(r.fullName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 15)),
                          ),
                          Switch(
                            value: r.active,
                            onChanged: (v) => runBusy(
                              context,
                              () => Db.instance.saveTransferReceiver(
                                TransferReceiver(
                                  id: r.id,
                                  fullName: r.fullName,
                                  phone: r.phone,
                                  phoneAlt: r.phoneAlt,
                                  city: r.city,
                                  note: r.note,
                                  isDefault: r.isDefault,
                                  active: v,
                                  sortOrder: r.sortOrder,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _edit(context, r),
                          ),
                        ],
                      ),
                      Text('رقم 1: ${r.phone}'),
                      if (r.phoneAlt.isNotEmpty) Text('رقم 2: ${r.phoneAlt}'),
                      if (r.isDefault)
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text('المستلم الافتراضي',
                              style: TextStyle(
                                  color: AppColors.success,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12)),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _edit(BuildContext context, TransferReceiver? r) async {
    final name = TextEditingController(text: r?.fullName ?? '');
    final phone = TextEditingController(text: r?.phone ?? '');
    final phoneAlt = TextEditingController(text: r?.phoneAlt ?? '');
    final note = TextEditingController(text: r?.note ?? '');
    bool isDef = r?.isDefault ?? true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: Text(r == null ? 'إضافة مستلم حوالات' : 'تعديل بيانات المستلم'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppField(controller: name, label: 'الاسم الكامل للمستلم', icon: Icons.person),
                AppField(controller: phone, label: 'رقم الهاتف الأساسي', icon: Icons.phone, keyboard: TextInputType.phone),
                AppField(controller: phoneAlt, label: 'رقم هاتف إضافي (اختياري)', icon: Icons.phone_android, keyboard: TextInputType.phone),
                AppField(controller: note, label: 'ملاحظة', icon: Icons.notes),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تعيين كمستلم افتراضي'),
                  value: isDef,
                  onChanged: (v) => setD(() => isDef = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    if (name.text.trim().isEmpty || phone.text.trim().isEmpty) return;
    await runBusy(
      context,
      () => Db.instance.saveTransferReceiver(
        TransferReceiver(
          id: r?.id ?? '',
          fullName: name.text.trim(),
          phone: normalizePhone(phone.text),
          phoneAlt: normalizePhone(phoneAlt.text),
          note: note.text.trim(),
          isDefault: isDef,
          active: r?.active ?? true,
          sortOrder: r?.sortOrder ?? 10,
        ),
        isNew: r == null,
      ),
      success: 'تم حفظ بيانات المستلم',
    );
  }
}
