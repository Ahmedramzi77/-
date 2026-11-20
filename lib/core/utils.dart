import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';

/// الأدوار المتاحة في النظام.
class Roles {
  static const admin = 'admin'; // مدير النظام - كل الصلاحيات
  static const staff = 'staff'; // موظف إدارة - صلاحيات إدارية محددة
  static const agent = 'agent'; // وكيل - يدير نقاط البيع التابعة له
  static const wifiOwner = 'wifi_owner'; // صاحب شبكة واي فاي
  static const pos = 'pos'; // عميل / نقطة بيع

  static const all = [admin, staff, agent, wifiOwner, pos];

  static String label(String role) => switch (role) {
        admin => 'مدير النظام',
        staff => 'موظف إدارة',
        agent => 'وكيل',
        wifiOwner => 'صاحب شبكة واي فاي',
        _ => 'عميل / نقطة بيع',
      };
}

/// حالات حساب المستخدم.
class UserStatus {
  static const pending = 'pending'; // بانتظار مراجعة الوثيقة وموافقة الإدارة
  static const active = 'active'; // فعال
  static const rejected = 'rejected'; // مرفوض
  static const suspended = 'suspended'; // موقوف

  static String label(String s) => switch (s) {
        pending => 'بانتظار موافقة الإدارة',
        active => 'فعال',
        rejected => 'مرفوض',
        suspended => 'موقوف',
        _ => s,
      };

  static Color color(String s) => switch (s) {
        pending => AppColors.accent,
        active => AppColors.success,
        rejected => AppColors.danger,
        suspended => AppColors.danger,
        _ => AppColors.muted,
      };
}

/// صلاحيات المستخدم على الخدمات (كما في شاشة حسابي -> الصلاحيات).
class Perms {
  static const topup = 'topup';
  static const wifi = 'wifi';
  static const wifiOwner = 'wifiOwner';
  static const games = 'games';
  static const apps = 'apps';
  static const transfer = 'transfer';
  static const deposit = 'deposit';
  static const agent = 'agent';
  static const ledger = 'ledger';
  static const support = 'support';
  static const whatsapp = 'whatsapp';

  static const labels = <String, String>{
    agent: 'صلاحية الوكيل',
    whatsapp: 'صلاحية واتسابي',
    wifiOwner: 'صلاحية صاحب شبكة واي فاي',
    topup: 'صلاحية السداد والباقات',
    wifi: 'صلاحية شراء كروت الواي فاي',
    games: 'صلاحية معرض الألعاب',
    apps: 'صلاحية شحن البرامج',
    transfer: 'صلاحية التحويل لحساب',
    deposit: 'صلاحية تغذية الحساب',
    ledger: 'صلاحية الدفتر المحاسبي',
    support: 'صلاحية الدعم الفني',
  };

  static const descriptions = <String, String>{
    agent: 'إضافة وإدارة نقاط البيع والفروع التابعة لك وتغذيتها',
    whatsapp: 'التنبيهات والتواصل المباشر عبر الواتساب',
    wifiOwner: 'إضافة شبكات الواي فاي الخاصة بك وإدخال الكروت واستلام قيمتها تلقائياً في رصيدك',
    topup: 'تسديد رصيد وباقات الإنترنت والاتصالات تلقائياً وفورياً',
    wifi: 'شراء كروت شبكات الواي فاي الفورية',
    games: 'تقديم طلبات شحن الألعاب الإلكترونية',
    apps: 'تقديم طلبات شحن البرامج والتطبيقات',
    transfer: 'تحويل الرصيد بين الحسابات',
    deposit: 'رفع طلبات تغذية الرصيد عبر البنوك والمحافظ',
    ledger: 'استخدام الدفتر المحاسبي لمتابعة الديون والعملاء',
    support: 'مراسلة الدعم الفني عبر شآت آب',
  };

  static Map<String, bool> defaultsFor(String role) {
    final m = {for (final k in labels.keys) k: true};
    if (role == Roles.pos) {
      m[agent] = false;
      m[whatsapp] = false;
    }
    return m;
  }
}

/// صلاحيات لوحة الإدارة (للمدير والموظفين).
class AdminPerms {
  static const users = 'users';
  static const orders = 'orders';
  static const deposits = 'deposits';
  static const catalog = 'catalog';
  static const ads = 'ads';
  static const notifications = 'notifications';
  static const chats = 'chats';
  static const settings = 'settings';
  static const reports = 'reports';

  static const labels = <String, String>{
    users: 'إدارة المستخدمين وتوثيق البطائق/الجوازات',
    orders: 'طلبات شحن البرامج والألعاب',
    deposits: 'طلبات تغذية الرصيد',
    catalog: 'الشركات والباقات والشبكات والخدمات',
    ads: 'الإعلانات والبنرات والعروض الترويجية',
    notifications: 'إرسال الإشعارات',
    chats: 'محادثات الدعم الفني',
    settings: 'إعدادات التطبيق وSupabase',
    reports: 'التقارير العامة',
  };
}

class StaffPreset {
  final String id;
  final String title;
  final String description;
  final String role;
  final IconData icon;
  final Color color;
  final Map<String, bool> perms;

  const StaffPreset({
    required this.id,
    required this.title,
    required this.description,
    required this.role,
    required this.icon,
    required this.color,
    required this.perms,
  });
}

/// قوالب المسؤولين والمسميات الوظيفية في لوحة التحكم.
class StaffRolePresets {
  static const generalManager = 'general_manager';
  static const rechargeManager = 'recharge_manager';
  static const whatsappManager = 'whatsapp_manager';
  static const supportManager = 'support_manager';
  static const adsManager = 'ads_manager';

  static const List<StaffPreset> all = [
    StaffPreset(
      id: generalManager,
      title: 'المدير العام',
      description: 'صلاحيات كاملة لإدارة النظام والماليات والبوابات والطاقم',
      role: Roles.admin,
      icon: Icons.admin_panel_settings,
      color: AppColors.primaryDark,
      perms: {
        AdminPerms.users: true,
        AdminPerms.orders: true,
        AdminPerms.deposits: true,
        AdminPerms.catalog: true,
        AdminPerms.ads: true,
        AdminPerms.notifications: true,
        AdminPerms.chats: true,
        AdminPerms.settings: true,
        AdminPerms.reports: true,
      },
    ),
    StaffPreset(
      id: rechargeManager,
      title: 'مسؤول الشحن والتغذية',
      description: 'متابعة واعتماد طلبات الشحن والتغذية ومراجعة سجل العمليات',
      role: Roles.staff,
      icon: Icons.bolt,
      color: AppColors.success,
      perms: {
        AdminPerms.orders: true,
        AdminPerms.deposits: true,
        AdminPerms.reports: true,
      },
    ),
    StaffPreset(
      id: whatsappManager,
      title: 'مسؤول الواتس والتوثيق',
      description: 'توثيق البطائق والوثائق وتأكيد طلبات الواتساب والتغذيات',
      role: Roles.staff,
      icon: Icons.chat,
      color: Color(0xFF25D366),
      perms: {
        AdminPerms.users: true,
        AdminPerms.orders: true,
        AdminPerms.deposits: true,
      },
    ),
    StaffPreset(
      id: supportManager,
      title: 'مسؤول الدعم الفني',
      description: 'الرد على محادثات شآت آب وإرسال الإشعارات ومتابعة العملاء',
      role: Roles.staff,
      icon: Icons.support_agent,
      color: Color(0xFF00ACC1),
      perms: {
        AdminPerms.chats: true,
        AdminPerms.notifications: true,
        AdminPerms.users: true,
      },
    ),
    StaffPreset(
      id: adsManager,
      title: 'مسؤول الإعلانات والكتالوج',
      description: 'إدارة البنرات والعروض الترويجية والباقات وإشعارات العملاء',
      role: Roles.staff,
      icon: Icons.campaign,
      color: Color(0xFF8E24AA),
      perms: {
        AdminPerms.ads: true,
        AdminPerms.catalog: true,
        AdminPerms.notifications: true,
      },
    ),
  ];

  static Map<String, bool> fullAdminPerms(StaffPreset p) => {
        for (final k in AdminPerms.labels.keys) k: p.perms[k] == true,
      };

  static String detectTitle(
      String role, String activity, Map<String, bool> adminPerms) {
    if (role == Roles.admin) return 'المدير العام';
    if (role != Roles.staff) return Roles.label(role);

    final a = activity.trim();
    for (final p in all) {
      if (a == p.title) return p.title;
    }
    if (adminPerms[AdminPerms.ads] == true ||
        (adminPerms[AdminPerms.catalog] == true &&
            adminPerms[AdminPerms.chats] != true)) {
      return 'مسؤول الإعلانات والكتالوج';
    }
    if (adminPerms[AdminPerms.chats] == true &&
        adminPerms[AdminPerms.orders] != true) {
      return 'مسؤول الدعم الفني';
    }
    if (adminPerms[AdminPerms.users] == true &&
        (adminPerms[AdminPerms.orders] == true ||
            adminPerms[AdminPerms.deposits] == true)) {
      return 'مسؤول الواتس والتوثيق';
    }
    if (adminPerms[AdminPerms.orders] == true ||
        adminPerms[AdminPerms.deposits] == true) {
      return 'مسؤول الشحن والتغذية';
    }
    return a.isNotEmpty ? a : 'موظف إدارة';
  }
}

/// أنواع العمليات المالية.
class TxnTypes {
  static const topup = 'topup';
  static const wifi = 'wifi';
  static const wifiSale = 'wifi_sale'; // إيراد بيع كرت لصاحب الشبكة
  static const game = 'game';
  static const app = 'app';
  static const transferOut = 'transfer_out';
  static const transferIn = 'transfer_in';
  static const deposit = 'deposit';
  static const adminCredit = 'admin_credit';
  static const adminDebit = 'admin_debit';
  static const refund = 'refund';

  static String label(String t) => switch (t) {
        topup => 'سداد باقات ورصيد',
        wifi => 'كروت شبكات الواي',
        wifiSale => 'إيراد بيع كرت واي فاي',
        game => 'شحن ألعاب',
        app => 'شحن برامج',
        transferOut => 'تحويل صادر',
        transferIn => 'تحويل وارد',
        deposit => 'تغذية حساب',
        adminCredit => 'إيداع من الإدارة',
        adminDebit => 'خصم من الإدارة',
        refund => 'استرجاع مبلغ',
        _ => 'عملية',
      };

  static IconData icon(String t) => switch (t) {
        topup => Icons.phone_android,
        wifi => Icons.wifi,
        wifiSale => Icons.router,
        game => Icons.sports_esports,
        app => Icons.apps,
        transferOut => Icons.call_made,
        transferIn => Icons.call_received,
        deposit => Icons.account_balance_wallet,
        adminCredit => Icons.add_card,
        adminDebit => Icons.remove_circle_outline,
        refund => Icons.undo,
        _ => Icons.receipt_long,
      };

  /// هل العملية تضيف للرصيد؟
  static bool isCredit(String t) =>
      t == transferIn ||
      t == deposit ||
      t == adminCredit ||
      t == refund ||
      t == wifiSale;
}

class TxnStatus {
  static const pending = 'pending';
  static const success = 'success';
  static const failed = 'failed';

  static String label(String s) => switch (s) {
        pending => 'قيد التنفيذ',
        success => 'ناجحة',
        failed => 'مرفوضة',
        _ => s,
      };

  static Color color(String s) => switch (s) {
        pending => AppColors.accent,
        success => AppColors.success,
        failed => AppColors.danger,
        _ => AppColors.muted,
      };
}

final _money = NumberFormat('#,##0.##', 'en');
final _date = DateFormat('yyyy/MM/dd  hh:mm a', 'en');
final _dateOnly = DateFormat('yyyy/MM/dd', 'en');

String money(num? v) => _money.format(v ?? 0);
String fmtDate(DateTime? d) => d == null ? '-' : _date.format(d);
String fmtDay(DateTime? d) => d == null ? '-' : _dateOnly.format(d);

/// تطبيع رقم الهاتف اليمني (إزالة +967 والمسافات).
String normalizePhone(String input) {
  var p = toEnDigits(input).replaceAll(RegExp(r'[^0-9]'), '');
  if (p.startsWith('00967')) p = p.substring(5);
  if (p.startsWith('967') && p.length > 9) p = p.substring(3);
  return p;
}

/// تحويل الأرقام العربية/الهندية إلى إنجليزية.
String toEnDigits(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = ar.indexOf(ch);
    b.write(i >= 0 ? '$i' : ch);
  }
  return b.toString();
}

double parseNum(String s) => double.tryParse(toEnDigits(s.trim())) ?? 0;

/// فتح محادثة واتساب مباشرة مع رقم الهاتف برسالة جاهزة.
Future<void> openWhatsApp(BuildContext context,
    {required String phone, required String message}) async {
  var clean = normalizePhone(phone);
  if (clean.isEmpty) {
    showMsg(context, 'رقم الهاتف غير متوفر', error: true);
    return;
  }
  if (!clean.startsWith('967') && clean.length <= 9) {
    clean = '967$clean';
  }
  final uri = Uri.parse(
      'https://wa.me/$clean?text=${Uri.encodeComponent(message)}');
  try {
    final launched =
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      showMsg(context, 'تعذر فتح تطبيق واتساب على الجهاز', error: true);
    }
  } catch (_) {
    if (context.mounted) {
      showMsg(context, 'تعذر فتح تطبيق واتساب', error: true);
    }
  }
}

/// إجراء اتصال هاتفي مباشر.
Future<void> callPhone(BuildContext context, String phone) async {
  final clean = normalizePhone(phone);
  if (clean.isEmpty) {
    showMsg(context, 'رقم الهاتف غير متوفر', error: true);
    return;
  }
  final uri = Uri(scheme: 'tel', path: clean);
  try {
    final launched =
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      showMsg(context, 'تعذر فتح تطبيق الاتصال', error: true);
    }
  } catch (_) {
    if (context.mounted) {
      showMsg(context, 'تعذر إجراء المكالمة', error: true);
    }
  }
}

void showMsg(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? AppColors.danger : AppColors.primaryDark,
    ));
}

Future<bool> confirmDialog(BuildContext context,
    {required String title,
    required String message,
    String ok = 'تأكيد',
    Color? okColor}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: okColor ?? AppColors.primary),
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// تشغيل عملية غير متزامنة مع مؤشر تحميل ورسالة خطأ.
/// تشغيل عملية غير متزامنة مع مؤشر تحميل ورسالة خطأ.
/// ترجع true عند النجاح، false عند الفشل.
Future<bool> runBusy(BuildContext context, Future<void> Function() job,
    {String? success}) async {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator(color: Colors.white)),
    ),
  );
  try {
    await job();
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      if (success != null) showMsg(context, success);
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      showMsg(context, friendlyError(e), error: true);
    }
    return false;
  }
}

/// تشغيل عملية غير متزامنة مع مؤشر تحميل وإرجاع قيمة.
Future<T?> runBusyValue<T>(BuildContext context, Future<T> Function() job,
    {String? success}) async {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator(color: Colors.white)),
    ),
  );
  try {
    final r = await job();
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      if (success != null) showMsg(context, success);
    }
    return r;
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      showMsg(context, friendlyError(e), error: true);
    }
    return null;
  }
}

String friendlyError(Object e) {
  if (e is AppException) return e.message;
  if (e is PostgrestException) {
    final m = e.message;
    if (m.contains('row-level security') || e.code == '42501') {
      return 'ليس لديك صلاحية لتنفيذ هذه العملية';
    }
    if (e.code == '23505') return 'البيانات مكررة (موجودة مسبقاً)';
    if (e.code == '23514') return 'القيمة غير مسموحة (تحقق من الرصيد/المبلغ)';
    if (e.code == 'PGRST202' || m.contains('Could not find the function')) {
      return 'قاعدة البيانات غير محدثة: شغّل ملف supabase_schema.sql';
    }
    return m;
  }
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login') ||
        m.contains('invalid_credentials') ||
        m.contains('invalid email or password') ||
        m.contains('wrong password')) {
      return 'رقم الهاتف أو كلمة المرور غير صحيحة';
    }
    if (m.contains('missing email or password')) {
      return 'أدخل رقم الهاتف وكلمة المرور';
    }
    if (m.contains('already registered') || m.contains('already been registered')) {
      return 'هذا الرقم مسجل مسبقاً';
    }
    if (m.contains('weak') ||
        m.contains('at least') ||
        m.contains('should be') ||
        m.contains('too short')) {
      return 'كلمة المرور ضعيفة (6 أحرف على الأقل)';
    }
    if (m.contains('rate limit')) return 'محاولات كثيرة، حاول لاحقاً';
    if (m.contains('email not confirmed')) {
      return 'يجب إيقاف تأكيد البريد في Supabase (Authentication > Providers > Email)';
    }
    return e.message;
  }
  if (e is StorageException) return 'تعذر رفع الصورة: ${e.message}';
  if (e is RealtimeSubscribeException) {
    return 'تعذر تحديث البيانات لحظياً، تحقق من الإنترنت وأعد المحاولة';
  }
  final s = e.toString();
  if (s.contains('RealtimeSubscribeException') ||
      s.contains('timedOut') ||
      s.contains('SocketException') ||
      s.contains('ClientException') ||
      s.contains('Failed host lookup')) {
    return 'تحقق من اتصالك بالإنترنت';
  }
  return s.replaceFirst('Exception: ', '');
}

class AppException implements Exception {
  final String message;
  AppException(this.message);
  @override
  String toString() => message;
}
