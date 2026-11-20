import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../services/prefs.dart';
import '../../widgets/common.dart';
import '../auth/auth_gate.dart';
import '../services/ai_assistant_screen.dart';
import '../services/deposit_screen.dart';
import '../services/notifications_screen.dart';
import '../services/products_screen.dart';
import '../services/topup_screen.dart';
import '../services/txn_screens.dart';
import '../services/wifi_cabin_screen.dart';
import 'main_shell.dart';

class HomeTab extends StatelessWidget {
  final VoidCallback onMenu;
  final ValueChanged<int> onTab;
  const HomeTab({super.key, required this.onMenu, required this.onTab});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final prefs = context.watch<Prefs>();
    final u = auth.user!;
    final s = auth.settings;
    final services = visibleServices(u).where((e) => e.perm != Perms.ledger || true).toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // الترويسة القرمزية المطابقة لتصميم صنعاء كاش + شعار اليوسفي نت
          Container(
            color: AppColors.primary,
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: Row(
                      children: [
                        _HeaderBtn(icon: Icons.menu, onTap: onMenu),
                        const SizedBox(width: 10),
                        CircleAvatar(
                          radius: 21,
                          backgroundColor: Colors.white,
                          child: CircleAvatar(
                            radius: 19,
                            backgroundColor: AppColors.softPrimary,
                            child: Text(
                              u.name.trim().isEmpty ? 'ي' : u.name.trim()[0],
                              style: const TextStyle(
                                color: AppColors.primaryDark,
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'أهلاً، ${u.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                'رقم الحساب: ${u.accountNumber} • ${u.isNewCurrency ? 'جديد' : 'قديم'}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _HeaderBtn(
                          icon: Icons.auto_awesome,
                          onTap: () =>
                              push(context, const AiAssistantScreen()),
                        ),
                        const SizedBox(width: 8),
                        StreamBuilder<List<AppNotification>>(
                          stream: Db.instance.myNotifications(),
                          builder: (c, snap) {
                            final n = (snap.data ?? [])
                                .where((e) =>
                                    (e.createdAt?.millisecondsSinceEpoch ?? 0) >
                                    prefs.lastSeenNotif)
                                .length;
                            return Stack(clipBehavior: Clip.none, children: [
                              _HeaderBtn(
                                  icon: Icons.notifications_none_rounded,
                                  onTap: () => push(
                                      context, const NotificationsScreen())),
                              if (n > 0)
                                Positioned(
                                  top: -4,
                                  right: -4,
                                  child: CircleAvatar(
                                    radius: 10,
                                    backgroundColor: AppColors.yellow,
                                    child: Text('$n',
                                        style: const TextStyle(
                                            color: Colors.black,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w900)),
                                  ),
                                ),
                            ]);
                          },
                        ),
                      ],
                    ),
                  ),
                  // بطاقة الرصيد الزجاجية الشفافة
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 18),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: .28), width: 1),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.yellow.withValues(alpha: .22),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                              Icons.account_balance_wallet_rounded,
                              color: AppColors.yellow,
                              size: 26),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('الرصيد الحالي',
                                  style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                prefs.hideBalance
                                    ? '••••••••'
                                    : '${money(u.balance)} ${u.currencyLabel}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: prefs.toggleBalance,
                          icon: Icon(
                            prefs.hideBalance
                                ? Icons.visibility_off
                                : Icons.visibility,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const AppLogo(size: 112),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox(
                      height: 36,
                      child: _Marquee(text: s.marquee),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // بداية اللوحة البيضاء المقوسة من الأعلى (تصميم صنعاء كاش)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 20, 14, 16),
                    decoration: const BoxDecoration(
                      color: AppColors.bg,
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(32)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // شبكة الخدمات الأساسية (3 أعمدة ببطاقات بيضاء وظلال ناعمة)
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 3,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.0,
                          children: [
                            for (final it in services)
                              InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () => push(context, it.builder(context)),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(18),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: .06),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 48,
                                        height: 48,
                                        decoration: const BoxDecoration(
                                          color: AppColors.softPrimary,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(it.icon,
                                            color: AppColors.primary, size: 26),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        it.title.replaceAll(' (صاحب شبكة)', ''),
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.text,
                                          height: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        // إجراءات سريعة إضافية
                        WhiteCard(
                          margin: EdgeInsets.zero,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _Quick(
                                  'كشف حساب',
                                  Icons.receipt_long,
                                  () => push(context,
                                      const TxnListScreen(title: 'كشف حساب'))),
                              _Quick(
                                  'طلباتي',
                                  Icons.pending_actions,
                                  () => push(context, const MyRequestsScreen())),
                              _Quick(
                                  'الحصالة',
                                  Icons.savings,
                                  () => showMsg(context,
                                      'رصيد الحصالة: ${money(u.savings)}')),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // الإعلانات والبنرات التفاعلية
          _AdsCarousel(
            ads: s.ads.where((a) => a.active).toList(),
            rechargeWhatsapp: s.rechargeWhatsapp.isNotEmpty
                ? s.rechargeWhatsapp
                : s.whatsapp,
          ),
          SectionTitle('آخر العمليات',
              trailing: TextButton(
                  onPressed: () => push(context, const TxnListScreen(title: 'كل العمليات')),
                  child: const Text('عرض الكل'))),
          StreamView<List<Txn>>(
            stream: Db.instance.userTxns(u.id, limit: 6),
            builder: (c, list) {
              if (list.isEmpty) {
                return const Padding(
                    padding: EdgeInsets.all(24),
                    child: EmptyView(text: 'لا توجد عمليات بعد', icon: Icons.receipt_long));
              }
              return Column(children: [
                for (final t in list)
                  TxnTile(
                    title: t.title,
                    subtitle: t.target,
                    amount: t.isCredit ? t.amount : t.charged,
                    credit: t.isCredit,
                    icon: TxnTypes.icon(t.type),
                    status: t.status,
                    onTap: () => push(context, TxnDetailsScreen(txn: t)),
                  ),
              ]);
            },
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _HeaderBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _HeaderBtn({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: Colors.white.withValues(alpha: .16),
          ),
          child: Icon(icon, color: Colors.white, size: 24),
        ),
      );
}

class _Quick extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onTap;
  const _Quick(this.title, this.icon, this.onTap);
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 54,
              height: 54,
              decoration: const BoxDecoration(
                  color: AppColors.softPrimary, shape: BoxShape.circle),
              child: Icon(icon, color: AppColors.primary),
            ),
            const SizedBox(height: 6),
            Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}

/// نص متحرك أفقياً
class _Marquee extends StatefulWidget {
  final String text;
  const _Marquee({required this.text});
  @override
  State<_Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<_Marquee> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 18))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      return ClipRect(
        child: AnimatedBuilder(
          animation: _c,
          builder: (c, _) {
            final w = box.maxWidth;
            return Stack(children: [
              Positioned(
                right: -w + (_c.value * (w * 2 + 200)) - 100,
                top: 8,
                child: Text(widget.text,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(color: Colors.white, fontSize: 14)),
              ),
            ]);
          },
        ),
      );
    });
  }
}

/// شريط الإعلانات والبنرات المتحرك تلقائياً مع مؤشر نقاط وتوجيه ذكي
class _AdsCarousel extends StatefulWidget {
  final List<AdBanner> ads;
  final String rechargeWhatsapp;
  const _AdsCarousel({
    required this.ads,
    required this.rechargeWhatsapp,
  });

  @override
  State<_AdsCarousel> createState() => _AdsCarouselState();
}

class _AdsCarouselState extends State<_AdsCarousel> {
  late final PageController _ctrl = PageController(viewportFraction: .92);
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant _AdsCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ads.length != widget.ads.length) {
      if (_index >= widget.ads.length) _index = 0;
      _restartTimer();
    }
  }

  void _restartTimer() {
    _timer?.cancel();
    if (widget.ads.length <= 1) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_ctrl.hasClients || widget.ads.isEmpty) return;
      final next = (_index + 1) % widget.ads.length;
      _ctrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onAdTap(AdBanner ad) {
    switch (ad.targetType) {
      case 'topup':
        push(context, const TopupScreen());
        break;
      case 'deposit':
        push(context, const DepositScreen());
        break;
      case 'wifi':
        push(context, const WifiCabinScreen());
        break;
      case 'games':
        push(context, const ProductsScreen(kind: 'game'));
        break;
      case 'whatsapp':
        openWhatsApp(
          context,
          phone: widget.rechargeWhatsapp,
          message: 'مرحباً، أستفسر عن الإعلان: ${ad.title}',
        );
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.ads.isEmpty) return const SizedBox(height: 8);
    return Column(
      children: [
        SizedBox(
          height: 150,
          child: PageView.builder(
            controller: _ctrl,
            itemCount: widget.ads.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) {
              final ad = widget.ads[i];
              final base = Color(ad.color);
              return InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: ad.targetType == 'none' ? null : () => _onAdTap(ad),
                child: Container(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [base, base.withValues(alpha: .78)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: base.withValues(alpha: .28),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (ad.imageUrl.isNotEmpty)
                          Opacity(
                            opacity: .24,
                            child: Image.network(
                              ad.imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        Positioned(
                          left: -20,
                          bottom: -24,
                          child: CircleAvatar(
                            radius: 50,
                            backgroundColor:
                                Colors.white.withValues(alpha: .08),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  if (ad.badge.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.white
                                            .withValues(alpha: .22),
                                        borderRadius:
                                            BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        ad.badge,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  const Spacer(),
                                  if (ad.targetType != 'none')
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: .20),
                                        borderRadius:
                                            BorderRadius.circular(10),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text('افتح الآن',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight:
                                                      FontWeight.w800)),
                                          SizedBox(width: 3),
                                          Icon(Icons.arrow_forward_ios,
                                              color: Colors.white, size: 10),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                ad.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  height: 1.25,
                                ),
                              ),
                              if (ad.subtitle.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  ad.subtitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (widget.ads.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < widget.ads.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin:
                      const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                  width: _index == i ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _index == i
                        ? AppColors.primary
                        : AppColors.primary.withValues(alpha: .24),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
