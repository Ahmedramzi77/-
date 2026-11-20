import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';

/// شاشة صاحب الشبكة (معرض شبكاتي / إدارة الشبكات):
/// يضيف صاحب الشبكة شبكته وفئات الكروت ويدخل أكواد الكروت،
/// وعندما يشتري أي عميل كرتاً يُضاف سعره تلقائياً لرصيد صاحب الشبكة.
class WifiOwnerScreen extends StatelessWidget {
  final bool adminMode;
  const WifiOwnerScreen({super.key, this.adminMode = false});

  @override
  Widget build(BuildContext context) {
    final u = context.watch<AuthService>().user!;
    final stream = adminMode || u.adminCan(AdminPerms.catalog)
        ? Db.instance.wifiStream(onlyActive: false)
        : Db.instance.myNetworks();

    return Scaffold(
      appBar: AppBar(
        title: Text(adminMode ? 'إدارة جميع شبكات الواي فاي' : 'شبكاتي وكروتي'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => push(context, _EditNetworkScreen(owner: u)),
        icon: const Icon(Icons.add),
        label: const Text('إضافة شبكة جديدة'),
      ),
      body: StreamView<List<WifiNetwork>>(
        stream: stream,
        builder: (context, nets) {
          if (nets.isEmpty) {
            return const EmptyView(
              icon: Icons.router,
              text:
                  'لم تقم بإضافة أي شبكة بعد.\nاضغط "إضافة شبكة جديدة" لإضافة شبكتك ورفع الكروت.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: nets.length,
            itemBuilder: (c, i) {
              final n = nets[i];
              return WhiteCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: AppColors.primary,
                          child: Icon(Icons.router, color: Colors.white),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(n.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16)),
                              Text(
                                'المالك: ${n.ownerName} (حساب #${n.ownerAccount})',
                                style: const TextStyle(
                                    color: AppColors.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit, color: AppColors.primary),
                          onPressed: () => push(context,
                              _EditNetworkScreen(owner: u, existing: n)),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final cat in n.categories)
                          ActionChip(
                            avatar: const Icon(Icons.add_card, size: 18),
                            label: Text(
                                '${cat.name} (${money(cat.price)} ريال) - إدخال كروت'),
                            onPressed: () =>
                                _addCardsDialog(context, n, cat),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () =>
                            push(context, _NetworkCardsScreen(network: n)),
                        icon: const Icon(Icons.inventory_2_outlined, size: 18),
                        label: const Text('عرض المخزون والكروت المباعة'),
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

  Future<void> _addCardsDialog(
      BuildContext context, WifiNetwork net, WifiCategory cat) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('إدخال كروت: ${cat.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'الشبكة: ${net.name}\nسعر الكرت: ${money(cat.price)} ريال (يُضاف لرصيدك تلقائياً عند شراء العميل)',
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              maxLines: 6,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                hintText: 'أدخل أرقام الكروت (كل كرت في سطر مستقل)\n11223344\n55667788',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('حفظ الكروت')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final codes = ctrl.text
        .split(RegExp(r'[\r\n,;\s]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (codes.isEmpty) {
      showMsg(context, 'لم تدخل أي أرقام كروت', error: true);
      return;
    }
    final count = await runBusyValue(
      context,
      () => Db.instance.addWifiCards(net.id, cat.id, codes),
    );
    if (count != null && context.mounted) {
      showMsg(context, 'تمت إضافة $count كرت بنجاح إلى المخزون');
    }
  }
}

class _EditNetworkScreen extends StatefulWidget {
  final AppUser owner;
  final WifiNetwork? existing;
  const _EditNetworkScreen({required this.owner, this.existing});

  @override
  State<_EditNetworkScreen> createState() => _EditNetworkScreenState();
}

class _EditNetworkScreenState extends State<_EditNetworkScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _loc;
  late final TextEditingController _phone;
  late final TextEditingController _ownerAcc;
  late List<WifiCategory> _cats;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _loc = TextEditingController(text: e?.location ?? '');
    _phone = TextEditingController(text: e?.phone ?? widget.owner.phone);
    _ownerAcc = TextEditingController(
        text: '${e?.ownerAccount ?? widget.owner.accountNumber}');
    _active = e?.active ?? true;
    _cats = List<WifiCategory>.from(e?.categories ??
        [
          WifiCategory(id: 'c100', name: 'كرت 100 ريال', price: 100),
          WifiCategory(id: 'c200', name: 'كرت 200 ريال', price: 200),
          WifiCategory(id: 'c500', name: 'كرت 500 ريال', price: 500),
        ]);
  }

  Future<void> _addCategory() async {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إضافة فئة كرت'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration:
                  const InputDecoration(hintText: 'اسم الفئة (مثال: كرت 300 ريال)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: 'السعر بالريال'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('إضافة')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      final p = parseNum(priceCtrl.text);
      if (p > 0) {
        setState(() {
          _cats.add(WifiCategory(
            id: 'c_${DateTime.now().millisecondsSinceEpoch}',
            name: nameCtrl.text.trim(),
            price: p,
          ));
        });
      }
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_cats.isEmpty) {
      showMsg(context, 'أضف فئة كرت واحدة على الأقل', error: true);
      return;
    }
    String ownerId = widget.existing?.ownerId ?? widget.owner.id;
    String ownerName = widget.existing?.ownerName ?? widget.owner.name;
    int ownerAcc =
        widget.existing?.ownerAccount ?? widget.owner.accountNumber;

    if (widget.owner.adminCan(AdminPerms.catalog)) {
      final accNo = int.tryParse(toEnDigits(_ownerAcc.text.trim()));
      if (accNo != null && accNo != ownerAcc) {
        final found = await Db.instance.findUserByAccount(accNo);
        if (found == null) {
          if (mounted) {
            showMsg(context, 'رقم حساب صاحب الشبكة غير موجود', error: true);
          }
          return;
        }
        ownerId = found.id;
        ownerName = found.name;
        ownerAcc = found.accountNumber;
      }
    }

    final net = WifiNetwork(
      id: widget.existing?.id ?? '',
      number: widget.existing?.number ?? 0,
      name: _name.text.trim(),
      location: _loc.text.trim(),
      phone: normalizePhone(_phone.text),
      ownerId: ownerId,
      ownerName: ownerName,
      ownerAccount: ownerAcc,
      active: _active,
      categories: _cats,
    );
    if (!mounted) return;
    final nav = Navigator.of(context);
    final res = await runBusy(
      context,
      () => Db.instance.saveNetwork(net, isNew: widget.existing == null),
      success: 'تم حفظ بيانات الشبكة',
    );
    if (res) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.owner.adminCan(AdminPerms.catalog);
    return Scaffold(
      appBar: AppBar(
        title: Text(
            widget.existing == null ? 'إضافة شبكة واي فاي' : 'تعديل الشبكة'),
        actions: [
          if (widget.existing != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await confirmDialog(context,
                    title: 'حذف الشبكة',
                    message: 'هل تريد حذف هذه الشبكة وكروتها؟',
                    okColor: AppColors.danger);
                if (ok && context.mounted) {
                  final nav = Navigator.of(context);
                  await runBusy(context,
                      () => Db.instance.deleteNetwork(widget.existing!.id));
                  nav.pop();
                }
              },
            ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AppField(
              controller: _name,
              label: 'اسم الشبكة',
              icon: Icons.wifi,
              validator: requiredV,
            ),
            AppField(
              controller: _loc,
              label: 'المنطقة / العنوان (مثال: تعز بني يوسف)',
              icon: Icons.location_on,
              validator: requiredV,
            ),
            AppField(
              controller: _phone,
              label: 'رقم هاتف صاحب الشبكة',
              icon: Icons.phone,
              keyboard: TextInputType.phone,
              validator: requiredV,
            ),
            if (isAdmin)
              AppField(
                controller: _ownerAcc,
                label: 'رقم حساب صاحب الشبكة (تُضاف له أرباح الكروت)',
                icon: Icons.account_box,
                keyboard: TextInputType.number,
                validator: requiredV,
              ),
            SwitchListTile(
              title: const Text('الشبكة مفعلة للعملاء'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            const DividerTitle('فئات الكروت وأسعارها'),
            for (final c in _cats)
              Card(
                child: ListTile(
                  title: Text(c.name,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${money(c.price)} ريال'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: AppColors.danger),
                    onPressed: () => setState(() => _cats.remove(c)),
                  ),
                ),
              ),
            OutlinedButton.icon(
              onPressed: _addCategory,
              icon: const Icon(Icons.add),
              label: const Text('إضافة فئة كرت جديدة'),
            ),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: _save, child: const Text('حفظ الشبكة')),
          ],
        ),
      ),
    );
  }
}

class _NetworkCardsScreen extends StatelessWidget {
  final WifiNetwork network;
  const _NetworkCardsScreen({required this.network});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('كروت ${network.name}')),
      body: StreamView<List<WifiCardItem>>(
        stream: Db.instance.networkCards(network.id),
        builder: (context, cards) {
          if (cards.isEmpty) {
            return const EmptyView(text: 'لا توجد كروت مضافة لهذه الشبكة');
          }
          final avail = cards.where((c) => !c.sold).length;
          final sold = cards.where((c) => c.sold).length;
          return Column(
            children: [
              WhiteCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Text('المتاح: $avail كرت',
                        style: const TextStyle(
                            color: AppColors.success,
                            fontWeight: FontWeight.w800)),
                    Text('المباع: $sold كرت',
                        style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: cards.length,
                  itemBuilder: (c, i) {
                    final card = cards[i];
                    return ListTile(
                      leading: Icon(
                        card.sold ? Icons.check_circle : Icons.credit_card,
                        color:
                            card.sold ? AppColors.success : AppColors.primary,
                      ),
                      title: Text(card.code,
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                      subtitle: Text(card.sold
                          ? '${card.categoryName} • مباع لـ ${card.soldToName ?? ''}'
                          : '${card.categoryName} • ${money(card.price)} ريال (متاح)'),
                      trailing: card.sold
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  color: AppColors.danger),
                              onPressed: () =>
                                  Db.instance.deleteCard(card.id),
                            ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
