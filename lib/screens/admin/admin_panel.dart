import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/supabase_config.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';
import '../services/customers_screen.dart';
import '../services/support_chat_screen.dart';
import '../services/txn_screens.dart';
import '../services/wifi_owner_screen.dart';
import 'admin_accounting.dart';
import 'admin_catalog.dart';
import 'admin_deposit_channels.dart';
import 'admin_gateway.dart';

/// لوحة الإدارة الكاملة (تظهر للمدير وموظفي الإدارة حسب صلاحياتهم)
class AdminPanel extends StatefulWidget {
  const AdminPanel({super.key});

  @override
  State<AdminPanel> createState() => _AdminPanelState();
}

class _AdminPanelState extends State<AdminPanel> {
  int _refreshKey = 0;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final u = auth.user!;
    final s = auth.settings;
    final isCloud = SupabaseConfig.isConnected;
    final activeAdsCount = s.ads.where((a) => a.active).length;
    final roleTitle =
        StaffRolePresets.detectTitle(u.role, u.activity, u.adminPerms);

    final hasPendingSection = u.adminCan(AdminPerms.users) ||
        u.adminCan(AdminPerms.orders) ||
        u.adminCan(AdminPerms.deposits);
    final hasTeamSection = u.adminCan(AdminPerms.users) ||
        u.adminCan(AdminPerms.settings) ||
        u.adminCan(AdminPerms.ads) ||
        u.adminCan(AdminPerms.catalog);
    final hasCatalogSection = u.adminCan(AdminPerms.catalog);
    final hasFinanceSection =
        u.adminCan(AdminPerms.users) || u.adminCan(AdminPerms.reports);
    final hasSupportSection = u.adminCan(AdminPerms.chats) ||
        u.adminCan(AdminPerms.notifications) ||
        u.adminCan(AdminPerms.settings);

    Future<void> goAndRefresh(Widget screen) async {
      await push(context, screen);
      if (mounted) setState(() => _refreshKey++);
    }

    final quickActions = <Widget>[
      if (u.adminCan(AdminPerms.users) || u.adminCan(AdminPerms.settings))
        _QuickActionBtn(
          label: 'المسؤولون والطاقم',
          icon: Icons.supervisor_account,
          color: AppColors.primaryDark,
          onTap: () => goAndRefresh(const AdminManagersScreen()),
        ),
      if (u.adminCan(AdminPerms.ads) ||
          u.adminCan(AdminPerms.settings) ||
          u.adminCan(AdminPerms.catalog))
        _QuickActionBtn(
          label: 'الإعلانات والبنرات',
          icon: Icons.campaign,
          color: const Color(0xFF8E24AA),
          onTap: () => goAndRefresh(const AdminAdsScreen()),
        ),
      if (u.adminCan(AdminPerms.catalog)) ...[
        _QuickActionBtn(
          label: 'صنعاء كاش API',
          icon: Icons.api,
          color: const Color(0xFF00695C),
          onTap: () => goAndRefresh(const AdminSanaaCashScreen()),
        ),
        _QuickActionBtn(
          label: 'ربط API الاتصالات',
          icon: Icons.hub,
          color: const Color(0xFFC2185B),
          onTap: () => goAndRefresh(const AdminProvidersScreen()),
        ),
        _QuickActionBtn(
          label: 'بوابة الكريمي والمحافظ',
          icon: Icons.bolt,
          color: AppColors.success,
          onTap: () => goAndRefresh(const AdminPaymentMethodsScreen()),
        ),
      ],
      if (u.adminCan(AdminPerms.users))
        _QuickActionBtn(
          label: 'توثيق الحسابات',
          icon: Icons.verified_user,
          color: AppColors.danger,
          onTap: () => goAndRefresh(
              const AdminUsersScreen(initialFilter: 'pending')),
        ),
      if (u.adminCan(AdminPerms.reports)) ...[
        _QuickActionBtn(
          label: 'الإقفال والأرباح',
          icon: Icons.assessment,
          color: const Color(0xFF00838F),
          onTap: () => goAndRefresh(const AdminAccountingScreen()),
        ),
        _QuickActionBtn(
          label: 'العمليات المعلّقة',
          icon: Icons.hourglass_top,
          color: AppColors.accent,
          onTap: () => goAndRefresh(
              const AdminAllTxnsScreen(initialFilter: TxnStatus.pending)),
        ),
      ],
    ];

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('لوحة الإدارة والتحكم'),
        actions: [
          if (u.adminCan(AdminPerms.ads) || u.adminCan(AdminPerms.settings))
            IconButton(
              tooltip: 'مركز الإعلانات والبنرات',
              icon: const Icon(Icons.campaign_outlined),
              onPressed: () => goAndRefresh(const AdminAdsScreen()),
            ),
          if (u.adminCan(AdminPerms.settings))
            IconButton(
              tooltip: 'إعدادات النظام وSupabase',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => goAndRefresh(const AdminSettingsScreen()),
            ),
          IconButton(
            tooltip: 'تحديث الإحصائيات',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _refreshKey++),
          ),
        ],
      ),
      body: FutureBuilder<Json>(
        key: ValueKey(_refreshKey),
        future: Db.instance.dashboard(),
        builder: (context, snap) {
          final d = snap.data ?? {};
          final pendingUsers = toI(d['pending_users']);
          final pendingReqs = toI(d['pending_requests']);
          final pendingDeps = toI(d['pending_deposits']);
          final totalUsers = toI(d['users']);
          final totalBal = toD(d['balances']);
          final todaySales = toD(d['today_sales']);

          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
            children: [
              // 1) بطاقة الهيرو التنفيذية
              _ExecutiveHero(
                userName: u.name,
                roleLabel: roleTitle,
                isCloud: isCloud,
                maintenance: s.maintenance,
                activeAdsCount: activeAdsCount,
                totalBalances: totalBal,
                todaySales: todaySales,
                onCloudTap: u.adminCan(AdminPerms.settings)
                    ? () => goAndRefresh(const AdminSettingsScreen())
                    : null,
              ),

              // 2) شريط الوصول السريع لبوابات الربط والمهام العاجلة
              if (quickActions.isNotEmpty) ...[
                const SizedBox(height: 16),
                const _GroupHeader(
                  title: 'الوصول السريع والإدارة الاحترافية',
                  icon: Icons.flash_on,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 94,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: quickActions.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => quickActions[i],
                  ),
                ),
              ],

              // 3) مؤشرات الأداء الفورية (KPIs)
              const SizedBox(height: 16),
              const _GroupHeader(
                title: 'مؤشرات الأداء اللحظية',
                icon: Icons.analytics_outlined,
                color: AppColors.primaryDark,
              ),
              const SizedBox(height: 8),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.68,
                children: [
                  _StatCard(
                    title: 'حسابات بانتظار التوثيق',
                    value: '$pendingUsers',
                    icon: Icons.verified_user,
                    color: AppColors.danger,
                    alert: pendingUsers > 0,
                    onTap: u.adminCan(AdminPerms.users)
                        ? () => goAndRefresh(
                            const AdminUsersScreen(initialFilter: 'pending'))
                        : null,
                  ),
                  _StatCard(
                    title: 'طلبات البرامج والألعاب',
                    value: '$pendingReqs',
                    icon: Icons.sports_esports,
                    color: AppColors.accent,
                    alert: pendingReqs > 0,
                    onTap: u.adminCan(AdminPerms.orders)
                        ? () => goAndRefresh(const AdminOrdersScreen())
                        : null,
                  ),
                  _StatCard(
                    title: 'طلبات التغذية المعلقة',
                    value: '$pendingDeps',
                    icon: Icons.account_balance_wallet,
                    color: AppColors.info,
                    alert: pendingDeps > 0,
                    onTap: u.adminCan(AdminPerms.deposits)
                        ? () => goAndRefresh(const AdminDepositsScreen())
                        : null,
                  ),
                  _StatCard(
                    title: 'إجمالي المستخدمين',
                    value: '$totalUsers',
                    icon: Icons.people,
                    color: AppColors.primary,
                    onTap: u.adminCan(AdminPerms.users)
                        ? () => goAndRefresh(const AdminUsersScreen())
                        : null,
                  ),
                ],
              ),

              // 4) فريق الإدارة والمسؤولون ومركز الإعلانات
              if (hasTeamSection) ...[
                const SizedBox(height: 18),
                const _GroupHeader(
                  title: 'المسؤولون وطاقم الإدارة والإعلانات',
                  icon: Icons.workspace_premium_outlined,
                  color: Color(0xFF3949AB),
                ),
                const SizedBox(height: 6),
                if (u.adminCan(AdminPerms.users) ||
                    u.adminCan(AdminPerms.settings))
                  _AdminTile(
                    title: 'إدارة المسؤولين وطاقم الإدارة',
                    subtitle:
                        'المدير العام، مسؤول الشحن، مسؤول الواتس، مسؤول الدعم الفني وتوزيع الصلاحيات',
                    icon: Icons.supervisor_account,
                    color: const Color(0xFF3949AB),
                    onTap: () => goAndRefresh(const AdminManagersScreen()),
                  ),
                if (u.adminCan(AdminPerms.ads) ||
                    u.adminCan(AdminPerms.settings) ||
                    u.adminCan(AdminPerms.catalog))
                  _AdminTile(
                    title: 'مركز الإعلانات والبنرات والشريط الإخباري',
                    subtitle:
                        'إضافة العروض الترويجية، البنرات الملونة والمصورة، وتوجيه الإعلانات',
                    icon: Icons.campaign_rounded,
                    color: const Color(0xFF8E24AA),
                    badgeCount: activeAdsCount,
                    onTap: () => goAndRefresh(const AdminAdsScreen()),
                  ),
              ],

              // 5) الطلبات والمراجعات الفورية
              if (hasPendingSection) ...[
                const SizedBox(height: 16),
                const _GroupHeader(
                  title: 'الطلبات والمراجعات الفورية',
                  icon: Icons.pending_actions,
                  color: AppColors.danger,
                ),
                const SizedBox(height: 6),
                if (u.adminCan(AdminPerms.users))
                  _AdminTile(
                    title: 'طلبات فتح الحسابات (توثيق البطاقة / الجواز)',
                    subtitle:
                        'مراجعة صور البطائق والجوازات والموافقة على تفعيل حسابات العملاء',
                    icon: Icons.badge,
                    color: AppColors.danger,
                    badgeCount: pendingUsers,
                    onTap: () => goAndRefresh(
                        const AdminUsersScreen(initialFilter: 'pending')),
                  ),
                if (u.adminCan(AdminPerms.orders))
                  _AdminTile(
                    title: 'طلبات شحن البرامج والألعاب (تواصل واتساب)',
                    subtitle:
                        'عرض طلبات العملاء والتواصل معهم عبر واتساب واعتماد التنفيذ',
                    icon: Icons.apps,
                    color: AppColors.accent,
                    badgeCount: pendingReqs,
                    onTap: () => goAndRefresh(const AdminOrdersScreen()),
                  ),
                if (u.adminCan(AdminPerms.deposits))
                  _AdminTile(
                    title: 'طلبات تغذية الرصيد',
                    subtitle:
                        'مراجعة الحوالات البنكية والمحافظ وإيداع الرصيد للعميل',
                    icon: Icons.account_balance,
                    color: AppColors.success,
                    badgeCount: pendingDeps,
                    onTap: () => goAndRefresh(const AdminDepositsScreen()),
                  ),
              ],

              if (hasCatalogSection) ...[
                const SizedBox(height: 16),
                const _GroupHeader(
                  title: 'بوابات الربط الإلكتروني والكتالوج (API & Catalog)',
                  icon: Icons.api,
                  color: Color(0xFFC2185B),
                ),
                const SizedBox(height: 6),
                _AdminTile(
                  title: 'بوابة صنعاء كاش المتكاملة (SanaaCash API)',
                  subtitle:
                      'فحص رصيد الوكيل، حالة العمليات، Webhook، وإعدادات الربط الأوتوماتيكي',
                  icon: Icons.api,
                  color: const Color(0xFF00695C),
                  onTap: () => goAndRefresh(const AdminSanaaCashScreen()),
                ),
                _AdminTile(
                  title: 'الشركات والباقات وربط API الاتصالات',
                  subtitle:
                      'إدارة الباقات وأسعار السوق وربط API شركات الاتصالات والإنترنت',
                  icon: Icons.sim_card,
                  color: const Color(0xFFC2185B),
                  onTap: () => goAndRefresh(const AdminProvidersScreen()),
                ),
                if (u.isAdmin || u.adminCan(AdminPerms.deposits))
                  _AdminTile(
                    title: 'طرق وحسابات التغذية والبنوك وشركات الصرافة',
                    subtitle:
                        'إدارة طرق التغذية اليدوية، البنوك والحسابات البنكية، شركات الصرافة والمستلمين',
                    icon: Icons.account_balance,
                    color: const Color(0xFF5E35B1),
                    onTap: () =>
                        goAndRefresh(const AdminDepositChannelsScreen()),
                  ),
                _AdminTile(
                  title: 'إدارة شبكات الواي فاي والكروت',
                  subtitle:
                      'إدارة جميع الشبكات وربط كل شبكة بصاحبها وإدخال الكروت',
                  icon: Icons.wifi,
                  color: const Color(0xFF00897B),
                  onTap: () =>
                      goAndRefresh(const WifiOwnerScreen(adminMode: true)),
                ),
                _AdminTile(
                  title: 'إدارة البرامج والألعاب وعروض الشحن',
                  subtitle: 'إضافة وتعديل الألعاب والبرامج وفئات الأسعار',
                  icon: Icons.videogame_asset,
                  color: const Color(0xFF1E88E5),
                  onTap: () => goAndRefresh(const AdminProductsScreen()),
                ),
              ],

              if (hasFinanceSection) ...[
                const SizedBox(height: 16),
                const _GroupHeader(
                  title: 'إدارة الحسابات والرقابة المالية',
                  icon: Icons.account_balance_outlined,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 6),
                if (u.adminCan(AdminPerms.users))
                  _AdminTile(
                    title: 'إدارة المستخدمين والصلاحيات والأرصدة',
                    subtitle:
                        'تعديل الصلاحيات، الأدوار، العمولات، وإيداع أو خصم الرصيد',
                    icon: Icons.manage_accounts,
                    color: AppColors.primary,
                    onTap: () => goAndRefresh(const AdminUsersScreen()),
                  ),
                if (u.adminCan(AdminPerms.reports)) ...[
                  _AdminTile(
                    title: 'الإقفال اليومي والشهري والأرباح وأسعار الصرف',
                    subtitle:
                        'الأرباح، العمولات، المصروفات، الإقفالات، أسعار الصرف وتصدير Excel وPDF',
                    icon: Icons.assessment,
                    color: const Color(0xFF00838F),
                    onTap: () => goAndRefresh(const AdminAccountingScreen()),
                  ),
                  _AdminTile(
                    title: 'سجل جميع العمليات المالية والعمليات المعلّقة',
                    subtitle:
                        'تتبع كافة العمليات وحسم عمليات التسديد المعلّقة بالنجاح أو الاسترجاع',
                    icon: Icons.receipt_long,
                    color: const Color(0xFF455A64),
                    onTap: () => goAndRefresh(const AdminAllTxnsScreen()),
                  ),
                ],
                if (u.isAdmin)
                  _AdminTile(
                    title: 'سجل تدقيق التعديلات والإعدادات (Audit Log)',
                    subtitle:
                        'تتبع تغييرات نوع الحساب، معاملات التحويل، بوابات الربط واعتماد التغذية',
                    icon: Icons.policy_outlined,
                    color: const Color(0xFF283593),
                    onTap: () => goAndRefresh(const AdminAuditLogsScreen()),
                  ),
              ],

              if (hasSupportSection) ...[
                const SizedBox(height: 16),
                const _GroupHeader(
                  title: 'الدعم الفني وإعدادات النظام',
                  icon: Icons.tune,
                  color: AppColors.primaryDark,
                ),
                const SizedBox(height: 6),
                if (u.adminCan(AdminPerms.chats))
                  _AdminTile(
                    title: 'محادثات الدعم الفني (شآت آب)',
                    subtitle: 'الرد المباشر على رسائل واستفسارات العملاء',
                    icon: Icons.support_agent,
                    color: const Color(0xFF00ACC1),
                    onTap: () => goAndRefresh(const AdminChatsScreen()),
                  ),
                if (u.adminCan(AdminPerms.notifications))
                  _AdminTile(
                    title: 'إرسال الإشعارات والتنبيهات',
                    subtitle:
                        'إرسال إشعار عام لجميع المستخدمين أو لحساب محدد',
                    icon: Icons.notifications_active,
                    color: const Color(0xFF8E24AA),
                    onTap: () => goAndRefresh(const AdminNotificationsScreen()),
                  ),
                if (u.adminCan(AdminPerms.settings))
                  _AdminTile(
                    title: 'إعدادات التطبيق وربط Supabase',
                    subtitle:
                        'اسم التطبيق، سعر الصرف، عمولة التحويل، وضع الصيانة، وربط السحابة',
                    icon: Icons.settings,
                    color: AppColors.primaryDark,
                    onTap: () => goAndRefresh(const AdminSettingsScreen()),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ExecutiveHero extends StatelessWidget {
  final String userName;
  final String roleLabel;
  final bool isCloud;
  final bool maintenance;
  final int activeAdsCount;
  final double totalBalances;
  final double todaySales;
  final VoidCallback? onCloudTap;
  const _ExecutiveHero({
    required this.userName,
    required this.roleLabel,
    required this.isCloud,
    required this.maintenance,
    required this.activeAdsCount,
    required this.totalBalances,
    required this.todaySales,
    this.onCloudTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDark.withValues(alpha: .28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            left: -24,
            top: -24,
            child: CircleAvatar(
              radius: 56,
              backgroundColor: Colors.white.withValues(alpha: .06),
            ),
          ),
          Positioned(
            right: -18,
            bottom: -28,
            child: CircleAvatar(
              radius: 46,
              backgroundColor: AppColors.accent.withValues(alpha: .10),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: Colors.white.withValues(alpha: .16),
                      child: const Icon(Icons.admin_panel_settings,
                          color: AppColors.yellow, size: 24),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              roleLabel,
                              style: const TextStyle(
                                color: AppColors.yellow,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: onCloudTap,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: (isCloud
                                  ? AppColors.success
                                  : AppColors.accent)
                              .withValues(alpha: .22),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: (isCloud
                                    ? AppColors.success
                                    : AppColors.accent)
                                .withValues(alpha: .7),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isCloud ? Icons.cloud_done : Icons.smartphone,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              isCloud ? 'Supabase متصل ☁️' : 'تخزين محلي 📱',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _StatusPill(
                      label: maintenance ? 'وضع الصيانة مفعّل' : 'النظام متاح الآن',
                      icon: maintenance ? Icons.build_circle : Icons.check_circle,
                      color: maintenance ? AppColors.accent : AppColors.success,
                    ),
                    _StatusPill(
                      label: '$activeAdsCount إعلان نشط',
                      icon: Icons.campaign,
                      color: AppColors.yellow,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _HeroMetricBox(
                        label: 'إجمالي أرصدة العملاء',
                        value: '${money(totalBalances)} ر.ي',
                        icon: Icons.savings,
                        iconColor: AppColors.yellow,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _HeroMetricBox(
                        label: 'مبيعات اليوم',
                        value: '${money(todaySales)} ر.ي',
                        icon: Icons.trending_up,
                        iconColor: const Color(0xFF80CBC4),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  const _StatusPill({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .11),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroMetricBox extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;
  const _HeroMetricBox({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: .18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 17),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _QuickActionBtn({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 116,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: .22)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  const _GroupHeader({
    required this.title,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 14,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final bool alert;
  final VoidCallback? onTap;
  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.alert = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: color.withValues(alpha: alert ? .45 : .18),
              width: alert ? 1.4 : 1),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: .07),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Row(
            children: [
              Container(width: 5, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: color.withValues(alpha: .12),
                        child: Icon(icon, color: color, size: 22),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(value,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w900,
                                          color: color)),
                                ),
                                if (alert) ...[
                                  const SizedBox(width: 5),
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            Text(title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    height: 1.25)),
                          ],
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

class _AdminTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final int badgeCount;
  final VoidCallback onTap;
  const _AdminTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE6E4EE)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .03),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(title,
                            style: const TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 14)),
                      ),
                      if (badgeCount > 0)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$badgeCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: const TextStyle(
                          color: AppColors.muted, fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// 1. إدارة المستخدمين وتوثيق البطائق والجوازات والصلاحيات
// =============================================================================
class AdminUsersScreen extends StatefulWidget {
  final String initialFilter; // 'all' | 'pending' | 'active' | 'suspended'
  const AdminUsersScreen({super.key, this.initialFilter = 'all'});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  late String _filter = widget.initialFilter;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_filter == 'pending'
            ? 'طلبات توثيق وتفعيل الحسابات'
            : 'إدارة المستخدمين والصلاحيات'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => push(context, const AddCustomerScreen()),
        icon: const Icon(Icons.person_add),
        label: const Text('إضافة مستخدم'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                SearchField(
                  hint: 'بحث بالاسم أو الهاتف أو رقم الحساب...',
                  onChanged: (v) => setState(() => _q = v.trim()),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in [
                        ('all', 'الكل'),
                        ('pending', 'بانتظار الموافقة'),
                        ('active', 'الفعالون'),
                        ('rejected', 'المرفوضون'),
                        ('suspended', 'الموقوفون'),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            label: Text(f.$2),
                            selected: _filter == f.$1,
                            onSelected: (_) =>
                                setState(() => _filter = f.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamView<List<AppUser>>(
              stream: Db.instance.allUsers(),
              builder: (context, users) {
                var list = users;
                if (_filter != 'all') {
                  list = list.where((u) => u.status == _filter).toList();
                }
                if (_q.isNotEmpty) {
                  list = list
                      .where((u) =>
                          u.name.contains(_q) ||
                          u.phone.contains(_q) ||
                          '${u.accountNumber}'.contains(_q))
                      .toList();
                }
                if (list.isEmpty) {
                  return const EmptyView(
                    icon: Icons.people_outline,
                    text: 'لا توجد حسابات مطابقة',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final item = list[i];
                    return WhiteCard(
                      child: InkWell(
                        onTap: () =>
                            push(context, AdminUserDetailScreen(user: item)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: UserStatus.color(item.status)
                                      .withValues(alpha: .15),
                                  child: Icon(Icons.person,
                                      color: UserStatus.color(item.status)),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(item.name,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 15)),
                                      Text(
                                        'هاتف: ${item.phone} • حساب #${item.accountNumber} • ${Roles.label(item.role)}',
                                        style: const TextStyle(
                                            color: AppColors.muted,
                                            fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('${money(item.balance)} ر',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            color: AppColors.primary)),
                                    Text(
                                      UserStatus.label(item.status),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: UserStatus.color(item.status),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            if (item.isPending) ...[
                              const Divider(height: 18),
                              Text(
                                  'الوثيقة: ${item.docType} (${item.docNumber.isEmpty ? 'بدون رقم' : item.docNumber}) • العنوان: ${item.address}',
                                  style: const TextStyle(fontSize: 12)),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                          backgroundColor: AppColors.success),
                                      onPressed: () => runBusy(
                                        context,
                                        () => Db.instance.updateUser(item,
                                            status: UserStatus.active),
                                        success:
                                            'تم قبول وتفعيل حساب ${item.name}',
                                      ),
                                      icon: const Icon(Icons.check, size: 18),
                                      label: const Text('موافقة وتفعيل'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    onPressed: () => push(context,
                                        AdminUserDetailScreen(user: item)),
                                    icon: const Icon(Icons.visibility, size: 18),
                                    label: const Text('فحص الوثيقة'),
                                  ),
                                ],
                              ),
                            ],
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
}

/// شاشة تفاصيل المستخدم في الإدارة: فحص صورة الهوية، الموافقة/الرفض، تعديل الصلاحيات، وإيداع/خصم الرصيد
class AdminUserDetailScreen extends StatefulWidget {
  final AppUser user;
  const AdminUserDetailScreen({super.key, required this.user});

  @override
  State<AdminUserDetailScreen> createState() => _AdminUserDetailScreenState();
}

class _AdminUserDetailScreenState extends State<AdminUserDetailScreen> {
  late String _role;
  late String _status;
  late String _region;
  late String _currency;
  late TextEditingController _commCtrl;
  late TextEditingController _nameCtrl;
  late TextEditingController _addrCtrl;
  late TextEditingController _actCtrl;
  late Map<String, bool> _perms;
  late Map<String, bool> _adminPerms;

  @override
  void initState() {
    super.initState();
    final u = widget.user;
    _role = u.role;
    _status = u.status;
    _region = u.region;
    _currency = u.currency;
    _commCtrl = TextEditingController(text: '${u.commissionRate}');
    _nameCtrl = TextEditingController(text: u.name);
    _addrCtrl = TextEditingController(text: u.address);
    _actCtrl = TextEditingController(text: u.activity);
    _perms = {
      for (final k in Perms.labels.keys) k: u.permissions[k] ?? false,
    };
    _adminPerms = {
      for (final k in AdminPerms.labels.keys) k: u.adminPerms[k] ?? false,
    };
  }

  Future<void> _save() async {
    String reason = widget.user.rejectionReason;
    if (_status == UserStatus.rejected) {
      final r = await promptText(
        context,
        title: 'سبب رفض الحساب',
        label: 'اكتب سبب الرفض ليظهر للعميل',
        initial: reason,
        required: true,
      );
      if (r == null) return;
      reason = r;
    }
    if (!mounted) return;
    final isCurrentAdmin = context.read<AuthService>().user?.isAdmin == true;
    await runBusy(
      context,
      () async {
        await Db.instance.updateUser(
          widget.user,
          role: _role,
          status: _status,
          commission: parseNum(_commCtrl.text),
          permissions: _perms,
          adminPerms: _adminPerms,
          reason: reason,
          name: _nameCtrl.text.trim(),
          address: _addrCtrl.text.trim(),
          activity: _actCtrl.text.trim(),
        );
        if (isCurrentAdmin &&
            (_region != widget.user.region ||
                _currency != widget.user.currency)) {
          await Db.instance
              .adminSetUserRegion(widget.user.id, _region, _currency);
        }
      },
      success: 'تم حفظ بيانات وصلاحيات المستخدم',
    );
  }

  Future<void> _resetPassword() async {
    final passCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('تغيير كلمة مرور ${widget.user.name}'),
        content: TextField(
          controller: passCtrl,
          obscureText: true,
          decoration: const InputDecoration(
              hintText: 'كلمة المرور الجديدة (6 أحرف على الأقل)'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('تحديث كلمة المرور')),
        ],
      ),
    );
    if (ok == true && mounted) {
      final p = passCtrl.text.trim();
      if (p.length < 6) {
        showMsg(context, 'كلمة المرور يجب أن تكون 6 أحرف على الأقل',
            error: true);
        return;
      }
      await runBusy(
        context,
        () => Db.instance.adminResetPassword(widget.user.id, p),
        success: 'تم تغيير كلمة مرور المستخدم بنجاح',
      );
    }
  }

  Future<void> _adjustBalance(bool credit) async {
    final amtCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(credit ? 'إيداع رصيد للعميل' : 'خصم رصيد من العميل'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: 'المبلغ بالريال'),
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
            style: FilledButton.styleFrom(
                backgroundColor: credit ? AppColors.success : AppColors.danger),
            onPressed: () => Navigator.pop(c, true),
            child: Text(credit ? 'إيداع' : 'خصم'),
          ),
        ],
      ),
    );
    if (ok == true && parseNum(amtCtrl.text) > 0 && mounted) {
      await runBusy(
        context,
        () => Db.instance.adjustBalance(
          widget.user.id,
          parseNum(amtCtrl.text),
          credit,
          noteCtrl.text.trim(),
        ),
        success: credit ? 'تم إيداع الرصيد بنجاح' : 'تم خصم الرصيد بنجاح',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    return Scaffold(
      appBar: AppBar(
        title: Text(u.name),
        actions: [
          IconButton(
            tooltip: 'مراسلة واتساب',
            icon: const Icon(Icons.chat),
            onPressed: () => openWhatsApp(context,
                phone: u.phone, message: 'مرحباً ${u.name} - إدارة اليوسفي نت'),
          ),
          IconButton(
            tooltip: 'سجل عمليات العميل',
            icon: const Icon(Icons.receipt_long),
            onPressed: () => push(context,
                TxnListScreen(title: 'عمليات ${u.name}', userId: u.id)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // بطاقة الرصيد والإيداع/الخصم المباشر
          WhiteCard(
            child: Column(
              children: [
                Text('حساب #${u.accountNumber} • هاتف: ${u.phone}',
                    style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 6),
                Text('${money(u.balance)} ريال',
                    style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.primary)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success),
                        onPressed: () => _adjustBalance(true),
                        icon: const Icon(Icons.add),
                        label: const Text('إيداع رصيد'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.danger),
                        onPressed: () => _adjustBalance(false),
                        icon: const Icon(Icons.remove),
                        label: const Text('خصم رصيد'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _resetPassword,
                    icon: const Icon(Icons.lock_reset, color: AppColors.primary),
                    label: const Text('تغيير كلمة مرور المستخدم'),
                  ),
                ),
              ],
            ),
          ),

          // بطاقة الهوية / الجواز المرفق
          const SectionTitle('توثيق الهوية (البطاقة / الجواز)'),
          WhiteCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoRow('نوع الوثيقة', u.docType),
                InfoRow('رقم الوثيقة',
                    u.docNumber.isEmpty ? 'غير مدخل' : u.docNumber),
                const SizedBox(height: 8),
                _DocImageView(docImage: u.docImage),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: AppColors.success),
                        onPressed: () {
                          setState(() => _status = UserStatus.active);
                          _save();
                        },
                        icon: const Icon(Icons.verified),
                        label: const Text('قبول وتفعيل الحساب'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger),
                        onPressed: () {
                          setState(() => _status = UserStatus.rejected);
                          _save();
                        },
                        icon: const Icon(Icons.close),
                        label: const Text('رفض الوثيقة'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // تعيين سريع كمسؤول قسم (قوالب جاهزة)
          const SectionTitle('تعيين سريع كمسؤول قسم (قوالب جاهزة)'),
          WhiteCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'اختر دوراً وظيفياً جاهزاً لتطبيق الصلاحيات والمسمى بضغطة واحدة، ثم اضغط حفظ:',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in StaffRolePresets.all)
                      ActionChip(
                        avatar:
                            Icon(preset.icon, size: 17, color: preset.color),
                        label: Text(
                          preset.title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                        backgroundColor: StaffRolePresets.detectTitle(
                                    _role, _actCtrl.text, _adminPerms) ==
                                preset.title
                            ? preset.color.withValues(alpha: .16)
                            : Colors.white,
                        side: BorderSide(
                          color: StaffRolePresets.detectTitle(
                                      _role, _actCtrl.text, _adminPerms) ==
                                  preset.title
                              ? preset.color
                              : const Color(0xFFE0DDE8),
                        ),
                        onPressed: () {
                          setState(() {
                            _role = preset.role;
                            _status = UserStatus.active;
                            _actCtrl.text = preset.title;
                            _adminPerms =
                                StaffRolePresets.fullAdminPerms(preset);
                          });
                          showMsg(context,
                              'تم تجهيز صلاحيات "${preset.title}" — اضغط حفظ لاعتمادها');
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),

          // البيانات الأساسية والدور والحالة
          const SectionTitle('البيانات والدور والحالة'),
          WhiteCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppField(
                    controller: _nameCtrl, label: 'الاسم', icon: Icons.person),
                AppField(
                    controller: _actCtrl,
                    label: 'النشاط التجاري',
                    icon: Icons.store),
                AppField(
                    controller: _addrCtrl,
                    label: 'العنوان',
                    icon: Icons.location_on),
                AppField(
                  controller: _commCtrl,
                  label: 'نسبة العمولة %',
                  icon: Icons.percent,
                  keyboard: TextInputType.number,
                ),
                const Text('الدور في النظام',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final r in Roles.all)
                      ChoiceChip(
                        label: Text(Roles.label(r)),
                        selected: _role == r,
                        onSelected: (_) => setState(() {
                          _role = r;
                          if (r == Roles.wifiOwner) {
                            _perms[Perms.wifiOwner] = true;
                          }
                          if (r == Roles.agent) {
                            _perms[Perms.agent] = true;
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('حالة الحساب',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final s in [
                      UserStatus.active,
                      UserStatus.pending,
                      UserStatus.rejected,
                      UserStatus.suspended,
                    ])
                      ChoiceChip(
                        label: Text(UserStatus.label(s)),
                        selected: _status == s,
                        onSelected: (_) => setState(() => _status = s),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('نوع الحساب والعملة المعتمدة (للمدير فقط)',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                if (context.watch<AuthService>().user?.isAdmin == true)
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('شمال - الريال القديم'),
                        selected: _region == 'north' && _currency == 'old_yer',
                        onSelected: (_) => setState(() {
                          _region = 'north';
                          _currency = 'old_yer';
                        }),
                      ),
                      ChoiceChip(
                        label: const Text('جنوب - الريال الجديد'),
                        selected: _region == 'south' && _currency == 'new_yer',
                        onSelected: (_) => setState(() {
                          _region = 'south';
                          _currency = 'new_yer';
                        }),
                      ),
                    ],
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blueGrey.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'الحالي: ${_region == 'south' ? 'جنوب - ريال جديد' : 'شمال - ريال قديم'} • تعديله متاح للمدير العام فقط',
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.muted),
                    ),
                  ),
              ],
            ),
          ),

          // صلاحيات الخدمات
          const SectionTitle('صلاحيات الخدمات للعميل'),
          WhiteCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                for (final e in Perms.labels.entries)
                  SwitchListTile(
                    title: Text(e.value,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(Perms.descriptions[e.key] ?? '',
                        style: const TextStyle(fontSize: 12)),
                    value: _perms[e.key] ?? false,
                    onChanged: (v) => setState(() => _perms[e.key] = v),
                  ),
              ],
            ),
          ),

          if (_role == Roles.staff) ...[
            const SectionTitle('صلاحيات موظف الإدارة'),
            WhiteCard(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  for (final e in AdminPerms.labels.entries)
                    SwitchListTile(
                      title: Text(e.value,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      value: _adminPerms[e.key] ?? false,
                      onChanged: (v) => setState(() => _adminPerms[e.key] = v),
                    ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('حفظ جميع التعديلات والصلاحيات'),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}

class _DocImageView extends StatelessWidget {
  final String docImage;
  const _DocImageView({required this.docImage});

  @override
  Widget build(BuildContext context) {
    if (docImage.isEmpty) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.field,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Text('لم يتم إرفاق صورة وثيقة لهذا الحساب',
            style: TextStyle(color: AppColors.muted)),
      );
    }
    if (docImage.startsWith('data:image') || docImage.length > 300) {
      try {
        final raw = docImage.contains(',')
            ? docImage.split(',').last
            : docImage;
        final bytes = base64Decode(raw);
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.memory(bytes, height: 220, width: double.infinity, fit: BoxFit.cover),
        );
      } catch (_) {}
    }
    return FutureBuilder<String?>(
      future: Db.instance.docUrl(docImage),
      builder: (c, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const SizedBox(height: 140, child: LoadingView());
        }
        final url = snap.data;
        if (url == null || url.isEmpty) {
          return const Text('تعذر تحميل صورة الوثيقة');
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.network(url,
              height: 220, width: double.infinity, fit: BoxFit.cover),
        );
      },
    );
  }
}

// =============================================================================
// 2. طلبات شحن البرامج والألعاب (مع تواصل واتساب مباشر مع العميل)
// =============================================================================
class AdminOrdersScreen extends StatefulWidget {
  const AdminOrdersScreen({super.key});

  @override
  State<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends State<AdminOrdersScreen> {
  String _filter = TxnStatus.pending;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طلبات شحن البرامج والألعاب')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final s in [
                  (TxnStatus.pending, 'قيد التنفيذ'),
                  (TxnStatus.success, 'مكتملة'),
                  (TxnStatus.failed, 'مرفوضة'),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(s.$2),
                      selected: _filter == s.$1,
                      onSelected: (_) => setState(() => _filter = s.$1),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: StreamView<List<ServiceRequest>>(
              stream: Db.instance.allRequests(),
              builder: (context, reqs) {
                final list =
                    reqs.where((r) => r.status == _filter).toList();
                if (list.isEmpty) {
                  return const EmptyView(
                      text: 'لا توجد طلبات في هذا القسم حالياً');
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final r = list[i];
                    return WhiteCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                r.kind == 'game'
                                    ? Icons.sports_esports
                                    : Icons.apps,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(r.productName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16)),
                              ),
                              StatusChip(r.status),
                            ],
                          ),
                          const Divider(height: 16),
                          Text(
                              'العميل: ${r.userName} (حساب #${r.accountNumber})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          Text('رقم هاتف العميل: ${r.userPhone}'),
                          Text('المعرف / الرقم المطلوب شحنه: ${r.target}',
                              style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800)),
                          Text('الكمية / المبلغ المطلوب: ${r.quantity}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          if (r.note.isNotEmpty) Text('ملاحظة: ${r.note}'),
                          Text(fmtDate(r.createdAt),
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 12)),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF25D366)),
                                onPressed: () => openWhatsApp(
                                  context,
                                  phone: r.userPhone,
                                  message:
                                      'مرحباً ${r.userName}، معك إدارة اليوسفي نت بخصوص طلبك لشحن (${r.productName}) - المعرف: (${r.target}) - الكمية: (${r.quantity})',
                                ),
                                icon: const Icon(Icons.chat, size: 18),
                                label: const Text('تواصل واتساب مع العميل'),
                              ),
                              if (r.status == TxnStatus.pending) ...[
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.success),
                                  onPressed: () async {
                                    final note = await promptText(
                                      context,
                                      title: 'تأكيد إتمام الشحن',
                                      label: 'ملاحظة للعميل (اختياري)',
                                      initial: 'تم الشحن بنجاح',
                                    );
                                    if (note != null && context.mounted) {
                                      await runBusy(
                                        context,
                                        () => Db.instance.setRequestStatus(
                                            r.id, TxnStatus.success, note),
                                        success: 'تم اعتماد الطلب كمكتمل',
                                      );
                                    }
                                  },
                                  icon: const Icon(Icons.check, size: 18),
                                  label: const Text('تم الشحن'),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.danger),
                                  onPressed: () async {
                                    final note = await promptText(
                                      context,
                                      title: 'رفض الطلب',
                                      label: 'سبب الرفض',
                                      required: true,
                                    );
                                    if (note != null && context.mounted) {
                                      await runBusy(
                                        context,
                                        () => Db.instance.setRequestStatus(
                                            r.id, TxnStatus.failed, note),
                                        success: 'تم رفض الطلب',
                                      );
                                    }
                                  },
                                  icon: const Icon(Icons.close, size: 18),
                                  label: const Text('رفض'),
                                ),
                              ],
                            ],
                          ),
                        ],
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
}

// =============================================================================
// 3. طلبات تغذية الرصيد
// =============================================================================
class AdminDepositsScreen extends StatefulWidget {
  const AdminDepositsScreen({super.key});

  @override
  State<AdminDepositsScreen> createState() => _AdminDepositsScreenState();
}

class _AdminDepositsScreenState extends State<AdminDepositsScreen> {
  String _filter = TxnStatus.pending;
  String _dateRange = 'all'; // 'all' | 'today' | 'week' | 'month'
  String _q = '';

  bool _matchesDate(DateTime? dt) {
    if (_dateRange == 'all' || dt == null) return true;
    final now = DateTime.now();
    if (_dateRange == 'today') {
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }
    if (_dateRange == 'week') {
      return now.difference(dt).inDays <= 7;
    }
    if (_dateRange == 'month') {
      return dt.year == now.year && dt.month == now.month;
    }
    return true;
  }

  Future<void> _previewReceipt(DepositRequest d) async {
    final url = await Db.instance.receiptUrl(d.receiptPath);
    if (!mounted) return;
    if (url == null || url.isEmpty) {
      showMsg(context, 'تعذر تحميل صورة الإيصال', error: true);
      return;
    }
    await showDialog(
      context: context,
      builder: (c) => Dialog(
        insetPadding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: Text('إيصال الطلب ${d.displayNumber}'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(c),
                ),
              ],
            ),
            SizedBox(
              height: MediaQuery.of(c).size.height * .65,
              width: double.infinity,
              child: InteractiveViewer(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  loadingBuilder: (_, child, prog) =>
                      prog == null ? child : const LoadingView(),
                  errorBuilder: (_, __, ___) => const Center(
                    child: Text('تعذر عرض الصورة'),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                '${d.userName} • ${money(d.amount)} ${d.currency} • مرجع: ${d.reference}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _approveDialog(DepositRequest d) async {
    final amtCtrl = TextEditingController(text: '${d.amount}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('اعتماد طلب التغذية ${d.displayNumber}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InfoRow('العميل', '${d.userName} (#${d.accountNumber})'),
              InfoRow('الطريقة', d.methodName),
              InfoRow('المبلغ المرسل', '${money(d.amount)} ${d.currency}'),
              InfoRow('المرجع', d.reference),
              if (d.currency != 'YER') ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'تنبيه: الإيداع بعملة ${d.currency} — أدخل أدناه صافي المبلغ الذي سيُضاف إلى رصيد العميل بعملة حسابه.',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF6D4C00)),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              AppField(
                controller: amtCtrl,
                label: 'المبلغ المعتمد لإضافته لمحفظة العميل',
                icon: Icons.payments,
                keyboard: const TextInputType.numberWithOptions(decimal: true),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء')),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: () => Navigator.pop(c, true),
            icon: const Icon(Icons.check),
            label: const Text('اعتماد وإضافة للرصيد'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final approvedAmt = parseNum(amtCtrl.text);
    if (approvedAmt <= 0) {
      showMsg(context, 'أدخل مبلغاً صحيحاً للاعتماد', error: true);
      return;
    }
    await runBusy(
      context,
      () => Db.instance.approveDeposit(d.id, amount: approvedAmt),
      success:
          'تم اعتماد الطلب ${d.displayNumber} وإضافة ${money(approvedAmt)} لحساب ${d.userName}',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مراجعة واعتماد طلبات التغذية')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: SearchField(
              hint: 'ابحث برقم الطلب # أو المرجع أو اسم العميل...',
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final s in [
                    (TxnStatus.pending, 'المعلقة'),
                    (TxnStatus.success, 'المقبولة'),
                    (TxnStatus.failed, 'المرفوضة'),
                    ('all', 'الكل'),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        label: Text(s.$2),
                        selected: _filter == s.$1,
                        onSelected: (_) => setState(() => _filter = s.$1),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final dt in const [
                    ('all', 'كل الأوقات'),
                    ('today', 'اليوم'),
                    ('week', 'آخر 7 أيام'),
                    ('month', 'هذا الشهر'),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: FilterChip(
                        label: Text(dt.$2, style: const TextStyle(fontSize: 12)),
                        selected: _dateRange == dt.$1,
                        onSelected: (_) => setState(() => _dateRange = dt.$1),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: StreamView<List<DepositRequest>>(
              stream: Db.instance.allDeposits(),
              builder: (context, deps) {
                var list = deps.where((d) {
                  if (_filter != 'all' && d.status != _filter) return false;
                  if (!_matchesDate(d.createdAt)) return false;
                  if (_q.isNotEmpty) {
                    final q = _q.toLowerCase();
                    final hit = d.userName.toLowerCase().contains(q) ||
                        '${d.accountNumber}'.contains(q) ||
                        d.displayNumber.toLowerCase().contains(q) ||
                        d.reference.toLowerCase().contains(q) ||
                        d.bankName.toLowerCase().contains(q) ||
                        d.exchangeCompanyName.toLowerCase().contains(q);
                    if (!hit) return false;
                  }
                  return true;
                }).toList();
                if (list.isEmpty) {
                  return const EmptyView(text: 'لا توجد طلبات تغذية مطابقة');
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final d = list[i];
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
                                        fontWeight: FontWeight.w900,
                                        fontSize: 15)),
                              ),
                              StatusChip(d.status),
                            ],
                          ),
                          const Divider(height: 14),
                          Text(
                              'العميل: ${d.userName} (حساب #${d.accountNumber})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          Text('المبلغ: ${money(d.amount)} ${d.currency}',
                              style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16)),
                          Text('رقم الإشعار / الحوالة: ${d.reference}'),
                          Text('المرسل / المودع: ${d.senderName}'
                              '${d.senderPhone.isNotEmpty ? ' • ${d.senderPhone}' : ''}'),
                          if (d.bankName.isNotEmpty)
                            Text('البنك: ${d.bankName}${d.bankAccountNumber.isNotEmpty ? ' (${d.bankAccountNumber})' : ''}'),
                          if (d.exchangeCompanyName.isNotEmpty)
                            Text('شركة الصرافة: ${d.exchangeCompanyName}'),
                          if (d.receiverName.isNotEmpty)
                            Text('المستلم: ${d.receiverName}'
                                '${d.receiverPhone.isNotEmpty ? ' • ${d.receiverPhone}' : ''}'),
                          if (d.userNote.isNotEmpty)
                            Text('ملاحظة العميل: ${d.userNote}'),
                          if (d.rejectionReason.isNotEmpty)
                            Text('سبب الرفض: ${d.rejectionReason}',
                                style: const TextStyle(
                                    color: AppColors.danger,
                                    fontWeight: FontWeight.w700)),
                          if (d.reviewedByName.isNotEmpty)
                            Text(
                                'تمت المراجعة بواسطة: ${d.reviewedByName}${d.reviewedAt != null ? ' • ${fmtDate(d.reviewedAt)}' : ''}',
                                style: const TextStyle(
                                    color: AppColors.muted, fontSize: 12)),
                          Text(fmtDate(d.createdAt),
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 12)),
                          if (d.receiptPath.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () => _previewReceipt(d),
                              icon: const Icon(Icons.image_outlined, size: 18),
                              label: const Text('عرض صورة الإيصال'),
                            ),
                          ],
                          if (d.status == TxnStatus.pending) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.success),
                                    onPressed: () => _approveDialog(d),
                                    icon: const Icon(Icons.check),
                                    label: const Text('قبول وإيداع'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.danger),
                                  onPressed: () async {
                                    final note = await promptText(
                                      context,
                                      title: 'رفض طلب التغذية ${d.displayNumber}',
                                      label: 'سبب الرفض (إلزامي ويظهر للعميل)',
                                      required: true,
                                    );
                                    if (note != null && context.mounted) {
                                      await runBusy(
                                        context,
                                        () => Db.instance
                                            .rejectDeposit(d.id, note),
                                        success: 'تم رفض الطلب',
                                      );
                                    }
                                  },
                                  icon: const Icon(Icons.close),
                                  label: const Text('رفض'),
                                ),
                              ],
                            ),
                          ],
                        ],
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
}

// =============================================================================
// 4. سجل جميع العمليات + محادثات الدعم + الإشعارات + الإعدادات
// =============================================================================
class AdminAllTxnsScreen extends StatefulWidget {
  final String? initialFilter;
  const AdminAllTxnsScreen({super.key, this.initialFilter});

  @override
  State<AdminAllTxnsScreen> createState() => _AdminAllTxnsScreenState();
}

class _AdminAllTxnsScreenState extends State<AdminAllTxnsScreen> {
  late String _filter = widget.initialFilter ?? 'all';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('سجل جميع العمليات في النظام')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final s in [
                    ('all', 'الكل'),
                    (TxnStatus.pending, 'المعلّقة'),
                    (TxnStatus.success, 'الناجحة'),
                    (TxnStatus.failed, 'المرفوضة'),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(s.$2),
                        selected: _filter == s.$1,
                        onSelected: (_) => setState(() => _filter = s.$1),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: StreamView<List<Txn>>(
              stream: Db.instance.allTxns(limit: 300),
              builder: (context, rawList) {
                final list = _filter == 'all'
                    ? rawList
                    : rawList.where((t) => t.status == _filter).toList();
                if (list.isEmpty) {
                  return const EmptyView(text: 'لا توجد عمليات في هذا القسم');
                }
                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final t = list[i];
                    return TxnTile(
                      title: '${t.title} (${t.userName})',
                      subtitle: '${t.target} • ${fmtDate(t.createdAt)}',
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

class AdminChatsScreen extends StatelessWidget {
  const AdminChatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('محادثات الدعم الفني')),
      body: StreamView<List<ChatThread>>(
        stream: Db.instance.chatThreads(),
        builder: (context, threads) {
          if (threads.isEmpty) {
            return const EmptyView(text: 'لا توجد محادثات دعم حالياً');
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: threads.length,
            itemBuilder: (c, i) {
              final th = threads[i];
              return WhiteCard(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        th.unreadAdmin ? AppColors.danger : AppColors.primary,
                    child: const Icon(Icons.person, color: Colors.white),
                  ),
                  title: Text(th.userName,
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  subtitle: Text(th.lastMessage,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Text(fmtDate(th.updatedAt),
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.muted)),
                  onTap: () => push(
                    context,
                    SupportChatScreen(
                      threadUid: th.userId,
                      threadName: th.userName,
                      asAdmin: true,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class AdminNotificationsScreen extends StatefulWidget {
  const AdminNotificationsScreen({super.key});

  @override
  State<AdminNotificationsScreen> createState() =>
      _AdminNotificationsScreenState();
}

class _AdminNotificationsScreenState extends State<AdminNotificationsScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();

  Future<void> _send() async {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      showMsg(context, 'أدخل عنوان ونص الإشعار', error: true);
      return;
    }
    await runBusy(
      context,
      () => Db.instance.sendNotification(_title.text.trim(), _body.text.trim()),
      success: 'تم إرسال الإشعار لجميع العملاء',
    );
    _title.clear();
    _body.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إرسال الإشعارات')),
      body: Column(
        children: [
          WhiteCard(
            margin: const EdgeInsets.all(12),
            child: Column(
              children: [
                AppField(
                    controller: _title,
                    label: 'عنوان الإشعار',
                    icon: Icons.title),
                AppField(
                  controller: _body,
                  label: 'نص الإشعار',
                  icon: Icons.message,
                  maxLines: 3,
                ),
                ElevatedButton.icon(
                  onPressed: _send,
                  icon: const Icon(Icons.send),
                  label: const Text('إرسال للجميع'),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamView<List<AppNotification>>(
              stream: Db.instance.allNotifications(),
              builder: (context, items) {
                if (items.isEmpty) {
                  return const EmptyView(text: 'لا توجد إشعارات مرسلة');
                }
                return ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final n = items[i];
                    return ListTile(
                      title: Text(n.title,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(n.body),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline,
                            color: AppColors.danger),
                        onPressed: () => Db.instance.deleteNotification(n.id),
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
}

class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  late TextEditingController _name;
  late TextEditingController _marquee;
  late TextEditingController _phone;
  late TextEditingController _wa;
  late TextEditingController _usd;
  late TextEditingController _fee;
  late TextEditingController _minTrans;
  late TextEditingController _sbUrl;
  late TextEditingController _sbKey;
  bool _maint = false;
  String _defaultRegion = 'north';

  @override
  void initState() {
    super.initState();
    final s = context.read<AuthService>().settings;
    _name = TextEditingController(text: s.appName);
    _marquee = TextEditingController(text: s.marquee);
    _phone = TextEditingController(text: s.supportPhone);
    _wa = TextEditingController(text: s.whatsapp);
    _usd = TextEditingController(text: '${s.usdRate}');
    _fee = TextEditingController(text: '${s.transferFee}');
    _minTrans = TextEditingController(text: '${s.minTransfer}');
    _sbUrl = TextEditingController(text: SupabaseConfig.url);
    _sbKey = TextEditingController(text: SupabaseConfig.anonKey);
    _maint = s.maintenance;
    _defaultRegion = s.defaultAccountRegion;
  }

  Future<void> _save() async {
    final isAdmin = context.read<AuthService>().user?.isAdmin == true;
    final oldDefault = context.read<AuthService>().settings.defaultAccountRegion;
    final s = context.read<AuthService>().settings.copyWith(
          appName: _name.text.trim(),
          marquee: _marquee.text.trim(),
          supportPhone: _phone.text.trim(),
          whatsapp: _wa.text.trim(),
          usdRate: parseNum(_usd.text),
          transferFee: parseNum(_fee.text),
          minTransfer: parseNum(_minTrans.text),
          maintenance: _maint,
        );
    await runBusy(
      context,
      () async {
        await Db.instance.saveSettings(s);
        if (isAdmin && _defaultRegion != oldDefault) {
          await Db.instance.adminSetDefaultRegion(_defaultRegion);
        }
        if (isAdmin &&
            _sbUrl.text.trim().isNotEmpty &&
            _sbKey.text.trim().isNotEmpty) {
          await SupabaseConfig.saveCredentials(
            url: _sbUrl.text.trim(),
            anonKey: _sbKey.text.trim(),
          );
        }
      },
      success: 'تم حفظ إعدادات النظام',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<AuthService>().user?.isAdmin == true;
    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات النظام والربط')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (isAdmin) ...[
            const DividerTitle('إعدادات نوع الحساب الافتراضي (للمدير فقط)'),
            WhiteCard(
              margin: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'نوع الحساب الافتراضي عند التسجيل أو إنشاء حساب لأول مرة:',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text('شمال (ريال قديم)')),
                          selected: _defaultRegion == 'north',
                          onSelected: (_) =>
                              setState(() => _defaultRegion = 'north'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text('جنوب (ريال جديد)')),
                          selected: _defaultRegion == 'south',
                          onSelected: (_) =>
                              setState(() => _defaultRegion = 'south'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const DividerTitle('الإعدادات العامة'),
          AppField(controller: _name, label: 'اسم التطبيق', icon: Icons.badge),
          AppField(
            controller: _marquee,
            label: 'الشريط الإخباري المتحرك في الرئيسية',
            icon: Icons.campaign,
            maxLines: 2,
          ),
          AppField(
            controller: _phone,
            label: 'رقم هاتف الإدارة / الدعم الفني',
            icon: Icons.phone,
          ),
          AppField(
            controller: _wa,
            label: 'رقم واتساب الإدارة / مسؤول الواتس',
            icon: Icons.chat,
          ),
          AppField(
            controller: _usd,
            label: 'سعر صرف الدولار (ريال)',
            icon: Icons.attach_money,
            keyboard: TextInputType.number,
          ),
          AppField(
            controller: _fee,
            label: 'عمولة التحويل بين الحسابات (ريال)',
            icon: Icons.swap_horiz,
            keyboard: TextInputType.number,
          ),
          AppField(
            controller: _minTrans,
            label: 'الحد الأدنى للتحويل (ريال)',
            icon: Icons.minimize,
            keyboard: TextInputType.number,
          ),
          SwitchListTile(
            title: const Text('وضع الصيانة (إيقاف التطبيق مؤقتاً لغير المدير)'),
            value: _maint,
            onChanged: (v) => setState(() => _maint = v),
          ),
          if (isAdmin) ...[
            const DividerTitle('إعدادات الربط السحابي (للمدير فقط)'),
            AppField(
              controller: _sbUrl,
              label: 'Supabase Project URL',
              icon: Icons.cloud,
            ),
            AppField(
              controller: _sbKey,
              label: 'Supabase Anon Key',
              icon: Icons.key,
              obscure: true,
            ),
          ],
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('حفظ الإعدادات'),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 5. إدارة المسؤولين وطاقم الإدارة (المدير، الشحن، الواتس، الدعم الفني)
// =============================================================================
class AdminManagersScreen extends StatefulWidget {
  const AdminManagersScreen({super.key});

  @override
  State<AdminManagersScreen> createState() => _AdminManagersScreenState();
}

class _AdminManagersScreenState extends State<AdminManagersScreen> {
  late final TextEditingController _mgrName;
  late final TextEditingController _mgrPhone;
  late final TextEditingController _chgName;
  late final TextEditingController _chgPhone;
  late final TextEditingController _waName;
  late final TextEditingController _waPhone;
  late final TextEditingController _supName;
  late final TextEditingController _supPhone;

  @override
  void initState() {
    super.initState();
    final s = context.read<AuthService>().settings;
    _mgrName = TextEditingController(text: s.managerName);
    _mgrPhone = TextEditingController(text: s.managerPhone);
    _chgName = TextEditingController(text: s.rechargeManagerName);
    _chgPhone = TextEditingController(text: s.rechargeWhatsapp);
    _waName = TextEditingController(text: s.whatsappManagerName);
    _waPhone = TextEditingController(text: s.whatsapp);
    _supName = TextEditingController(text: s.supportManagerName);
    _supPhone = TextEditingController(text: s.supportPhone);
  }

  @override
  void dispose() {
    _mgrName.dispose();
    _mgrPhone.dispose();
    _chgName.dispose();
    _chgPhone.dispose();
    _waName.dispose();
    _waPhone.dispose();
    _supName.dispose();
    _supPhone.dispose();
    super.dispose();
  }

  Future<void> _saveContacts() async {
    final s = context.read<AuthService>().settings.copyWith(
          managerName: _mgrName.text.trim().isEmpty
              ? 'المدير العام'
              : _mgrName.text.trim(),
          managerPhone: _mgrPhone.text.trim(),
          rechargeManagerName: _chgName.text.trim().isEmpty
              ? 'مسؤول الشحن والتغذية'
              : _chgName.text.trim(),
          rechargeWhatsapp: _chgPhone.text.trim(),
          whatsappManagerName: _waName.text.trim().isEmpty
              ? 'مسؤول الواتس والتوثيق'
              : _waName.text.trim(),
          whatsapp: _waPhone.text.trim(),
          supportManagerName: _supName.text.trim().isEmpty
              ? 'مسؤول الدعم الفني'
              : _supName.text.trim(),
          supportPhone: _supPhone.text.trim(),
        );
    await runBusy(
      context,
      () => Db.instance.saveSettings(s),
      success: 'تم حفظ بيانات وأرقام مسؤولي الأقسام',
    );
  }

  Future<void> _pickPresetForUser(AppUser target) async {
    final chosen = await showModalBottomSheet<StaffPreset>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'تعيين المنصب الإداري لـ: ${target.name}',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            const Text(
              'اختر الدور المطلوب لتطبيق صلاحيات القسم تلقائياً:',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            for (final preset in StaffRolePresets.all)
              Card(
                elevation: 0,
                margin: const EdgeInsets.symmetric(vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: preset.color.withValues(alpha: .28)),
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: preset.color.withValues(alpha: .14),
                    child: Icon(preset.icon, color: preset.color),
                  ),
                  title: Text(preset.title,
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  subtitle: Text(preset.description,
                      style: const TextStyle(fontSize: 11)),
                  onTap: () => Navigator.pop(ctx, preset),
                ),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    await runBusy(
      context,
      () => Db.instance.updateUser(
        target,
        role: chosen.role,
        status: UserStatus.active,
        activity: chosen.title,
        adminPerms: StaffRolePresets.fullAdminPerms(chosen),
      ),
      success: 'تم تعيين ${target.name} كـ "${chosen.title}"',
    );
  }

  Future<void> _openPromoteCustomerSheet(List<AppUser> allUsers) async {
    final candidates = allUsers
        .where((u) => u.role != Roles.admin && u.role != Roles.staff)
        .toList();
    String q = '';
    final picked = await showModalBottomSheet<AppUser>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final filtered = q.isEmpty
              ? candidates
              : candidates
                  .where((u) =>
                      u.name.contains(q) ||
                      u.phone.contains(q) ||
                      '${u.accountNumber}'.contains(q))
                  .toList();
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * .72,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('اختر حساباً لترقيته إلى مسؤول قسم',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  SearchField(
                    hint: 'بحث بالاسم أو رقم الهاتف...',
                    onChanged: (v) => setS(() => q = v.trim()),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: filtered.isEmpty
                        ? const EmptyView(text: 'لا توجد حسابات متاحة للترقية')
                        : ListView.builder(
                            itemCount: filtered.length,
                            itemBuilder: (_, i) {
                              final u = filtered[i];
                              return ListTile(
                                leading: const CircleAvatar(
                                    child: Icon(Icons.person)),
                                title: Text(u.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800)),
                                subtitle: Text(
                                    '${u.phone} • حساب #${u.accountNumber}'),
                                trailing:
                                    const Icon(Icons.arrow_forward_ios, size: 16),
                                onTap: () => Navigator.pop(ctx, u),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (picked != null && mounted) {
      await _pickPresetForUser(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة المسؤولين وطاقم الإدارة'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: AppColors.yellow,
            tabs: [
              Tab(
                  icon: Icon(Icons.contact_phone_outlined),
                  text: 'مسؤولو الأقسام'),
              Tab(
                  icon: Icon(Icons.groups_outlined),
                  text: 'طاقم الإدارة والصلاحيات'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // التبويب الأول: مسؤولو الأقسام وأرقام التواصل الرسمية
            ListView(
              padding: const EdgeInsets.all(14),
              children: [
                WhiteCard(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor:
                            AppColors.primary.withValues(alpha: .12),
                        child: const Icon(Icons.info_outline,
                            color: AppColors.primary),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'حدّد اسم ورقم كل مسؤول ليظهر للعملاء في شاشة الدعم الفني، وتُوجَّه طلبات الشحن والواتساب تلقائياً للمسؤول المختص.',
                          style: TextStyle(fontSize: 12, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ),
                _DeptManagerCard(
                  title: 'المدير العام',
                  roleDesc: 'الإدارة العليا ومراقبة الأرصدة والنظام',
                  icon: Icons.admin_panel_settings,
                  color: AppColors.primaryDark,
                  nameCtrl: _mgrName,
                  phoneCtrl: _mgrPhone,
                ),
                _DeptManagerCard(
                  title: 'مسؤول الشحن والتغذية',
                  roleDesc:
                      'تُوجّه إليه طلبات تغذية الحساب وشحن الألعاب والبرامج عبر الواتساب',
                  icon: Icons.bolt,
                  color: AppColors.success,
                  nameCtrl: _chgName,
                  phoneCtrl: _chgPhone,
                ),
                _DeptManagerCard(
                  title: 'مسؤول الواتس والتوثيق',
                  roleDesc:
                      'التواصل عبر الواتساب وتفعيل الحسابات ومراجعة الوثائق',
                  icon: Icons.chat,
                  color: const Color(0xFF25D366),
                  nameCtrl: _waName,
                  phoneCtrl: _waPhone,
                ),
                _DeptManagerCard(
                  title: 'مسؤول الدعم الفني',
                  roleDesc: 'شآت آب، حل المشكلات التقنية واستفسارات العملاء',
                  icon: Icons.support_agent,
                  color: const Color(0xFF00ACC1),
                  nameCtrl: _supName,
                  phoneCtrl: _supPhone,
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _saveContacts,
                  icon: const Icon(Icons.save),
                  label: const Text('حفظ بيانات مسؤولي الأقسام'),
                ),
                const SizedBox(height: 24),
              ],
            ),

            // التبويب الثاني: طاقم الإدارة والمشرفين بصلاحياتهم
            StreamView<List<AppUser>>(
              stream: Db.instance.allUsers(),
              builder: (context, allUsers) {
                final team = allUsers
                    .where((u) =>
                        u.role == Roles.admin ||
                        u.role == Roles.staff ||
                        u.adminPerms.values.any((v) => v))
                    .toList();
                return ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () =>
                                _openPromoteCustomerSheet(allUsers),
                            icon: const Icon(Icons.upgrade),
                            label: const Text('ترقية عميل لمسؤول'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                push(context, const AddCustomerScreen()),
                            icon: const Icon(Icons.person_add),
                            label: const Text('إنشاء حساب جديد'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (team.isEmpty)
                      const EmptyView(
                          text: 'لا يوجد مشرفون معينون حالياً')
                    else
                      for (final member in team) ...[
                        _StaffMemberCard(
                          member: member,
                          onChangePreset: () => _pickPresetForUser(member),
                          onEditDetails: () => push(
                              context, AdminUserDetailScreen(user: member)),
                        ),
                      ],
                    const SizedBox(height: 24),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DeptManagerCard extends StatelessWidget {
  final String title;
  final String roleDesc;
  final IconData icon;
  final Color color;
  final TextEditingController nameCtrl;
  final TextEditingController phoneCtrl;
  const _DeptManagerCard({
    required this.title,
    required this.roleDesc,
    required this.icon,
    required this.color,
    required this.nameCtrl,
    required this.phoneCtrl,
  });

  @override
  Widget build(BuildContext context) {
    return WhiteCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: color)),
                    Text(roleDesc,
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppField(
            controller: nameCtrl,
            label: 'الاسم أو اللقب',
            icon: Icons.person_outline,
          ),
          AppField(
            controller: phoneCtrl,
            label: 'رقم الهاتف / الواتساب',
            icon: Icons.phone_android,
            keyboard: TextInputType.phone,
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => callPhone(context, phoneCtrl.text),
                  icon: const Icon(Icons.call, size: 17),
                  label: const Text('تجربة اتصال'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366)),
                  onPressed: () => openWhatsApp(
                    context,
                    phone: phoneCtrl.text,
                    message: 'اختبار تواصل - $title (${nameCtrl.text})',
                  ),
                  icon: const Icon(Icons.chat, size: 17),
                  label: const Text('تجربة واتساب'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StaffMemberCard extends StatelessWidget {
  final AppUser member;
  final VoidCallback onChangePreset;
  final VoidCallback onEditDetails;
  const _StaffMemberCard({
    required this.member,
    required this.onChangePreset,
    required this.onEditDetails,
  });

  @override
  Widget build(BuildContext context) {
    final detected = StaffRolePresets.detectTitle(
        member.role, member.activity, member.adminPerms);
    final preset = StaffRolePresets.all.firstWhere(
      (p) => p.title == detected,
      orElse: () => StaffRolePresets.all.first,
    );
    final enabledPerms = member.isAdmin
        ? const ['جميع الصلاحيات الإدارية']
        : AdminPerms.labels.entries
            .where((e) => member.adminCan(e.key))
            .map((e) => e.value)
            .toList();

    return WhiteCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: preset.color.withValues(alpha: .15),
                child: Icon(preset.icon, color: preset.color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(member.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 15)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: preset.color.withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            detected,
                            style: TextStyle(
                              color: preset.color,
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'هاتف: ${member.phone} • حساب #${member.accountNumber}',
                      style:
                          const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (enabledPerms.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in enabledPerms)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.field,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(p,
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: preset.color),
                  onPressed: onChangePreset,
                  icon: const Icon(Icons.assignment_ind, size: 17),
                  label: const Text('تغيير القالب'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onEditDetails,
                  icon: const Icon(Icons.tune, size: 17),
                  label: const Text('تفاصيل الصلاحيات'),
                ),
              ),
              IconButton(
                tooltip: 'واتساب',
                icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
                onPressed: () => openWhatsApp(context,
                    phone: member.phone,
                    message: 'مرحباً ${member.name} ($detected)'),
              ),
              IconButton(
                tooltip: 'اتصال',
                icon: const Icon(Icons.call, color: AppColors.primary),
                onPressed: () => callPhone(context, member.phone),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 6. مركز الإعلانات والبنرات الترويجية والشريط الإخباري
// =============================================================================
class AdminAdsScreen extends StatefulWidget {
  const AdminAdsScreen({super.key});

  @override
  State<AdminAdsScreen> createState() => _AdminAdsScreenState();
}

class _AdminAdsScreenState extends State<AdminAdsScreen> {
  late final TextEditingController _marqueeCtrl;

  static const _targetLabels = <String, String>{
    'none': 'عرض فقط (بدون انتقال)',
    'topup': 'كبينة السداد والباقات',
    'deposit': 'تغذية الحساب (غذي حسابك)',
    'wifi': 'كبينة الواي فاي',
    'games': 'معرض الألعاب',
    'whatsapp': 'واتساب مسؤول الشحن',
  };

  static const _colorPalette = <int>[
    0xFF4E406E,
    0xFF00796B,
    0xFF1565C0,
    0xFFC2185B,
    0xFFE65100,
    0xFF283593,
  ];

  @override
  void initState() {
    super.initState();
    _marqueeCtrl = TextEditingController(
        text: context.read<AuthService>().settings.marquee);
  }

  @override
  void dispose() {
    _marqueeCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveMarquee() async {
    final s = context
        .read<AuthService>()
        .settings
        .copyWith(marquee: _marqueeCtrl.text.trim());
    await runBusy(
      context,
      () => Db.instance.saveSettings(s),
      success: 'تم تحديث الشريط الإخباري بنجاح',
    );
  }

  Future<void> _saveAdsList(List<AdBanner> list, {String? msg}) async {
    final s = context.read<AuthService>().settings.copyWith(ads: list);
    await runBusy(
      context,
      () => Db.instance.saveSettings(s),
      success: msg,
    );
  }

  Future<void> _openAdEditor({AdBanner? existing, int? index}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final subCtrl = TextEditingController(text: existing?.subtitle ?? '');
    final badgeCtrl = TextEditingController(
        text: existing?.badge.isNotEmpty == true
            ? existing!.badge
            : 'عرض خاص 🔥');
    final imgCtrl = TextEditingController(text: existing?.imageUrl ?? '');
    int color = existing?.color ?? _colorPalette.first;
    String targetType = existing?.targetType ?? 'deposit';
    bool active = existing?.active ?? true;
    bool sendNotif = existing == null;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            left: 18,
            right: 18,
            top: 18,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 18,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? 'إضافة إعلان وبنر جديد' : 'تعديل الإعلان',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                AppField(
                  controller: titleCtrl,
                  label: 'عنوان الإعلان الرئيسي *',
                  icon: Icons.campaign,
                ),
                AppField(
                  controller: subCtrl,
                  label: 'تفاصيل ووصف العرض (اختياري)',
                  icon: Icons.subtitles,
                  maxLines: 2,
                ),
                AppField(
                  controller: badgeCtrl,
                  label: 'الشارة العلوية (مثال: عرض خاص 🔥)',
                  icon: Icons.local_offer,
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final b in [
                      'عرض خاص 🔥',
                      'شحن فوري ⚡',
                      'جديد ✨',
                      'تنبيه هام 📢'
                    ])
                      ActionChip(
                        label: Text(b, style: const TextStyle(fontSize: 11)),
                        onPressed: () => setS(() => badgeCtrl.text = b),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('لون خلفية الإعلان',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  children: [
                    for (final c in _colorPalette)
                      GestureDetector(
                        onTap: () => setS(() => color = c),
                        child: CircleAvatar(
                          radius: 18,
                          backgroundColor: Color(c),
                          child: color == c
                              ? const Icon(Icons.check,
                                  color: Colors.white, size: 18)
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                AppField(
                  controller: imgCtrl,
                  label: 'رابط صورة خلفية للبنر (اختياري - https://)',
                  icon: Icons.image_outlined,
                ),
                const Text('وجهة الإعلان عند ضغط العميل',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in _targetLabels.entries)
                      ChoiceChip(
                        label: Text(e.value,
                            style: const TextStyle(fontSize: 11)),
                        selected: targetType == e.key,
                        onSelected: (_) => setS(() => targetType = e.key),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تفعيل الإعلان في الواجهة الرئيسية',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  value: active,
                  onChanged: (v) => setS(() => active = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إرسال إشعار فوري لجميع العملاء عند الحفظ',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  value: sendNotif,
                  onChanged: (v) => setS(() => sendNotif = v),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: () {
                    if (titleCtrl.text.trim().isEmpty) {
                      showMsg(ctx, 'أدخل عنوان الإعلان', error: true);
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  icon: const Icon(Icons.save),
                  label: Text(
                      existing == null ? 'نشر الإعلان الآن' : 'حفظ التعديلات'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved == true && mounted) {
      final ad = AdBanner(
        id: existing?.id ?? 'ad_${DateTime.now().millisecondsSinceEpoch}',
        title: titleCtrl.text.trim(),
        subtitle: subCtrl.text.trim(),
        badge: badgeCtrl.text.trim(),
        color: color,
        imageUrl: imgCtrl.text.trim(),
        targetType: targetType,
        active: active,
      );
      final current =
          List<AdBanner>.from(context.read<AuthService>().settings.ads);
      if (index != null && index >= 0 && index < current.length) {
        current[index] = ad;
      } else {
        current.insert(0, ad);
      }
      await _saveAdsList(current, msg: 'تم حفظ الإعلان بنجاح');
      if (sendNotif && mounted) {
        await Db.instance.sendNotification(
          ad.title,
          ad.subtitle.isNotEmpty ? ad.subtitle : ad.badge,
        );
      }
    }
    titleCtrl.dispose();
    subCtrl.dispose();
    badgeCtrl.dispose();
    imgCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ads = context.watch<AuthService>().settings.ads;
    return Scaffold(
      appBar: AppBar(title: const Text('مركز الإعلانات والبنرات')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF8E24AA),
        foregroundColor: Colors.white,
        onPressed: () => _openAdEditor(),
        icon: const Icon(Icons.add_photo_alternate),
        label: const Text('إضافة إعلان'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
        children: [
          WhiteCard(
            margin: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الشريط الإخباري المتحرك في الرئيسية',
                    style:
                        TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                const SizedBox(height: 8),
                AppField(
                  controller: _marqueeCtrl,
                  label: 'نص الشريط المتحرك',
                  icon: Icons.subtitles,
                  maxLines: 2,
                ),
                ElevatedButton.icon(
                  onPressed: _saveMarquee,
                  icon: const Icon(Icons.save),
                  label: const Text('حفظ الشريط الإخباري'),
                ),
              ],
            ),
          ),
          _GroupHeader(
            title: 'البنرات الإعلانية (${ads.length})',
            icon: Icons.campaign,
            color: const Color(0xFF8E24AA),
          ),
          const SizedBox(height: 8),
          if (ads.isEmpty)
            const EmptyView(
              icon: Icons.campaign_outlined,
              text: 'لا توجد إعلانات مضافة بعد، اضغط إضافة إعلان للبدء',
            )
          else
            for (var i = 0; i < ads.length; i++) ...[
              _AdminAdItemCard(
                ad: ads[i],
                targetLabel:
                    _targetLabels[ads[i].targetType] ?? _targetLabels['none']!,
                onToggle: (v) {
                  final list = List<AdBanner>.from(ads);
                  final old = list[i];
                  list[i] = AdBanner(
                    id: old.id,
                    title: old.title,
                    subtitle: old.subtitle,
                    badge: old.badge,
                    color: old.color,
                    imageUrl: old.imageUrl,
                    targetType: old.targetType,
                    active: v,
                  );
                  _saveAdsList(list);
                },
                onEdit: () => _openAdEditor(existing: ads[i], index: i),
                onDelete: () async {
                  final ok = await confirmDialog(
                    context,
                    title: 'حذف الإعلان',
                    message: 'هل تريد حذف الإعلان "${ads[i].title}"؟',
                    ok: 'حذف',
                    okColor: AppColors.danger,
                  );
                  if (ok && context.mounted) {
                    final list = List<AdBanner>.from(ads)..removeAt(i);
                    await _saveAdsList(list, msg: 'تم حذف الإعلان');
                  }
                },
              ),
            ],
        ],
      ),
    );
  }
}

class _AdminAdItemCard extends StatelessWidget {
  final AdBanner ad;
  final String targetLabel;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _AdminAdItemCard({
    required this.ad,
    required this.targetLabel,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = Color(ad.color);
    return WhiteCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [c, c.withValues(alpha: .78)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (ad.badge.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .22),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(ad.badge,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w900)),
                  ),
                const SizedBox(height: 6),
                Text(ad.title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 16)),
                if (ad.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(ad.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 12)),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.touch_app,
                        color: Colors.white70, size: 14),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        targetLabel,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (ad.imageUrl.isNotEmpty)
                      const Icon(Icons.image, color: Colors.white70, size: 16),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Switch(value: ad.active, onChanged: onToggle),
              Text(
                ad.active ? 'نشط' : 'متوقف',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: ad.active ? AppColors.success : AppColors.muted,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit, size: 18),
                label: const Text('تعديل'),
              ),
              IconButton(
                tooltip: 'حذف',
                icon:
                    const Icon(Icons.delete_outline, color: AppColors.danger),
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// شاشة سجل تدقيق التعديلات والإعدادات (للمدير العام فقط)
class AdminAuditLogsScreen extends StatelessWidget {
  const AdminAuditLogsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('سجل تدقيق العمليات والإعدادات')),
      body: StreamView<List<AdminAuditLog>>(
        stream: Db.instance.adminAuditLogsStream(),
        builder: (context, logs) {
          if (logs.isEmpty) {
            return const EmptyView(text: 'لا توجد سجلات تدقيق بعد');
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: logs.length,
            itemBuilder: (c, i) {
              final l = logs[i];
              return WhiteCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${l.action} (${l.entityType})',
                            style: const TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 14),
                          ),
                        ),
                        Text(
                          fmtDate(l.createdAt),
                          style: const TextStyle(
                              color: AppColors.muted, fontSize: 11),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('المنفّذ: ${l.actorName}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary)),
                    if (l.note.isNotEmpty) Text(l.note),
                    if (l.newValue.isNotEmpty)
                      Text(
                        'القيمة الجديدة: ${jsonEncode(l.newValue)}',
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.muted),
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
}
