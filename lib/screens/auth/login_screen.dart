import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/supabase_config.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';
import 'auth_gate.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _pass = TextEditingController();
  bool _hide = true;

  Future<void> _login() async {
    if (!_form.currentState!.validate()) return;
    unfocus(context);
    final auth = context.read<AuthService>();
    await runBusy(context, () => auth.signIn(_phone.text, _pass.text));
  }

  /// نسيت كلمة المرور: تسجيل طلب لدى الإدارة + فتح واتساب المدير مباشرة
  Future<void> _forgotPassword() async {
    final phoneCtrl = TextEditingController(text: _phone.text);
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.lock_reset, color: AppColors.primary),
            SizedBox(width: 8),
            Expanded(child: Text('استعادة كلمة المرور')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'أدخل رقم هاتفك المسجل، وسيتم إرسال طلبك للإدارة وفتح واتساب المدير لتعيين كلمة مرور جديدة لك.',
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                  hintText: 'رقم الهاتف المسجل',
                  prefixIcon: Icon(Icons.phone)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                  hintText: 'الاسم (اختياري)', prefixIcon: Icon(Icons.person)),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(c, true),
            icon: const Icon(Icons.send),
            label: const Text('إرسال الطلب'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final phone = normalizePhone(phoneCtrl.text);
    if (phone.length < 7) {
      showMsg(context, 'أدخل رقم هاتف صحيح', error: true);
      return;
    }
    final res = await runBusyValue(
      context,
      () => Db.instance.requestPasswordReset(phone, name: nameCtrl.text.trim()),
    );
    if (!mounted) return;
    final auth = context.read<AuthService>();
    final managerWa = auth.settings.managerPhone.isNotEmpty
        ? auth.settings.managerPhone
        : '715332877';
    final acc = res?['account_number'];
    await openWhatsApp(
      context,
      phone: managerWa,
      message:
          'السلام عليكم، نسيت كلمة المرور لحسابي في تطبيق اليوسفي نت\nرقم الهاتف: $phone${nameCtrl.text.trim().isNotEmpty ? '\nالاسم: ${nameCtrl.text.trim()}' : ''}${acc != null && '$acc' != '0' ? '\nرقم الحساب: $acc' : ''}\nأرجو تعيين كلمة مرور جديدة.',
    );
  }

  Future<void> _showAddressDialog() async {
    var selected = await SupabaseConfig.getServerSlot();
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.dns_outlined, color: AppColors.primary),
                SizedBox(width: 8),
                Text('اختر العنوان',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in const [
                  (1, 'عنوان 1', 'السيرفر الرئيسي (الموصى به)'),
                  (2, 'عنوان 2', 'السيرفر الاحتياطي التلقائي'),
                ])
                  ListTile(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    selected: selected == item.$1,
                    selectedTileColor:
                        AppColors.primary.withValues(alpha: .08),
                    leading: Icon(
                      selected == item.$1
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: selected == item.$1
                          ? AppColors.primary
                          : AppColors.muted,
                    ),
                    title: Text(item.$2,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(item.$3,
                        style: const TextStyle(fontSize: 12)),
                    onTap: () => setD(() => selected = item.$1),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('موافق'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) {
      await SupabaseConfig.saveServerSlot(selected);
      if (mounted) {
        showMsg(context, 'تم تحديد عنوان الاتصال (عنوان $selected)');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final supportPhone = context.select<AuthService, String>((a) =>
        a.settings.supportPhone.isNotEmpty
            ? a.settings.supportPhone
            : (a.settings.managerPhone.isNotEmpty
                ? a.settings.managerPhone
                : '715332877'));
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 44, 20, 24),
              child: Column(
                children: [
                  const AppLogo(size: 118),
                  const SizedBox(height: 12),
                  const Text(
                    'اليوسفي نت',
                    style: TextStyle(
                      color: AppColors.primaryDark,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Text(
                    'تسديد الباقات وكروت الشبكات والخدمات',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .06),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Form(
                      key: _form,
                      child: Column(
                        children: [
                          const Text(
                            'تسجيل الدخول',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 20),
                          AppField(
                            controller: _phone,
                            label: 'رقم الهاتف أو اسم الدخول',
                            icon: Icons.person_outline,
                            keyboard: TextInputType.phone,
                            validator: requiredV,
                          ),
                          AppField(
                            controller: _pass,
                            label: 'كلمة المرور',
                            icon: Icons.lock_outline,
                            obscure: _hide,
                            validator: requiredV,
                            suffix: IconButton(
                              icon: Icon(
                                _hide ? Icons.visibility_off : Icons.visibility,
                                color: AppColors.primary,
                              ),
                              onPressed: () => setState(() => _hide = !_hide),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                            child: Ink(
                              decoration: BoxDecoration(
                                gradient: AppColors.gradient,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primary.withValues(alpha: .32),
                                    blurRadius: 12,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: _login,
                                child: const SizedBox(
                                  width: double.infinity,
                                  height: 52,
                                  child: Center(
                                    child: Text(
                                      'دخول',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.primary,
                                    side: BorderSide(
                                        color: AppColors.primary.withValues(alpha: .35)),
                                    minimumSize: const Size.fromHeight(46),
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14)),
                                  ),
                                  onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) => const RegisterScreen())),
                                  child: const Text('فتح حساب',
                                      style: TextStyle(fontWeight: FontWeight.w800)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.primaryDark,
                                    side: BorderSide(
                                        color: AppColors.primary.withValues(alpha: .35)),
                                    minimumSize: const Size.fromHeight(46),
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14)),
                                  ),
                                  onPressed: _forgotPassword,
                                  child: const Text('استعادة كلمة السر',
                                      style: TextStyle(fontWeight: FontWeight.w800)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => callPhone(context, supportPhone),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              child: Text(
                                'للتواصل معنا ت : $supportPhone',
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'يتطلب إنشاء الحساب إرفاق بطاقتك أو جوازك ومراجعتها وموافقة الإدارة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 8,
              left: 10,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                elevation: 2,
                child: PopupMenuButton<String>(
                  tooltip: 'خيارات الاتصال',
                  icon: const Icon(Icons.more_vert, color: AppColors.text),
                  onSelected: (v) {
                    if (v == 'address') _showAddressDialog();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'address',
                      child: Row(
                        children: [
                          Icon(Icons.swap_horiz,
                              size: 20, color: AppColors.primary),
                          SizedBox(width: 8),
                          Text('تغيير العنوان',
                              style: TextStyle(fontWeight: FontWeight.w700)),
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
    );
  }
}
