import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/pricing.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';
import 'txn_screens.dart';

/// شاشة البرامج ومعرض الألعاب (مطابقة للقطات الشاشة 9 و 10 و 11):
/// يدخل العميل على البرنامج/اللعبة، يختار الفئة أو يكتب كم يريد أن يشحن ويدخل رقمه،
/// ويُرسل طلب الشحن للإدارة لتتواصل معه عبر الواتساب وتنفذ الطلب.
class ProductsScreen extends StatefulWidget {
  final String kind; // 'app' | 'game'
  const ProductsScreen({super.key, required this.kind});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final isGame = widget.kind == 'game';
    return Scaffold(
      appBar: LightHeader(
        title: isGame ? 'معرض الألعاب' : 'البرامج',
        actions: [
          IconButton(
            tooltip: 'طلباتي',
            icon: const Icon(Icons.history, color: AppColors.primary),
            onPressed: () => push(context, const MyRequestsScreen()),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: SearchField(
                    hint: isGame ? 'بحث عن لعبة...' : 'بحث عن برنامج...',
                    onChanged: (v) => setState(() => _q = v.trim()),
                  ),
                ),
                const SizedBox(width: 12),
                PurpleSquareButton(
                  icon: Icons.refresh,
                  onTap: () => setState(() {}),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamView<List<Product>>(
              stream: Db.instance.productsStream(widget.kind),
              builder: (context, items) {
                final filtered = _q.isEmpty
                    ? items
                    : items.where((p) => p.name.contains(_q)).toList();
                if (filtered.isEmpty) {
                  return const EmptyView(text: 'لا توجد عناصر متاحة');
                }
                return GridView.builder(
                  padding: const EdgeInsets.all(14),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: .78,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (c, i) {
                    final p = filtered[i];
                    return GridCard(
                      title: p.name,
                      color: Color(p.color),
                      icon: isGame ? Icons.sports_esports : Icons.apps,
                      onTap: () =>
                          push(context, ProductOffersScreen(product: p)),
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

/// شاشة عروض وفئات شحن البرنامج أو اللعبة (مطابقة للقطة الشاشة 10 - عملات تيكتوك)
class ProductOffersScreen extends StatelessWidget {
  final Product product;
  const ProductOffersScreen({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    final color = Color(product.color);
    return Scaffold(
      backgroundColor: color,
      appBar: AppBar(
        backgroundColor: color,
        title: Text(product.name),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _openOrderDialog(context, null),
        icon: const Icon(Icons.send),
        label: const Text('طلب شحن مخصص'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                color: Colors.white.withValues(alpha: .12),
              ),
              child: Icon(
                product.kind == 'game' ? Icons.sports_esports : Icons.apps,
                color: Colors.white,
                size: 64,
              ),
            ),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: StreamBuilder<List<ExchangeRate>>(
                stream: Db.instance.exchangeRatesStream(),
                builder: (context, rateSnap) {
                  final pricing =
                      PricingConfig.fromRates(rateSnap.data ?? const []);
                  final accRegion =
                      context.watch<AuthService>().user?.region ?? 'north';
                  return StreamView<List<Offer>>(
                    stream: Db.instance.offersStream(product.id),
                    builder: (context, offers) {
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(14, 18, 14, 90),
                        children: [
                          WhiteCard(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                const Icon(Icons.chat,
                                    color: AppColors.success, size: 30),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Text(
                                    'اختر الفئة أو اضغط "طلب شحن مخصص"، أدخل رقمك والكمية المطلوبة، وستتواصل معك الإدارة عبر الواتساب لإتمام الشحن.',
                                    style: TextStyle(fontSize: 13, height: 1.4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (final o in offers) ...[
                            Builder(builder: (context) {
                              final displayPrice = pricing.offerPriceFor(
                                  o.price,
                                  accountRegion: accRegion);
                              return Container(
                                margin: const EdgeInsets.symmetric(vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                      color: const Color(0xFFE0E0E5)),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => _openOrderDialog(
                                    context,
                                    o,
                                    displayPrice: displayPrice,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 64,
                                          height: 64,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                                color:
                                                    const Color(0xFFDADCE0)),
                                          ),
                                          child: Icon(
                                            product.kind == 'game'
                                                ? Icons.diamond_outlined
                                                : Icons
                                                    .monetization_on_outlined,
                                            color: color,
                                            size: 32,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                o.title,
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w900,
                                                    fontSize: 15),
                                              ),
                                              if (o.note.isNotEmpty)
                                                Text(
                                                  o.note,
                                                  style: const TextStyle(
                                                      fontSize: 13,
                                                      color: AppColors.text),
                                                ),
                                              const SizedBox(height: 8),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 6,
                                                children: [
                                                  if (product.serviceCode
                                                          .isNotEmpty &&
                                                      o.operatorCode.isNotEmpty)
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 10,
                                                          vertical: 4),
                                                      decoration: BoxDecoration(
                                                        color: AppColors.success
                                                            .withValues(
                                                                alpha: .15),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                      ),
                                                      child: const Text(
                                                        'شحن أوتوماتيك ⚡',
                                                        style: TextStyle(
                                                            color: AppColors
                                                                .success,
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            fontSize: 12),
                                                      ),
                                                    ),
                                                  if (o.priceUsd > 0)
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 12,
                                                          vertical: 4),
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                            0xFF4FC3F7),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                      ),
                                                      child: Text(
                                                        '${o.priceUsd} دولار',
                                                        style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            fontSize: 14),
                                                      ),
                                                    ),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 12,
                                                        vertical: 4),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                          0xFFE0E0E0),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                    ),
                                                    child: Text(
                                                      '${money(displayPrice)} ريال',
                                                      style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          fontSize: 14),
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
                                ),
                              );
                            }),
                          ],
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openOrderDialog(BuildContext context, Offer? offer,
      {double? displayPrice}) async {
    final auth = context.read<AuthService>();
    final u = auth.user!;
    final finalPrice = displayPrice ?? offer?.price ?? 0;
    final canAuto = product.serviceCode.isNotEmpty &&
        offer != null &&
        offer.operatorCode.isNotEmpty;
    bool autoMode = canAuto;
    final phoneCtrl = TextEditingController(text: u.phone);
    final targetCtrl = TextEditingController();
    final playerNameCtrl = TextEditingController();
    final zoneIdCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(
      text: offer != null
          ? '${offer.title} (${money(finalPrice)} ريال)'
          : '',
    );
    final noteCtrl = TextEditingController();

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('طلب شحن: ${product.name}',
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                if (canAuto) ...[
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text('شحن أوتوماتيك ⚡')),
                          selected: autoMode,
                          onSelected: (_) => setS(() => autoMode = true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text('طلب واتساب يدوي')),
                          selected: !autoMode,
                          onSelected: (_) => setS(() => autoMode = false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  autoMode
                      ? 'سيُخصم ${money(finalPrice)} ريال من رصيدك وتنفيذ الشحن تلقائياً عبر بوابة صنعاء كاش.'
                      : 'أدخل رقمك ومعرف الحساب والكمية المطلوبة، وستتواصل معك الإدارة عبر واتساب.',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 12),
                AppField(
                  controller: phoneCtrl,
                  label: autoMode
                      ? 'رقم الهاتف (مرتبط بالتوثيق)'
                      : 'رقم هاتفك (للتواصل عبر واتساب)',
                  icon: Icons.phone,
                  keyboard: TextInputType.phone,
                ),
                AppField(
                  controller: targetCtrl,
                  label: product.idLabel,
                  icon: Icons.person_pin,
                ),
                if (autoMode) ...[
                  AppField(
                    controller: playerNameCtrl,
                    label: 'اسم اللاعب / الحساب (اختياري)',
                    icon: Icons.badge_outlined,
                  ),
                  AppField(
                    controller: zoneIdCtrl,
                    label: 'Zone ID / السيرفر (اختياري)',
                    icon: Icons.dns_outlined,
                  ),
                  AppField(
                    controller: emailCtrl,
                    label: 'البريد الإلكتروني (للبطاقات الرقمية إن لزم)',
                    icon: Icons.email_outlined,
                  ),
                ] else ...[
                  AppField(
                    controller: qtyCtrl,
                    label: 'كم تريد أن تشحن؟ (الكمية أو المبلغ)',
                    icon: Icons.shopping_bag_outlined,
                  ),
                ],
                AppField(
                  controller: noteCtrl,
                  label: 'ملاحظات إضافية (اختياري)',
                  icon: Icons.notes,
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    if (phoneCtrl.text.trim().isEmpty ||
                        targetCtrl.text.trim().isEmpty ||
                        (!autoMode && qtyCtrl.text.trim().isEmpty)) {
                      showMsg(ctx, 'يرجى تعبئة الحقول المطلوبة', error: true);
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  icon: Icon(autoMode ? Icons.flash_on : Icons.send),
                  label: Text(autoMode
                      ? 'تنفيذ وشحن فوري (${money(finalPrice)} ر.ي)'
                      : 'إرسال طلب الشحن للإدارة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (submitted != true || !context.mounted) return;
    final phone = normalizePhone(phoneCtrl.text);
    final target = targetCtrl.text.trim();
    if (autoMode && offer != null) {
      final res = await runBusyValue(
        context,
        () => Db.instance.buyGameOrCard(
          product: product,
          offer: offer,
          target: target,
          playerName: playerNameCtrl.text,
          zoneId: zoneIdCtrl.text,
          email: emailCtrl.text,
          mobile: phone.isEmpty ? u.phone : phone,
          note: noteCtrl.text,
        ),
      );
      if (res != null && context.mounted) {
        final pending = '${res['status']}' == 'pending';
        await showDialog(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(pending ? 'الطلب قيد المعالجة' : 'تم الشحن بنجاح ⚡'),
            content: Text(
              'المنتج: ${product.name}\nالفئة: ${offer.title}\nالمعرف: $target\nالمرجع: ${res['trans_id'] ?? ''}\n\n${res['message'] ?? ''}',
            ),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(c), child: const Text('تم')),
            ],
          ),
        );
      }
      return;
    }

    final qty = qtyCtrl.text.trim();
    final note =
        'رقم التواصل: $phone${noteCtrl.text.trim().isEmpty ? '' : ' | ${noteCtrl.text.trim()}'}';

    final ok = await runBusy(
      context,
      () => Db.instance.submitServiceRequest(
        user: AppUser(
          id: u.id,
          name: u.name,
          username: u.username,
          phone: phone.isEmpty ? u.phone : phone,
          address: u.address,
          activity: u.activity,
          docType: u.docType,
          role: u.role,
          status: u.status,
          parentId: u.parentId,
          parentName: u.parentName,
          accountNumber: u.accountNumber,
          balance: u.balance,
          commissionRate: u.commissionRate,
          permissions: u.permissions,
          adminPerms: u.adminPerms,
          createdAt: u.createdAt,
        ),
        product: product,
        target: target,
        quantity: qty,
        note: note,
      ),
    );
    if (ok && context.mounted) {
      final askWa = await confirmDialog(
        context,
        title: 'تم إرسال طلب الشحن بنجاح',
        message:
            'وصل طلبك إلى لوحة الإدارة وستتواصل معك الإدارة عبر الواتساب.\nهل ترغب أيضاً بفتح محادثة واتساب مع الإدارة الآن؟',
        ok: 'مراسلة واتساب',
      );
      if (askWa && context.mounted) {
        final rechargeWa = auth.settings.rechargeWhatsapp.isNotEmpty
            ? auth.settings.rechargeWhatsapp
            : auth.settings.whatsapp;
        await openWhatsApp(
          context,
          phone: rechargeWa,
          message:
              'السلام عليكم، قدمت طلب شحن (${product.name})\nالاسم: ${u.name}\nرقمي: $phone\nالمعرف: $target\nالكمية المطلوبة: $qty',
        );
      }
    }
  }
}
