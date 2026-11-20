import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';

/// شاشة التحويل لحساب آخر
class TransferScreen extends StatefulWidget {
  final int? initialAccount;
  final String? initialName;
  const TransferScreen({super.key, this.initialAccount, this.initialName});

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _accCtrl;
  final _amtCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String? _recipientName;

  @override
  void initState() {
    super.initState();
    _accCtrl = TextEditingController(
        text: widget.initialAccount != null ? '${widget.initialAccount}' : '');
    _recipientName = widget.initialName;
  }

  Future<void> _lookup() async {
    final acc = int.tryParse(toEnDigits(_accCtrl.text.trim()));
    if (acc == null) {
      showMsg(context, 'أدخل رقم الحساب أولاً', error: true);
      return;
    }
    final name = await runBusyValue(context, () => Db.instance.lookupAccount(acc));
    if (name != null && mounted) {
      setState(() => _recipientName = name);
    }
  }

  Future<void> _transfer() async {
    if (!_form.currentState!.validate()) return;
    final acc = int.tryParse(toEnDigits(_accCtrl.text.trim())) ?? 0;
    final amt = parseNum(_amtCtrl.text);
    final name =
        _recipientName ?? await runBusyValue(context, () => Db.instance.lookupAccount(acc));
    if (name == null || !mounted) return;
    setState(() => _recipientName = name);

    final ok = await confirmDialog(
      context,
      title: 'تأكيد التحويل المالي',
      message:
          'المستلم: $name\nرقم الحساب: $acc\nالمبلغ: ${money(amt)} ريال\n\nهل أنت متأكد من إتمام التحويل؟',
      ok: 'تحويل الآن',
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    final r = await runBusy(
      context,
      () => Db.instance.transfer(acc, amt, _noteCtrl.text.trim()),
      success: 'تم تحويل ${money(amt)} ريال إلى $name بنجاح',
    );
    if (r) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final u = auth.user!;
    return Scaffold(
      appBar: AppBar(title: const Text('التحويل لحساب')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            WhiteCard(
              margin: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  const Icon(Icons.account_balance_wallet,
                      color: AppColors.primary, size: 32),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text('رصيدك المتاح للتحويل',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  Text('${money(u.balance)} ريال',
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primary)),
                ],
              ),
            ),
            AppField(
              controller: _accCtrl,
              label: 'رقم حساب المستلم',
              icon: Icons.tag,
              keyboard: TextInputType.number,
              validator: requiredV,
              suffix: TextButton(
                onPressed: _lookup,
                child: const Text('تحقق'),
              ),
            ),
            if (_recipientName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.verified_user, color: AppColors.success),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('اسم صاحب الحساب: $_recipientName',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.success)),
                      ),
                    ],
                  ),
                ),
              ),
            AppField(
              controller: _amtCtrl,
              label: 'المبلغ المراد تحويله (ريال)',
              icon: Icons.monetization_on,
              keyboard: TextInputType.number,
              validator: amountV,
            ),
            AppField(
              controller: _noteCtrl,
              label: 'البيان / ملاحظة (اختياري)',
              icon: Icons.notes,
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: _transfer,
              icon: const Icon(Icons.send),
              label: const Text('إرسال التحويل'),
            ),
          ],
        ),
      ),
    );
  }
}
