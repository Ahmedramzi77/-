import 'package:flutter/material.dart';

import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';
import 'admin_gateway.dart';

/// إدارة الشركات والباقات (السداد التلقائي)
class AdminProvidersScreen extends StatelessWidget {
  const AdminProvidersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الشركات والباقات')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _editProvider(context, null),
        icon: const Icon(Icons.add),
        label: const Text('إضافة شركة'),
      ),
      body: StreamView<List<TelecomProvider>>(
        stream: Db.instance.providersStream(onlyActive: false),
        builder: (context, items) {
          if (items.isEmpty) return const EmptyView(text: 'لا توجد شركات');
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: items.length,
            itemBuilder: (c, i) {
              final p = items[i];
              return WhiteCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: LetterLogo(
                      text: p.shortName,
                      color: Color(p.color),
                      size: 48,
                      providerId: p.id),
                  title: Text(p.name,
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  subtitle: Text(
                      'البادئات: ${p.prefixes.join(", ")} • الحد الأدنى: ${money(p.minAmount)}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'ربط API',
                        icon: const Icon(Icons.link, color: AppColors.success),
                        onPressed: () =>
                            push(context, AdminGatewayScreen(provider: p)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit, color: AppColors.primary),
                        onPressed: () => _editProvider(context, p),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () =>
                      push(context, AdminPackagesScreen(provider: p)),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _editProvider(
      BuildContext context, TelecomProvider? existing) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final shortCtrl = TextEditingController(text: existing?.shortName ?? '');
    final prefCtrl =
        TextEditingController(text: existing?.prefixes.join(',') ?? '');
    final minCtrl =
        TextEditingController(text: '${existing?.minAmount ?? 100}');
    bool active = existing?.active ?? true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(existing == null ? 'إضافة شركة' : 'تعديل ${existing.name}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(hintText: 'اسم الشركة'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: shortCtrl,
                decoration: const InputDecoration(hintText: 'الاسم المختصر'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: prefCtrl,
                decoration:
                    const InputDecoration(hintText: 'بادئات الأرقام (مثال: 77,78)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: minCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(hintText: 'الحد الأدنى للسداد'),
              ),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () async {
                Navigator.pop(c, false);
                await runBusy(
                    context, () => Db.instance.deleteProvider(existing.id));
              },
              child: const Text('حذف',
                  style: TextStyle(color: AppColors.danger)),
            ),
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
      final p = TelecomProvider(
        id: existing?.id ?? 'prov_${DateTime.now().millisecondsSinceEpoch}',
        name: nameCtrl.text.trim(),
        shortName: shortCtrl.text.trim().isEmpty
            ? nameCtrl.text.trim()
            : shortCtrl.text.trim(),
        color: existing?.color ?? 0xFF4E406E,
        prefixes: prefCtrl.text
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
        allowCustomAmount: true,
        minAmount: parseNum(minCtrl.text) <= 0 ? 100 : parseNum(minCtrl.text),
        active: active,
        order: existing?.order ?? 10,
      );
      await runBusy(
          context, () => Db.instance.saveProvider(p, isNew: existing == null));
    }
  }
}

class AdminPackagesScreen extends StatelessWidget {
  final TelecomProvider provider;
  const AdminPackagesScreen({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('باقات ${provider.name}')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _editPkg(context, null),
        icon: const Icon(Icons.add),
        label: const Text('إضافة باقة'),
      ),
      body: StreamView<List<Package>>(
        stream: Db.instance.packagesStream(provider.id, onlyActive: false),
        builder: (context, pkgs) {
          if (pkgs.isEmpty) return const EmptyView(text: 'لا توجد باقات مضافة');
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: pkgs.length,
            itemBuilder: (c, i) {
              final pkg = pkgs[i];
              return WhiteCard(
                child: ListTile(
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(pkg.name,
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                decoration: pkg.active
                                    ? null
                                    : TextDecoration.lineThrough)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(pkg.category,
                            style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                  subtitle: Text(
                      'بيع: ${money(pkg.price)} • شراء: ${money(pkg.costPrice)} • ربح: ${money(pkg.profit)} (${pkg.profitPercent.toStringAsFixed(1)}%) • ${pkg.regionTarget == 'south' ? 'جنوب فقط' : pkg.regionTarget == 'north' ? 'شمال فقط' : 'عام'}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.edit, color: AppColors.primary),
                    onPressed: () => _editPkg(context, pkg),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _editPkg(BuildContext context, Package? existing) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final catCtrl =
        TextEditingController(text: existing?.category ?? 'باقات عامة');
    final costCtrl = TextEditingController(
        text: existing != null && existing.costPrice > 0
            ? '${existing.costPrice}'
            : '');
    final profitPctCtrl = TextEditingController(text: '6');
    final priceCtrl =
        TextEditingController(text: existing != null ? '${existing.price}' : '');
    final southPriceCtrl = TextEditingController(
        text: existing != null && existing.southPrice > 0
            ? '${existing.southPrice}'
            : '');
    // حاسبة SAR - يُدخل المشرف السعر بالريال السعودي وتُحسب الأسعار تلقائياً
    final sarCtrl = TextEditingController();
    // معدلات الصرف الافتراضية (يمكن تعديلها من إعدادات الصرف)
    const double northSarDefault = 140.0; // 1 SAR = 140 ريال قديم
    const double southSarDefault = 414.4; // 1 SAR = 414 ريال جديد
    final codeCtrl = TextEditingController(text: existing?.operatorCode ?? '');
    final dataCtrl = TextEditingController(text: existing?.dataInfo ?? '');
    final callsCtrl = TextEditingController(text: existing?.callsInfo ?? '');
    final smsCtrl = TextEditingController(text: existing?.smsInfo ?? '');
    final validCtrl =
        TextEditingController(text: existing?.validityInfo ?? '30 يوم');
    final ussdCtrl = TextEditingController(text: existing?.ussdCode ?? '');
    String kind = existing?.packageKind ?? 'package';
    String lineType = existing?.lineType ?? 'prepaid';
    String regionTarget = existing?.regionTarget ?? 'all';
    bool active = existing?.active ?? true;
    bool autoCalcPrice = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) {
          void recalc() {
            if (!autoCalcPrice) return;
            final cost = parseNum(costCtrl.text);
            final pct = parseNum(profitPctCtrl.text);
            if (cost > 0) {
              priceCtrl.text = (cost * (1 + pct / 100)).round().toString();
            }
          }

          return AlertDialog(
            title: Text(existing == null ? 'إضافة باقة' : 'تعديل الباقة'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(hintText: 'اسم الباقة')),
                  const SizedBox(height: 8),
                  TextField(
                      controller: catCtrl,
                      decoration: const InputDecoration(
                          hintText:
                              'القسم (مثال: باقات فورجي شمال / باقات السعر الموحد جنوووب)')),
                  const SizedBox(height: 8),
                  TextField(
                      controller: descCtrl,
                      decoration: const InputDecoration(hintText: 'وصف الباقة')),
                  const SizedBox(height: 8),
                  // ─── حاسبة SAR ────────────────────────────────
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F7FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBBDEFB)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('🔢 حاسبة الريال السعودي',
                            style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                color: Color(0xFF1565C0))),
                        const SizedBox(height: 6),
                        Row(children: [
                          Expanded(
                            child: TextField(
                              controller: sarCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              textDirection: TextDirection.ltr,
                              decoration: const InputDecoration(
                                hintText: 'السعر SAR',
                                isDense: true,
                                prefixIcon: Icon(Icons.currency_exchange, size: 18),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1565C0),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                            onPressed: () => setSt(() {
                              final sar = double.tryParse(sarCtrl.text.trim()) ?? 0;
                              if (sar > 0) {
                                // شمال: SAR × 140 = ريال قديم
                                final northPrice = (sar * northSarDefault).round();
                                // جنوب: SAR × 414.4 = ريال جديد
                                final southPrice = (sar * southSarDefault).round();
                                priceCtrl.text = '$northPrice';
                                southPriceCtrl.text = '$southPrice';
                                // تحديث كود الباقة بالسعر SAR إن كان فارغاً
                                if (codeCtrl.text.trim().isEmpty) {
                                  codeCtrl.text = '$sar';
                                }
                              }
                            }),
                            child: const Text('احسب', style: TextStyle(fontSize: 13)),
                          ),
                        ]),
                        const SizedBox(height: 4),
                        const Text(
                          'شمال: SAR × 140 ريال قديم  |  جنوب: SAR × 414 ريال جديد',
                          style: TextStyle(fontSize: 10, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  // ─── سعر الشراء والبيع ────────────────────────
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: costCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setSt(recalc),
                          decoration: const InputDecoration(
                              hintText: 'سعر الشراء (المورد)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              hintText: 'سعر الشمال (ريال قديم)'),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: autoCalcPrice,
                    onChanged: (v) => setSt(() {
                      autoCalcPrice = v;
                      recalc();
                    }),
                    title: const Text('حساب سعر البيع تلقائياً من نسبة الربح',
                        style: TextStyle(fontSize: 12)),
                  ),
                  if (autoCalcPrice)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: profitPctCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setSt(recalc),
                        decoration:
                            const InputDecoration(hintText: 'نسبة الربح %'),
                      ),
                    ),
                  TextField(
                    controller: southPriceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        hintText: 'سعر الجنوب / العملة الجديدة (اختياري)'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: codeCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                        hintText: 'كود الباقة عند الشركة (API)'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                            controller: dataCtrl,
                            decoration: const InputDecoration(
                                hintText: 'البيانات (مثال: 5 جيجا)')),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                            controller: callsCtrl,
                            decoration: const InputDecoration(
                                hintText: 'الدقائق (مثال: 300 دقيقة)')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                            controller: smsCtrl,
                            decoration: const InputDecoration(
                                hintText: 'الرسائل (مثال: 200 رسالة)')),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                            controller: validCtrl,
                            decoration: const InputDecoration(
                                hintText: 'الصلاحية (مثال: 30 يوم)')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: ussdCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                        hintText: 'كود التفعيل المختصر USSD (اختياري)'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: kind,
                    decoration: const InputDecoration(labelText: 'النوع'),
                    items: const [
                      DropdownMenuItem(
                          value: 'package', child: Text('باقة عادية')),
                      DropdownMenuItem(
                          value: 'instant', child: Text('فئة شحن فوري')),
                    ],
                    onChanged: (v) => setSt(() => kind = v ?? 'package'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: regionTarget,
                    decoration:
                        const InputDecoration(labelText: 'المنطقة المستهدفة'),
                    items: const [
                      DropdownMenuItem(
                          value: 'all', child: Text('الشمال والجنوب معاً')),
                      DropdownMenuItem(
                          value: 'north', child: Text('الشمال فقط (صنعاء)')),
                      DropdownMenuItem(
                          value: 'south',
                          child: Text('الجنوب فقط (عدن / السعر الموحد)')),
                    ],
                    onChanged: (v) => setSt(() => regionTarget = v ?? 'all'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: lineType,
                    decoration: const InputDecoration(labelText: 'نوع الخط'),
                    items: const [
                      DropdownMenuItem(
                          value: 'prepaid', child: Text('دفع مسبق')),
                      DropdownMenuItem(value: 'postpaid', child: Text('فوترة')),
                      DropdownMenuItem(
                          value: 'both', child: Text('دفع مسبق + فوترة')),
                    ],
                    onChanged: (v) => setSt(() => lineType = v ?? 'prepaid'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: active,
                    onChanged: (v) => setSt(() => active = v),
                    title: const Text('الباقة مفعّلة ومتاحة للعملاء'),
                  ),
                ],
              ),
            ),
            actions: [
              if (existing != null)
                TextButton(
                  onPressed: () async {
                    Navigator.pop(c, false);
                    await runBusy(
                        context, () => Db.instance.deletePackage(existing.id));
                  },
                  child: const Text('حذف',
                      style: TextStyle(color: AppColors.danger)),
                ),
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('إلغاء')),
              FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('حفظ')),
            ],
          );
        },
      ),
    );
    if (ok == true &&
        nameCtrl.text.trim().isNotEmpty &&
        parseNum(priceCtrl.text) > 0 &&
        context.mounted) {
      final pr = parseNum(priceCtrl.text);
      final cost = parseNum(costCtrl.text);
      final p = Package(
        id: existing?.id ?? 'pkg_${DateTime.now().millisecondsSinceEpoch}',
        providerId: provider.id,
        name: nameCtrl.text.trim(),
        description: descCtrl.text.trim(),
        price: pr,
        costPrice: cost > 0 ? cost : (pr * 0.94),
        southPrice: parseNum(southPriceCtrl.text),
        category:
            catCtrl.text.trim().isEmpty ? 'باقات عامة' : catCtrl.text.trim(),
        packageKind: kind,
        lineType: lineType,
        simType: existing?.simType ?? 'all',
        regionTarget: regionTarget,
        dataInfo: dataCtrl.text.trim(),
        callsInfo: callsCtrl.text.trim(),
        smsInfo: smsCtrl.text.trim(),
        validityInfo: validCtrl.text.trim(),
        ussdCode: ussdCtrl.text.trim(),
        active: active,
        operatorCode: codeCtrl.text.trim(),
      );
      await runBusy(
          context, () => Db.instance.savePackage(p, isNew: existing == null));
    }
  }
}

/// إدارة البرامج والألعاب وعروضها
class AdminProductsScreen extends StatefulWidget {
  const AdminProductsScreen({super.key});

  @override
  State<AdminProductsScreen> createState() => _AdminProductsScreenState();
}

class _AdminProductsScreenState extends State<AdminProductsScreen> {
  String _kind = 'app';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة البرامج والألعاب')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _editProduct(context, null),
        icon: const Icon(Icons.add),
        label: Text(_kind == 'app' ? 'إضافة برنامج' : 'إضافة لعبة'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('البرامج'),
                  selected: _kind == 'app',
                  onSelected: (_) => setState(() => _kind = 'app'),
                ),
                const SizedBox(width: 10),
                ChoiceChip(
                  label: const Text('معرض الألعاب'),
                  selected: _kind == 'game',
                  onSelected: (_) => setState(() => _kind = 'game'),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamView<List<Product>>(
              stream: Db.instance.productsStream(_kind, onlyActive: false),
              builder: (context, items) {
                if (items.isEmpty) return const EmptyView(text: 'لا توجد عناصر');
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final p = items[i];
                    return WhiteCard(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Color(p.color),
                          child: Icon(
                            p.kind == 'game'
                                ? Icons.sports_esports
                                : Icons.apps,
                            color: Colors.white,
                          ),
                        ),
                        title: Text(p.name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text(
                            'حقل المعرف: ${p.idLabel}${p.serviceCode.isNotEmpty ? ' • كود API: ${p.serviceCode}' : ''}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit,
                                  color: AppColors.primary),
                              onPressed: () => _editProduct(context, p),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                        onTap: () =>
                            push(context, AdminOffersScreen(product: p)),
                      ),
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

  Future<void> _editProduct(BuildContext context, Product? existing) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final labelCtrl =
        TextEditingController(text: existing?.idLabel ?? 'رقم الحساب / ID');
    final serviceCodeCtrl =
        TextEditingController(text: existing?.serviceCode ?? '');

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(existing == null ? 'إضافة عنصر' : 'تعديل ${existing.name}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameCtrl,
                  decoration:
                      const InputDecoration(hintText: 'اسم البرنامج / اللعبة')),
              const SizedBox(height: 10),
              TextField(
                  controller: labelCtrl,
                  decoration: const InputDecoration(
                      hintText: 'عنوان حقل المعرف (مثال: ID اللاعب)')),
              const SizedBox(height: 10),
              TextField(
                  controller: serviceCodeCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                      hintText:
                          'كود خدمة صنعاء كاش (مثل: pubg, freefire, appstore)')),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () async {
                Navigator.pop(c, false);
                await runBusy(
                    context, () => Db.instance.deleteProduct(existing.id));
              },
              child: const Text('حذف',
                  style: TextStyle(color: AppColors.danger)),
            ),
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
      final p = Product(
        id: existing?.id ?? 'prd_${DateTime.now().millisecondsSinceEpoch}',
        kind: existing?.kind ?? _kind,
        name: nameCtrl.text.trim(),
        color: existing?.color ?? 0xFF1E7B65,
        idLabel: labelCtrl.text.trim(),
        serviceCode: serviceCodeCtrl.text.trim(),
        active: true,
        order: existing?.order ?? 10,
      );
      await runBusy(
          context, () => Db.instance.saveProduct(p, isNew: existing == null));
    }
  }
}

class AdminOffersScreen extends StatelessWidget {
  final Product product;
  const AdminOffersScreen({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('عروض ${product.name}')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _editOffer(context, null),
        icon: const Icon(Icons.add),
        label: const Text('إضافة عرض'),
      ),
      body: StreamView<List<Offer>>(
        stream: Db.instance.offersStream(product.id, onlyActive: false),
        builder: (context, items) {
          if (items.isEmpty) return const EmptyView(text: 'لا توجد عروض');
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: items.length,
            itemBuilder: (c, i) {
              final o = items[i];
              return WhiteCard(
                child: ListTile(
                  title: Text(o.title,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                      '${money(o.price)} ريال'
                      '${o.costPrice > 0 ? ' • تكلفة صنعاء كاش: ${money(o.costPrice)} • ربح: ${money(o.price - o.costPrice)}' : ''}'
                      ' • ${o.priceUsd} دولار'
                      '${o.operatorCode.isNotEmpty ? ' • كود: ${o.operatorCode}' : ''}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.edit, color: AppColors.primary),
                    onPressed: () => _editOffer(context, o),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _editOffer(BuildContext context, Offer? existing) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final noteCtrl = TextEditingController(
        text: existing?.note ?? 'الوقت القياسي لتجهيز العملية 3-15 دقيقة');
    final priceCtrl =
        TextEditingController(text: existing != null ? '${existing.price}' : '');
    final costCtrl = TextEditingController(
        text: existing != null && existing.costPrice > 0
            ? '${existing.costPrice}'
            : '');
    final usdCtrl = TextEditingController(
        text: existing != null ? '${existing.priceUsd}' : '');
    final opCodeCtrl =
        TextEditingController(text: existing?.operatorCode ?? '');

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(existing == null ? 'إضافة عرض شحن' : 'تعديل العرض'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                      hintText: 'عنوان العرض (مثال: عملات تيكتوك [ 200 ])')),
              const SizedBox(height: 10),
              TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(hintText: 'وصف / ملاحظة')),
              const SizedBox(height: 10),
              TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(hintText: 'سعر البيع بالريال')),
              const SizedBox(height: 10),
              TextField(
                  controller: costCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      hintText: 'سعر التكلفة في صنعاء كاش (لحساب الربح الصافي)')),
              const SizedBox(height: 10),
              TextField(
                  controller: usdCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(hintText: 'السعر بالدولار (اختياري)')),
              const SizedBox(height: 10),
              TextField(
                  controller: opCodeCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                      hintText: 'كود الفئة الموحد uniqcode (للشحن الفوري)')),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () async {
                Navigator.pop(c, false);
                await runBusy(
                    context, () => Db.instance.deleteOffer(existing.id));
              },
              child: const Text('حذف',
                  style: TextStyle(color: AppColors.danger)),
            ),
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true &&
        titleCtrl.text.trim().isNotEmpty &&
        parseNum(priceCtrl.text) > 0 &&
        context.mounted) {
      final o = Offer(
        id: existing?.id ?? 'of_${DateTime.now().millisecondsSinceEpoch}',
        productId: product.id,
        title: titleCtrl.text.trim(),
        note: noteCtrl.text.trim(),
        price: parseNum(priceCtrl.text),
        priceUsd: parseNum(usdCtrl.text),
        operatorCode: opCodeCtrl.text.trim(),
        costPrice: parseNum(costCtrl.text),
        active: true,
      );
      await runBusy(
          context, () => Db.instance.saveOffer(o, isNew: existing == null));
    }
  }
}

/// إدارة طرق التغذية (البنوك والمحافظ)
class AdminPaymentMethodsScreen extends StatelessWidget {
  const AdminPaymentMethodsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة طرق التغذية')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add),
        label: const Text('إضافة طريقة'),
      ),
      body: StreamView<List<PaymentMethod>>(
        stream: Db.instance.paymentMethodsStream(onlyActive: false),
        builder: (context, items) {
          if (items.isEmpty) return const EmptyView(text: 'لا توجد طرق تغذية');
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: items.length,
            itemBuilder: (c, i) {
              final m = items[i];
              return WhiteCard(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Color(m.color),
                    child: const Icon(Icons.account_balance_wallet,
                        color: Colors.white),
                  ),
                  title: Text(m.name,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.description,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: (m.autoMode
                                  ? AppColors.success
                                  : AppColors.accent)
                              .withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          m.autoMode
                              ? '⚡ تغذية فورية تلقائية (API)'
                              : 'مراجعة واعتماد الإدارة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: m.autoMode
                                ? AppColors.success
                                : AppColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'إعداد ربط API (الكريمي / المحفظة)',
                        icon: Icon(
                          Icons.bolt,
                          color:
                              m.autoMode ? AppColors.success : AppColors.muted,
                        ),
                        onPressed: () => push(
                            context, AdminDepositGatewayScreen(method: m)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit, color: AppColors.primary),
                        onPressed: () => _edit(context, m),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, PaymentMethod? existing) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final accCtrl = TextEditingController(text: existing?.account ?? '');

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(existing == null ? 'إضافة طريقة تغذية' : 'تعديل الطريقة'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(hintText: 'اسم الطريقة')),
              const SizedBox(height: 10),
              TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration:
                      const InputDecoration(hintText: 'تعليمات التغذية')),
              const SizedBox(height: 10),
              TextField(
                  controller: accCtrl,
                  decoration:
                      const InputDecoration(hintText: 'رقم الحساب / المحفظة')),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () async {
                Navigator.pop(c, false);
                await runBusy(context,
                    () => Db.instance.deletePaymentMethod(existing.id));
              },
              child: const Text('حذف',
                  style: TextStyle(color: AppColors.danger)),
            ),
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
      final m = PaymentMethod(
        id: existing?.id ?? 'pm_${DateTime.now().millisecondsSinceEpoch}',
        name: nameCtrl.text.trim(),
        description: descCtrl.text.trim(),
        account: accCtrl.text.trim(),
        color: existing?.color ?? 0xFF5E35B1,
        active: true,
        autoMode: existing?.autoMode ?? false,
        order: existing?.order ?? 10,
      );
      await runBusy(context,
          () => Db.instance.savePaymentMethod(m, isNew: existing == null));
    }
  }
}
