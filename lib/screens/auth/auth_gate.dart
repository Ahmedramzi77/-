import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';
import '../shell/main_shell.dart';
import 'login_screen.dart';
import 'pending_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    if (auth.loading) {
      return const Scaffold(body: LoadingView());
    }
    if (!auth.isLoggedIn) return const LoginScreen();
    final u = auth.user;
    if (u == null) {
      return Scaffold(
        body: EmptyView(
          icon: Icons.error_outline,
          text: auth.error ?? 'تعذر تحميل الحساب',
        ),
        bottomNavigationBar: Padding(
          padding: const EdgeInsets.all(16),
          child: ElevatedButton(
              onPressed: auth.signOut, child: const Text('تسجيل خروج')),
        ),
      );
    }
    if (!u.isActive) return const PendingScreen();
    if (auth.settings.maintenance && !u.isAdmin) {
      return Scaffold(
        body: const EmptyView(
            icon: Icons.build_circle_outlined,
            text: 'التطبيق تحت الصيانة حالياً، نعود قريباً'),
        bottomNavigationBar: Padding(
          padding: const EdgeInsets.all(16),
          child: ElevatedButton(
              onPressed: auth.signOut, child: const Text('تسجيل خروج')),
        ),
      );
    }
    return const MainShell();
  }
}

/// شعار التطبيق
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 110});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: [
          BoxShadow(
              color: AppColors.primary.withValues(alpha: .35),
              blurRadius: 18,
              offset: const Offset(0, 8)),
        ],
      ),
      child: ClipOval(
        child: Image.asset(
          'assets/logo.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            decoration: const BoxDecoration(gradient: AppColors.gradient),
            child: Icon(Icons.wifi_tethering,
                color: Colors.white, size: size * .5),
          ),
        ),
      ),
    );
  }
}

/// ترويسة بنفسجية مقوسة للشاشات الأولى
class CurvedHeader extends StatelessWidget {
  final Widget child;
  final double height;
  const CurvedHeader({super.key, required this.child, this.height = 260});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(40)),
      ),
      child: SafeArea(bottom: false, child: child),
    );
  }
}

void unfocus(BuildContext c) => FocusScope.of(c).unfocus();

Widget phoneHint() => const Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: Text('رقم الهاتف هو اسم الدخول (مثال: 715332877)',
          style: TextStyle(color: AppColors.muted, fontSize: 12)),
    );

// يستخدم للوصول من شاشات أخرى
Future<void> logoutConfirm(BuildContext context) async {
  final ok = await confirmDialog(context,
      title: 'تسجيل خروج', message: 'هل تريد تسجيل الخروج؟', ok: 'خروج');
  if (ok && context.mounted) {
    await context.read<AuthService>().signOut();
  }
}
