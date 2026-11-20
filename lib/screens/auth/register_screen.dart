import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';
import '../../widgets/doc_picker.dart';

/// إنشاء حساب عميل: بيانات + بطاقة/جواز ثم مراجعة وموافقة الإدارة.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _activity = TextEditingController();
  final _docNo = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  String _docType = docTypes.first;
  Uint8List? _bytes;
  String _ext = 'jpg';

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_bytes == null) {
      showMsg(context, 'أرفق صورة البطاقة أو الجواز', error: true);
      return;
    }
    if (_pass.text != _pass2.text) {
      showMsg(context, 'كلمتا السر غير متطابقتين', error: true);
      return;
    }
    final auth = context.read<AuthService>();
    final nav = Navigator.of(context);
    final ok = await runBusy(
      context,
      () => auth.register(
        name: _name.text.trim(),
        phone: normalizePhone(_phone.text),
        password: _pass.text,
        address: _address.text.trim(),
        activity: _activity.text.trim(),
        docType: _docType,
        docNumber: toEnDigits(_docNo.text.trim()),
        docBytes: _bytes!,
        docExt: _ext,
      ),
      success: 'تم إرسال طلبك، بانتظار مراجعة الإدارة',
    );
    if (ok) nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إنشاء حساب جديد')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const DividerTitle('البيانات الشخصية'),
            AppField(
                controller: _phone,
                label: 'رقم الهاتف (اسم الدخول)',
                icon: Icons.phone,
                keyboard: TextInputType.phone,
                validator: (v) => normalizePhone(v ?? '').length < 9
                    ? 'أدخل رقم هاتف صحيح'
                    : null),
            AppField(
                controller: _name,
                label: 'الاسم الرباعي مع اللقب',
                icon: Icons.person,
                validator: requiredV),
            AppField(
                controller: _activity,
                label: 'النشاط التجاري',
                icon: Icons.store,
                validator: requiredV),
            AppField(
                controller: _address,
                label: 'العنوان',
                icon: Icons.location_on,
                validator: requiredV),
            const DividerTitle('توثيق الهوية'),
            const Text('اختر نوع الوثيقة',
                style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            DocTypeSelector(
                value: _docType, onChanged: (v) => setState(() => _docType = v)),
            AppField(
                controller: _docNo,
                label: 'رقم الوثيقة',
                icon: Icons.badge,
                validator: requiredV),
            DocPicker(onPicked: (b, e) {
              _bytes = b;
              _ext = e;
            }),
            const DividerTitle('بيانات الدخول'),
            AppField(
                controller: _pass,
                label: 'كلمة السر (6 أحرف على الأقل)',
                icon: Icons.lock,
                obscure: true,
                validator: (v) =>
                    (v ?? '').length < 6 ? '6 أحرف على الأقل' : null),
            AppField(
                controller: _pass2,
                label: 'تأكيد كلمة السر',
                icon: Icons.lock_outline,
                obscure: true,
                validator: requiredV),
            const SizedBox(height: 6),
            ElevatedButton(onPressed: _submit, child: const Text('إرسال للمراجعة')),
            const SizedBox(height: 10),
            const Text(
              'بعد الإرسال ستراجع الإدارة وثيقتك. عند الموافقة يمكنك استخدام التطبيق مباشرة.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
