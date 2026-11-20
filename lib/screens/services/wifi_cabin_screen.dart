import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/pricing.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../services/prefs.dart';
import '../../widgets/common.dart';
import 'wifi_owner_screen.dart';

/// كبينة WIFI (مطابقة للقطة الشاشة 8):
/// يشتري العميل الكرت فوراً ويُضاف سعر الكرت تلقائياً لرصيد صاحب الشبكة.
class WifiCabinScreen extends StatefulWidget {
  const WifiCabinScreen({super.key});

  @override
  State<WifiCabinScreen> createState() => _WifiCabinScreenState();
}

class _WifiCabinScreenState extends State<WifiCabinScreen> {
  String _q = '';
  int _mode = 1; // 0 = المفضلة، 1 = الشبكات المحلية، 2 = صنعاء كاش (مباشر)
  Future<List<Json>>? _sanaaNetsFuture;

  void _loadSanaaNets() {
    setState(() {
      _sanaaNetsFuture = Db.instance.sanaaWifiNetworks();
    });
  }

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<Prefs>();
    final u = context.watch<AuthService>().user!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('كبينة WIFI'),
        actions: [
          if (u.can(Perms.wifiOwner))
            TextButton.icon(
              onPressed: () => push(context, const WifiOwnerScreen()),
              icon: const Icon(Icons.router, color: Colors.white),
              label: const Text('شبكاتي',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              if (_mode == 2) {
                _loadSanaaNets();
              } else {
                setState(() {});
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // صندوق البحث والتبديل بين المفضلة والشبكات المحلية وشبكات صنعاء كاش
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius:
                  BorderRadius.vertical(bottom: Radius.circular(26)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  TextField(
                    onChanged: (v) => setState(() => _q = v.trim()),
                    decoration: InputDecoration(
                      hintText: 'بحث باسم الشبكة او رقمها',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.white,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide:
                            const BorderSide(color: Color(0xFFDADCE0)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _TabBtn(
                          label: 'المفضلة',
                          active: _mode == 0,
                          onTap: () => setState(() => _mode = 0),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _TabBtn(
                          label: 'كل الشبكات',
                          active: _mode == 1,
                          onTap: () => setState(() => _mode = 1),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _TabBtn(
                          label: 'صنعاء كاش ⚡',
                          active: _mode == 2,
                          onTap: () {
                            setState(() => _mode = 2);
                            _sanaaNetsFuture ??=
                                Db.instance.sanaaWifiNetworks();
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          Expanded(
            child: _mode == 2
                ? FutureBuilder<List<Json>>(
                    future: _sanaaNetsFuture,
                    builder: (context, snap) {
                      if (snap.connectionState == ConnectionState.waiting) {
                        return const LoadingView();
                      }
                      if (snap.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.cloud_off,
                                    size: 48, color: AppColors.danger),
                                const SizedBox(height: 10),
                                Text(friendlyError(snap.error!),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  onPressed: _loadSanaaNets,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('إعادة المحاولة'),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      var nets = snap.data ?? const [];
                      if (_q.isNotEmpty) {
                        nets = nets
                            .where((n) =>
                                '${n['name'] ?? ''}'.contains(_q) ||
                                '${n['id'] ?? ''}'.contains(_q))
                            .toList();
                      }
                      if (nets.isEmpty) {
                        return const EmptyView(
                          icon: Icons.wifi_off,
                          text: 'لا توجد شبكات مطابقة في بوابة صنعاء كاش',
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: nets.length,
                        itemBuilder: (c, i) {
                          final n = nets[i];
                          final id = '${n['id'] ?? ''}';
                          final name = '${n['name'] ?? ''}';
                          return WhiteCard(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 24,
                                backgroundColor: AppColors.success,
                                child: Text(id,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900)),
                              ),
                              title: Text(name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15)),
                              subtitle: const Text(
                                'توليد الكرت أوتوماتيكياً من بوابة صنعاء كاش ⚡',
                                style: TextStyle(
                                    color: AppColors.success, fontSize: 11),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _openSanaaUnitsSheet(
                                  context, id, name, u.phone),
                            ),
                          );
                        },
                      );
                    },
                  )
                : StreamView<List<WifiNetwork>>(
                    stream: Db.instance.wifiStream(),
                    builder: (context, networks) {
                      var list = networks;
                      if (_mode == 0) {
                        list = list
                            .where((n) => prefs.isFavWifi(n.id))
                            .toList();
                      }
                      if (_q.isNotEmpty) {
                        list = list
                            .where((n) =>
                                n.title.contains(_q) ||
                                '${n.number}'.contains(_q) ||
                                n.location.contains(_q))
                            .toList();
                      }
                      if (list.isEmpty) {
                        return EmptyView(
                          icon: Icons.wifi_off,
                          text: _mode == 0
                              ? 'لا توجد شبكات في المفضلة بعد'
                              : 'لا توجد شبكات مطابقة للبحث',
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: list.length,
                        itemBuilder: (c, i) {
                          final net = list[i];
                          final fav = prefs.isFavWifi(net.id);
                          return WhiteCard(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            child: InkWell(
                              onTap: () => _openNetworkSheet(context, net),
                              child: Row(
                                children: [
                                  InkWell(
                                    onTap: () => prefs.toggleFavWifi(net.id),
                                    borderRadius: BorderRadius.circular(30),
                                    child: CircleAvatar(
                                      radius: 26,
                                      backgroundColor: AppColors.primary,
                                      child: Icon(
                                        fav
                                            ? Icons.favorite
                                            : Icons.favorite_border,
                                        color: fav
                                            ? Colors.redAccent
                                            : Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          net.title,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 16),
                                        ),
                                        Text(
                                          'صاحب الشبكة: ${net.ownerName}',
                                          style: const TextStyle(
                                              color: AppColors.muted,
                                              fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right,
                                      color: AppColors.text),
                                ],
                              ),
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

  Future<void> _openNetworkSheet(
      BuildContext context, WifiNetwork net) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _NetworkCategoriesSheet(network: net),
    );
  }

  Future<void> _openSanaaUnitsSheet(
      BuildContext context, String netId, String netName, String userPhone) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _SanaaUnitsSheet(
          networkId: netId, networkName: netName, defaultPhone: userPhone),
    );
  }
}

class _TabBtn extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _TabBtn(
      {required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE0E0E0)),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            color: active ? Colors.white : AppColors.text,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _NetworkCategoriesSheet extends StatefulWidget {
  final WifiNetwork network;
  const _NetworkCategoriesSheet({required this.network});

  @override
  State<_NetworkCategoriesSheet> createState() =>
      _NetworkCategoriesSheetState();
}

class _NetworkCategoriesSheetState extends State<_NetworkCategoriesSheet> {
  Map<String, int> _stock = {};
  bool _loadingStock = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await Db.instance.wifiStock(widget.network.id);
      if (mounted) {
        setState(() {
          _stock = s;
          _loadingStock = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingStock = false);
    }
  }

  Future<void> _buy(WifiCategory cat) async {
    final ok = await confirmDialog(
      context,
      title: 'شراء كرت واي فاي',
      message:
          'الشبكة: ${widget.network.name}\nالفئة: ${cat.name}\nالسعر: ${money(cat.price)} ريال\n\nسيتم خصم السعر من رصيدك وإضافته لرصيد صاحب الشبكة (${widget.network.ownerName}) وإظهار كود الكرت فوراً.',
      ok: 'شراء الآن',
    );
    if (!ok || !mounted) return;
    final res = await runBusyValue(
      context,
      () => Db.instance.buyWifiCard(widget.network.id, cat.id),
    );
    if (res != null && mounted) {
      final code = '${res['code'] ?? ''}';
      Navigator.pop(context);
      _showCardDialog(cat, code);
    }
  }

  void _showCardDialog(WifiCategory cat, String code) {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تم شراء الكرت بنجاح'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.network.name,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('${cat.name} - ${money(cat.price)} ريال'),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.primary),
              ),
              child: SelectableText(
                code,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'تمت إضافة قيمة الكرت تلقائياً إلى رصيد صاحب الشبكة.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.success, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              showMsg(context, 'تم نسخ رقم الكرت');
            },
            icon: const Icon(Icons.copy),
            label: const Text('نسخ الكرت'),
          ),
          FilledButton(
              onPressed: () => Navigator.pop(c), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final net = widget.network;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(net.title,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w900)),
            Text('صاحب الشبكة: ${net.ownerName} (حساب #${net.ownerAccount})',
                style: const TextStyle(color: AppColors.muted, fontSize: 13)),
            const Divider(height: 22),
            if (_loadingStock)
              const Padding(
                  padding: EdgeInsets.all(20), child: LoadingView())
            else if (net.categories.isEmpty)
              const EmptyView(text: 'لا توجد فئات كروت مضافة في هذه الشبكة')
            else
              for (final cat in net.categories)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.primary,
                    child: Icon(Icons.wifi, color: Colors.white),
                  ),
                  title: Text(cat.name,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                      'المتوفر في المخزون: ${_stock[cat.id] ?? 0} كرت'),
                  trailing: FilledButton(
                    onPressed: (_stock[cat.id] ?? 0) > 0
                        ? () => _buy(cat)
                        : null,
                    child: Text('${money(cat.price)} ريال'),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _SanaaUnitsSheet extends StatefulWidget {
  final String networkId;
  final String networkName;
  final String defaultPhone;
  const _SanaaUnitsSheet({
    required this.networkId,
    required this.networkName,
    required this.defaultPhone,
  });

  @override
  State<_SanaaUnitsSheet> createState() => _SanaaUnitsSheetState();
}

class _SanaaUnitsSheetState extends State<_SanaaUnitsSheet> {
  late Future<List<Json>> _future = Db.instance.sanaaWifiUnits(widget.networkId);
  late final TextEditingController _phoneCtrl =
      TextEditingController(text: widget.defaultPhone);

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _buyUnit(Json unit, double displayPrice) async {
    final unitId = '${unit['id'] ?? ''}';
    final unitName = '${unit['name'] ?? ''}';
    final basePrice = toD(unit['price']);
    final mob = normalizePhone(_phoneCtrl.text);
    if (mob.length < 7) {
      showMsg(context, 'أدخل رقم هاتف العميل لاستلام الكرت', error: true);
      return;
    }
    final ok = await confirmDialog(
      context,
      title: 'تأكيد شراء كرت واي فاي (أوتوماتيك)',
      message:
          'الشبكة: ${widget.networkName}\nالفئة: $unitName\nالسعر: ${money(displayPrice)} ريال\nالهاتف: $mob\n\nسيتم خصم السعر وتوليد الكرت فوراً عبر بوابة صنعاء كاش.',
      ok: 'شراء الآن',
    );
    if (!ok || !mounted) return;
    final res = await runBusyValue(
      context,
      () => Db.instance.buySanaaWifiCard(
        networkId: widget.networkId,
        networkName: widget.networkName,
        unitId: unitId,
        unitName: unitName,
        price: basePrice,
        mobile: mob,
      ),
    );
    if (res != null && mounted) {
      Navigator.pop(context);
      _showSanaaCardDialog(
        unitName: unitName,
        price: toD(res['amount'] ?? displayPrice),
        cardNumber: '${res['card_number'] ?? ''}',
        cardPassword: '${res['card_password'] ?? ''}',
        transId: '${res['trans_id'] ?? ''}',
        pending: '${res['status']}' == 'pending',
        message: '${res['raw_msg'] ?? res['message'] ?? ''}',
      );
    }
  }

  void _showSanaaCardDialog({
    required String unitName,
    required double price,
    required String cardNumber,
    required String cardPassword,
    required String transId,
    required bool pending,
    required String message,
  }) {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(pending ? 'العملية قيد المعالجة' : 'تم إصدار الكرت بنجاح'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.networkName,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('$unitName • ${money(price)} ريال'),
            if (transId.isNotEmpty) Text('المرجع: $transId'),
            const SizedBox(height: 12),
            if (cardNumber.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.primary),
                ),
                child: Column(
                  children: [
                    SelectableText(
                      cardNumber,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                        color: AppColors.primary,
                      ),
                    ),
                    if (cardPassword.isNotEmpty)
                      SelectableText('كلمة المرور: $cardPassword',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            if (message.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(message,
                  style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
          ],
        ),
        actions: [
          if (cardNumber.isNotEmpty)
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: cardNumber));
                showMsg(context, 'تم نسخ رقم الكرت');
              },
              icon: const Icon(Icons.copy),
              label: const Text('نسخ الكرت'),
            ),
          FilledButton(
              onPressed: () => Navigator.pop(c), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.networkName,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w900)),
                        Text('رقم الشبكة: ${widget.networkId}',
                            style: const TextStyle(
                                color: AppColors.muted, fontSize: 12)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: () => setState(() =>
                        _future = Db.instance.sanaaWifiUnits(widget.networkId)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AppField(
                controller: _phoneCtrl,
                label: 'رقم الهاتف لاستلام الفاتورة / التوثيق',
                icon: Icons.phone,
                keyboard: TextInputType.phone,
              ),
              Expanded(
                child: StreamBuilder<List<ExchangeRate>>(
                  stream: Db.instance.exchangeRatesStream(),
                  builder: (context, rateSnap) {
                    final pricing =
                        PricingConfig.fromRates(rateSnap.data ?? const []);
                    final accRegion =
                        context.watch<AuthService>().user?.region ?? 'north';
                    return FutureBuilder<List<Json>>(
                      future: _future,
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return const LoadingView();
                        }
                        if (snap.hasError) {
                          return Center(
                              child: Text(friendlyError(snap.error!)));
                        }
                        final units = snap.data ?? const [];
                        if (units.isEmpty) {
                          return const EmptyView(
                              text: 'لا توجد فئات متاحة لهذه الشبكة');
                        }
                        return ListView.builder(
                          itemCount: units.length,
                          itemBuilder: (c, i) {
                            final u = units[i];
                            final name = '${u['name'] ?? ''}';
                            final basePrice = toD(u['price']);
                            final displayPrice = pricing.offerPriceFor(
                              basePrice,
                              accountRegion: accRegion,
                            );
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const CircleAvatar(
                                backgroundColor: AppColors.success,
                                child: Icon(Icons.wifi, color: Colors.white),
                              ),
                              title: Text(name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                              trailing: FilledButton(
                                onPressed: () => _buyUnit(u, displayPrice),
                                child: Text('${money(displayPrice)} ر.ي'),
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
