import 'package:flutter/material.dart';

import '../../core/supabase_config.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';

/// شاشة ربط التطبيق بمشروع Supabase (تظهر مرة واحدة فقط).
class SetupScreen extends StatefulWidget {
  final VoidCallback onDone;
  const SetupScreen({super.key, required this.onDone});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _url = TextEditingController(text: SupabaseConfig.url);
  final _key = TextEditingController(text: SupabaseConfig.anonKey);
  bool _busy = false;

  Future<void> _save() async {
    final url = _url.text.trim();
    final key = _key.text.trim();
    if (!url.startsWith('https://') || key.length < 20) {
      showMsg(context, 'تأكد من رابط المشروع (https://xxxx.supabase.co) والمفتاح',
          error: true);
      return;
    }
    setState(() => _busy = true);
    await SupabaseConfig.saveCredentials(url: url, anonKey: key);
    if (!mounted) return;
    setState(() => _busy = false);
    if (SupabaseConfig.isConnected) {
      widget.onDone();
    } else {
      showMsg(context, 'تعذر الاتصال، تحقق من البيانات', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  const Icon(Icons.cloud_sync, size: 72, color: AppColors.primary),
                  const SizedBox(height: 12),
                  const Text('ربط التطبيق بـ Supabase',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  const Text(
                    'أنشئ مشروعاً في supabase.com ثم شغّل ملف supabase_schema.sql في SQL Editor، وانسخ Project URL و anon public key من Settings > API.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, height: 1.6),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _url,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                        hintText: 'https://xxxx.supabase.co',
                        labelText: 'Project URL'),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _key,
                    textDirection: TextDirection.ltr,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        hintText: 'eyJhbGciOi...', labelText: 'anon public key'),
                  ),
                  const SizedBox(height: 20),
                  _busy
                      ? const CircularProgressIndicator()
                      : ElevatedButton(onPressed: _save, child: const Text('حفظ والمتابعة')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
