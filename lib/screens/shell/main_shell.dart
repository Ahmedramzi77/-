import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';
import '../admin/admin_panel.dart';
import '../auth/auth_gate.dart';
import '../services/ai_assistant_screen.dart';
import '../services/customers_screen.dart';
import '../services/deposit_screen.dart';
import '../services/ledger_screen.dart';
import '../services/notifications_screen.dart';
import '../services/products_screen.dart';
import '../services/support_chat_screen.dart';
import '../services/topup_screen.dart';
import '../services/transfer_screen.dart';
import '../services/wifi_cabin_screen.dart';
import '../services/wifi_owner_screen.dart';
import 'account_tab.dart';
import 'home_tab.dart';
import 'reports_tab.dart';

/// وصف خدمة (تُستخدم في الرئيسية والخدمات والقائمة الجانبية)
class ServiceItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String? perm; // صلاحية المستخدم المطلوبة
  final WidgetBuilder builder;
  final bool Function(AppUser)? visible;
  const ServiceItem(this.title, this.subtitle, this.icon, this.color,
      this.builder,
      {this.perm, this.visible});
}

List<ServiceItem> allServices() => [
      ServiceItem('كبينة السداد', 'تسديد الباقات والرصيد تلقائياً', Icons.phone_android,
          const Color(0xFF6D4C41), (_) => const TopupScreen(),
          perm: Perms.topup),
      ServiceItem('كبينة WIFI', 'شراء كروت شبكات الواي فاي', Icons.wifi,
          const Color(0xFFEF6C00), (_) => const WifiCabinScreen(),
          perm: Perms.wifi),
      ServiceItem('البرامج', 'شحن التطبيقات والبرامج', Icons.apps,
          const Color(0xFF2E9E4F), (_) => const ProductsScreen(kind: 'app'),
          perm: Perms.apps),
      ServiceItem('معرض الألعاب', 'شحن الألعاب الإلكترونية', Icons.sports_esports,
          const Color(0xFF1E88E5), (_) => const ProductsScreen(kind: 'game'),
          perm: Perms.games),
      ServiceItem('غذي حسابك', 'تغذية الرصيد عبر البنوك والمحافظ', Icons.account_balance_wallet,
          const Color(0xFF3F6FB5), (_) => const DepositScreen(),
          perm: Perms.deposit),
      ServiceItem('التحويل لحساب', 'تحويل رصيد لحساب آخر', Icons.swap_horiz,
          const Color(0xFF7E57C2), (_) => const TransferScreen(),
          perm: Perms.transfer),
      ServiceItem('إدارة العملاء', 'نقاط البيع والفروع التابعة لك', Icons.groups,
          const Color(0xFFF9A825), (_) => const CustomersScreen(),
          perm: Perms.agent),
      ServiceItem('شبكاتي (صاحب شبكة)', 'إدارة شبكاتك وكروتك وأرباحك', Icons.router,
          const Color(0xFF00897B), (_) => const WifiOwnerScreen(),
          perm: Perms.wifiOwner),
      ServiceItem('الدفتر المحاسبي', 'متابعة الديون والعملاء', Icons.menu_book,
          const Color(0xFF8E24AA), (_) => const LedgerScreen(),
          perm: Perms.ledger),
      ServiceItem('الدعم الفني', 'مراسلة الإدارة', Icons.support_agent,
          const Color(0xFF455A64), (_) => const SupportChatScreen(),
          perm: Perms.support),
      ServiceItem(
        'اليوسفي AI',
        'مساعدك الذكي للحساب والباقات والأرباح',
        Icons.auto_awesome,
        const Color(0xFF00838F),
        (_) => const AiAssistantScreen(),
      ),
    ];

List<ServiceItem> visibleServices(AppUser u) =>
    allServices().where((s) => s.perm == null || u.can(s.perm!)).toList();

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  final _scaffold = GlobalKey<ScaffoldState>();

  void goTab(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final u = auth.user!;
    final pages = [
      HomeTab(onMenu: () => _scaffold.currentState?.openDrawer(), onTab: goTab),
      const ServicesTab(),
      const AccountTab(),
      const ReportsTab(),
      const MoreTab(),
    ];
    return Scaffold(
      key: _scaffold,
      drawer: _SideDrawer(user: u, onTab: goTab),
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: _SanaaBottomBar(
        index: _index,
        onTap: goTab,
      ),
    );
  }
}

class _SideDrawer extends StatelessWidget {
  final AppUser user;
  final ValueChanged<int> onTab;
  const _SideDrawer({required this.user, required this.onTab});

  @override
  Widget build(BuildContext context) {
    void go(Widget w) {
      Navigator.pop(context);
      push(context, w);
    }

    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                const CircleAvatar(
                    radius: 42,
                    backgroundColor: Color(0xFF5BC0E8),
                    child: Icon(Icons.person, size: 52, color: Colors.white)),
                const SizedBox(height: 10),
                Text(user.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                        color: AppColors.primary)),
                Text('رقم الحساب: ${user.accountNumber}',
                    style: const TextStyle(color: AppColors.muted)),
                Text(Roles.label(user.role),
                    style: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.w700)),
              ]),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                children: [
                  if (user.hasAdminPanel)
                    ListTile(
                      leading: const Icon(Icons.admin_panel_settings, color: AppColors.danger),
                      title: const Text('لوحة الإدارة', style: TextStyle(fontWeight: FontWeight.w800)),
                      onTap: () => go(const AdminPanel()),
                    ),
                  ListTile(
                    leading: const Icon(Icons.person),
                    title: const Text('حسابي'),
                    onTap: () {
                      Navigator.pop(context);
                      onTab(2);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.bar_chart),
                    title: const Text('التقارير'),
                    onTap: () {
                      Navigator.pop(context);
                      onTab(3);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.notifications),
                    title: const Text('الإشعارات'),
                    onTap: () => go(const NotificationsScreen()),
                  ),
                  for (final s in visibleServices(user))
                    ListTile(
                      leading: Icon(s.icon, color: s.color),
                      title: Text(s.title),
                      onTap: () => go(s.builder(context)),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.logout, color: AppColors.danger),
              title: const Text('تسجيل خروج',
                  style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.pop(context);
                logoutConfirm(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// تبويب الخدمات
class ServicesTab extends StatelessWidget {
  const ServicesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final u = context.watch<AuthService>().user!;
    final items = visibleServices(u);
    return Scaffold(
      appBar: const LightHeader(title: 'الخدمات', showBack: false),
      body: GridView.builder(
        padding: const EdgeInsets.all(14),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.1),
        itemCount: items.length,
        itemBuilder: (c, i) {
          final s = items[i];
          return GridCard(
            title: s.title,
            color: s.color,
            icon: s.icon,
            onTap: () => push(context, s.builder(context)),
          );
        },
      ),
    );
  }
}

/// شريط التنقل السفلي المطابق لتصميم صنعاء كاش
class _SanaaBottomBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _SanaaBottomBar({required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const tabs = [
      ('الرئيسية', Icons.home_rounded),
      ('الخدمات', Icons.workspace_premium_outlined),
      ('حسابي', Icons.person_outline_rounded),
      ('التقارير', Icons.bar_chart_rounded),
      ('المزيد', Icons.more_horiz_rounded),
    ];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .08),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onTap(i),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: index == i ? 44 : 40,
                          height: index == i ? 44 : 40,
                          decoration: BoxDecoration(
                            color: index == i
                                ? AppColors.primaryDark
                                : AppColors.softPrimary,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            tabs[i].$2,
                            size: index == i ? 24 : 21,
                            color: index == i
                                ? Colors.white
                                : AppColors.primary.withValues(alpha: .72),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tabs[i].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: index == i
                                ? FontWeight.w900
                                : FontWeight.w600,
                            color: index == i
                                ? AppColors.primaryDark
                                : AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          width: 26,
                          height: 3,
                          decoration: BoxDecoration(
                            color: index == i
                                ? AppColors.primary
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// تبويب المزيد (بتصميم صنعاء كاش: بطاقة تدرج + بطاقات 2 أعمدة)
class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final u = auth.user!;
    final items = visibleServices(u);
    final cards = <({
      String title,
      String sub,
      IconData icon,
      Color color,
      VoidCallback onTap
    })>[
      if (u.hasAdminPanel)
        (
          title: 'لوحة الإدارة',
          sub: 'إدارة المستخدمين والكتالوج والمحاسبة',
          icon: Icons.admin_panel_settings,
          color: AppColors.primaryDark,
          onTap: () => push(context, const AdminPanel()),
        ),
      (
        title: 'الإشعارات',
        sub: 'إشعارات وتنبيهات الإدارة',
        icon: Icons.notifications_active_outlined,
        color: AppColors.info,
        onTap: () => push(context, const NotificationsScreen()),
      ),
      for (final s in items)
        (
          title: s.title,
          sub: s.subtitle,
          icon: s.icon,
          color: s.color,
          onTap: () => push(context, s.builder(context)),
        ),
    ];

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
            title: const Text('المزيد'),
            automaticallyImplyLeading: false,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => push(context, const DepositScreen()),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: AppColors.cardGradient,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: .24),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 28,
                    backgroundColor: Colors.white24,
                    child: Icon(Icons.monetization_on_outlined,
                        color: Colors.white, size: 32),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'مرحباً بك!',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Text(
                          'هل ترغب بتغذية حسابك بنفسك؟',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          u.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white),
                ],
              ),
            ),
          ),
          const SectionTitle('الخدمات الرئيسية'),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.08,
            ),
            itemCount: cards.length,
            itemBuilder: (c, i) {
              final cd = cards[i];
              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: cd.onTap,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: cd.color.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(cd.icon, color: cd.color, size: 28),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        cd.title,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        cd.sub,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: BorderSide(color: AppColors.danger.withValues(alpha: .4)),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => logoutConfirm(context),
            icon: const Icon(Icons.logout, color: AppColors.danger),
            label: const Text('تسجيل خروج',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
