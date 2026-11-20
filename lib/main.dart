import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/supabase_config.dart';
import 'core/theme.dart';
import 'screens/auth/auth_gate.dart';
import 'screens/services/ai_assistant_screen.dart';
import 'services/auth_service.dart';
import 'services/prefs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseConfig.init();
  runApp(const AlyousifiApp());
}

class AlyousifiApp extends StatelessWidget {
  const AlyousifiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthService()),
        ChangeNotifierProvider(create: (_) => Prefs()),
      ],
      child: MaterialApp(
        title: 'اليوسفي نت',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) {
          final isSignedIn = context.watch<AuthService>().user != null;
          return Stack(
            fit: StackFit.expand,
            children: [
              child ?? const SizedBox.shrink(),
              if (isSignedIn) const _FloatingAiAssistantButton(),
            ],
          );
        },
        home: const AuthGate(),
      ),
    );
  }
}

class _FloatingAiAssistantButton extends StatelessWidget {
  const _FloatingAiAssistantButton();

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 16,
      bottom: 88,
      child: SafeArea(
        child: Material(
          elevation: 12,
          shadowColor: const Color(0xFF00838F).withValues(alpha: .55),
          borderRadius: BorderRadius.circular(30),
          child: InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AiAssistantScreen()),
            ),
            child: Container(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 9, 16, 9),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF00ACC1), Color(0xFF006064)],
                ),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome, color: Colors.white, size: 25),
                  SizedBox(width: 7),
                  Text('اليوسفي AI',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w900)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
