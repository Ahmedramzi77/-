import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';
import '../../widgets/doc_picker.dart';
import 'txn_screens.dart';

/// شاشة التغذية اليدوية الموثّقة بالإيصال:
/// تدعم طريقتين فقط وتُدار بالكامل من قاعدة البيانات:
/// 1) حوالة مالية (عبر شركات الصرافة المعتمدة + بيانات المستلم)
/// 2) إيداع بنكي (عبر البنوك والحسابات البنكية متعددة العملات)
class DepositScreen extends StatefulWidget {
  const DepositScreen({super.key});

  @override
  State<DepositScreen> createState() => _DepositScreenState();
}

class _DepositScreenState extends State<DepositScreen> {
  String? _selectedMethod; // 'transfer' | 'bank_deposit'
  String? _selectedExchangeId;
  String? _selectedReceiverId;
  String? _selectedBankId;
  String? _selectedBankAccountId;
  String _selectedBankCurrency = 'YER';
  String _transferCurrency = 'YER';

  final _amountCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _senderNameCtrl = TextEditingController();
  final _senderPhoneCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  Uint8List? _receiptBytes;
  String _receiptExt = 'jpg';
  int _pickerEpoch = 0;
  bool _prefilledUser = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refCtrl.dispose();
    _senderNameCtrl.dispose();
    _senderPhoneCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _copy(String value, String label) {
    Clipboard.setData(ClipboardData(text: value));
    showMsg(context, 'تم نسخ $label');
  }

  Future<void> _submit({
    required DepositMethodSetting method,
    required AppUser user,
  }) async {
    final amount = parseNum(_amountCtrl.text);
    final ref = toEnDigits(_refCtrl.text).trim();
    final senderName = _senderNameCtrl.text.trim();
    final senderPhone = normalizePhone(_senderPhoneCtrl.text);
    final note = _noteCtrl.text.trim();

    if (amount <= 0) {
      showMsg(context, 'أدخل مبلغاً صحيحاً أكبر من الصفر', error: true);
      return;
    }
    if (ref.isEmpty) {
      showMsg(
        context,
        method.id == 'transfer'
            ? 'أدخل رقم الحوالة المرجعي'
            : 'أدخل رقم الإشعار أو السند البنكي',
        error: true,
      );
      return;
    }
    if (method.id == 'transfer' && (_selectedExchangeId ?? '').isEmpty) {
      showMsg(context, 'اختر شركة الصرافة أولاً', error: true);
      return;
    }
    if (method.id == 'bank_deposit' &&
        ((_selectedBankId ?? '').isEmpty ||
            (_selectedBankAccountId ?? '').isEmpty)) {
      showMsg(context, 'اختر البنك والحساب البنكي أولاً', error: true);
      return;
    }
    if (method.requiresReceipt && _receiptBytes == null) {
      showMsg(context, 'إرفاق صورة الإيصال إلزامي لإرسال طلب التغذية',
          error: true);
      return;
    }

    final currency =
        method.id == 'transfer' ? _transferCurrency : _selectedBankCurrency;

    final res = await runBusyValue(context, () async {
      String receiptPath = '';
      if (_receiptBytes != null) {
        receiptPath = await Db.instance
            .uploadDepositReceipt(_receiptBytes!, _receiptExt);
      }
      return Db.instance.submitDepositRequest(
        methodType: method.id,
        amount: amount,
        currency: currency,
        reference: ref,
        senderName: senderName.isEmpty ? user.name : senderName,
        senderPhone: senderPhone.isEmpty ? user.phone : senderPhone,
        bankId: method.id == 'bank_deposit' ? _selectedBankId : null,
        bankAccountId:
            method.id == 'bank_deposit' ? _selectedBankAccountId : null,
        exchangeCompanyId:
            method.id == 'transfer' ? _selectedExchangeId : null,
        receiverId: method.id == 'transfer' ? _selectedReceiverId : null,
        receiptPath: receiptPath,
        note: note,
      );
    });

    if (res == null || !mounted) return;

    setState(() {
      _amountCtrl.clear();
      _refCtrl.clear();
      _noteCtrl.clear();
      _receiptBytes = null;
      _pickerEpoch++;
    });

    final reqNum = '${res['request_number'] ?? ''}';
    final methodTitle = '${res['method_name'] ?? method.name}';
    final resCurr = '${res['currency'] ?? _transferCurrency}';

    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success, size: 30),
            SizedBox(width: 8),
            Expanded(
              child: Text('تم استلام طلب التغذية بنجاح',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (reqNum.isNotEmpty)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'رقم الطلب: #$reqNum',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w900,
                      fontSize: 17),
                ),
              ),
            const SizedBox(height: 10),
            InfoRow('الطريقة', methodTitle),
            InfoRow('المبلغ', '${money(amount)} $resCurr'),
            InfoRow('رقم المرجع', ref),
            const InfoRow('الحالة', 'قيد المراجعة',
                valueColor: AppColors.accent),
            const SizedBox(height: 8),
            const Text(
              'سيتم مراجعة الإيصال من قِبل الإدارة وإضافة الرصيد إلى محفظتك فور الاعتماد.',
              style: TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(c);
              push(context, const MyRequestsScreen());
            },
            child: const Text('متابعة طلباتي'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('تم'),
          ),
        ],
      ),
    );
  }

  Widget _copyRow(String label, String value, {bool bold = true}) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F7FB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE3E6F0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: TextStyle(
                      fontSize: bold ? 15 : 13.5,
                      fontWeight: bold ? FontWeight.w900 : FontWeight.w700),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'نسخ $label',
            onPressed: () => _copy(value, label),
            icon: const Icon(Icons.copy, size: 20, color: AppColors.primary),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final u = context.watch<AuthService>().user!;
    if (!_prefilledUser) {
      _prefilledUser = true;
      _senderNameCtrl.text = u.name;
      _senderPhoneCtrl.text = u.phone;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('تغذية الحساب'),
        actions: [
          IconButton(
            tooltip: 'سجل طلباتي',
            icon: const Icon(Icons.history),
            onPressed: () => push(context, const MyRequestsScreen()),
          ),
        ],
      ),
      body: StreamView<List<DepositMethodSetting>>(
        stream: Db.instance.depositMethodSettingsStream(onlyActive: true),
        builder: (context, methods) {
          if (methods.isEmpty) {
            return const EmptyView(
              icon: Icons.account_balance_wallet_outlined,
              text: 'طرق التغذية متوقفة حالياً من الإدارة، تواصل مع الدعم الفني.',
            );
          }

          if (_selectedMethod == null ||
              !methods.any((m) => m.id == _selectedMethod)) {
            _selectedMethod = methods.first.id;
          }
          final activeMethod =
              methods.firstWhere((m) => m.id == _selectedMethod);

          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
            children: [
              // رأس الرصيد الحالي
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryDark],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: Colors.white24,
                      child: Icon(Icons.account_balance_wallet,
                          color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('الرصيد المتاح حالياً',
                              style: TextStyle(
                                  color: Colors.white70, fontSize: 12)),
                          Text(
                            '${money(u.balance)} ${u.currencyLabel}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 18),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.white24,
                      ),
                      onPressed: () => push(context, const MyRequestsScreen()),
                      icon: const Icon(Icons.receipt_long, size: 17),
                      label: const Text('طلباتي'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // اختيار طريقة التغذية (حوالة مالية / إيداع بنكي)
              const SectionTitle('اختر طريقة التغذية المعتمدة'),
              Row(
                children: [
                  for (final m in methods)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => setState(() => _selectedMethod = m.id),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(
                                vertical: 14, horizontal: 10),
                            decoration: BoxDecoration(
                              color: _selectedMethod == m.id
                                  ? AppColors.primary
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _selectedMethod == m.id
                                    ? AppColors.primary
                                    : const Color(0xFFE0E2EB),
                                width: 1.5,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 6,
                                    offset: Offset(0, 2))
                              ],
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  m.id == 'transfer'
                                      ? Icons.send_to_mobile_rounded
                                      : Icons.account_balance_rounded,
                                  color: _selectedMethod == m.id
                                      ? Colors.white
                                      : AppColors.primary,
                                  size: 28,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  m.name,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _selectedMethod == m.id
                                        ? Colors.white
                                        : AppColors.text,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (activeMethod.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                  child: Text(
                    activeMethod.description,
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 10),

              if (activeMethod.id == 'transfer')
                _buildTransferSection()
              else
                _buildBankSection(u),

              const SizedBox(height: 12),
              _buildFormCard(activeMethod, u),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTransferSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // بيانات المستلم
        StreamBuilder<List<TransferReceiver>>(
          stream: Db.instance.transferReceiversStream(onlyActive: true),
          builder: (context, snap) {
            final receivers = snap.data ?? const [];
            if (receivers.isEmpty) {
              return const WhiteCard(
                child: Text('لا توجد بيانات مستلم مفعّلة حالياً',
                    style: TextStyle(color: AppColors.danger)),
              );
            }
            if (_selectedReceiverId == null ||
                !receivers.any((r) => r.id == _selectedReceiverId)) {
              final def = receivers.where((r) => r.isDefault).firstOrNull;
              _selectedReceiverId = (def ?? receivers.first).id;
            }
            final rcv = receivers.firstWhere((r) => r.id == _selectedReceiverId);

            return WhiteCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.person_pin_circle, color: AppColors.primary),
                      SizedBox(width: 8),
                      Text('بيانات المستلم للتحويل إليه',
                          style: TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 15)),
                    ],
                  ),
                  if (receivers.length > 1) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final r in receivers)
                          ChoiceChip(
                            label: Text(r.fullName),
                            selected: r.id == rcv.id,
                            onSelected: (_) =>
                                setState(() => _selectedReceiverId = r.id),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  _copyRow('الاسم الرباعي للمستلم', rcv.fullName),
                  for (var i = 0; i < rcv.phones.length; i++)
                    _copyRow('رقم المستلم ${i + 1}', rcv.phones[i]),
                  if (rcv.note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(rcv.note,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.muted)),
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 8),

        // اختيار شركة الصرافة
        StreamBuilder<List<ExchangeCompany>>(
          stream: Db.instance.exchangeCompaniesStream(onlyActive: true),
          builder: (context, snap) {
            final companies = snap.data ?? const [];
            if (companies.isEmpty) {
              return const WhiteCard(
                child: Text('لا توجد شركات صرافة مفعّلة حالياً',
                    style: TextStyle(color: AppColors.danger)),
              );
            }
            if (_selectedExchangeId == null ||
                !companies.any((c) => c.id == _selectedExchangeId)) {
              _selectedExchangeId = companies.first.id;
            }
            return WhiteCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.currency_exchange, color: AppColors.primary),
                      SizedBox(width: 8),
                      Text('اختر شركة الصرافة',
                          style: TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 15)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final ex in companies)
                        ChoiceChip(
                          label: Text(ex.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          selected: _selectedExchangeId == ex.id,
                          onSelected: (_) =>
                              setState(() => _selectedExchangeId = ex.id),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildBankSection(AppUser u) {
    return StreamBuilder<List<DepositBank>>(
      stream: Db.instance.depositBanksStream(onlyActive: true),
      builder: (context, bankSnap) {
        final banks = bankSnap.data ?? const [];
        if (banks.isEmpty) {
          return const WhiteCard(
            child: Text('لا توجد بنوك مفعّلة حالياً للإيداع البنكي',
                style: TextStyle(color: AppColors.danger)),
          );
        }
        if (_selectedBankId == null ||
            !banks.any((b) => b.id == _selectedBankId)) {
          _selectedBankId = banks.first.id;
        }
        final bank = banks.firstWhere((b) => b.id == _selectedBankId);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WhiteCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.account_balance, color: AppColors.primary),
                      SizedBox(width: 8),
                      Text('اختر البنك',
                          style: TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 15)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final b in banks)
                        ChoiceChip(
                          label: Text(b.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          selected: b.id == bank.id,
                          onSelected: (_) => setState(() {
                            _selectedBankId = b.id;
                            _selectedBankAccountId = null;
                          }),
                        ),
                    ],
                  ),
                  if (bank.specialNumber.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _copyRow(
                        'الرقم المميز (${bank.name})', bank.specialNumber),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            StreamBuilder<List<DepositBankAccount>>(
              stream: Db.instance.depositBankAccountsStream(
                  bankId: bank.id, onlyActive: true),
              builder: (context, accSnap) {
                final accounts = (accSnap.data ?? const [])
                    .where((a) =>
                        a.accountRegion == 'all' ||
                        a.accountRegion == u.region)
                    .toList();
                if (accounts.isEmpty) {
                  return const WhiteCard(
                    child: Text('لا توجد حسابات متاحة لهذا البنك لمنطقتك',
                        style: TextStyle(color: AppColors.danger)),
                  );
                }
                if (_selectedBankAccountId == null ||
                    !accounts.any((a) => a.id == _selectedBankAccountId)) {
                  _selectedBankAccountId = accounts.first.id;
                  _selectedBankCurrency = accounts.first.currency;
                }
                final acc =
                    accounts.firstWhere((a) => a.id == _selectedBankAccountId);
                _selectedBankCurrency = acc.currency;

                return WhiteCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.credit_card, color: AppColors.primary),
                          SizedBox(width: 8),
                          Text('اختر الحساب البنكي والعملة',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 15)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final a in accounts)
                            ChoiceChip(
                              label: Text('${a.currency} • ${a.currencyLabel}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              selected: a.id == acc.id,
                              onSelected: (_) => setState(() {
                                _selectedBankAccountId = a.id;
                                _selectedBankCurrency = a.currency;
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _copyRow('اسم صاحب الحساب', acc.accountName),
                      _copyRow('رقم الحساب (${acc.currency})', acc.accountNumber),
                      if (acc.currency != 'YER')
                        Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: .15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'ملاحظة: عند الإيداع بـ ${acc.currency} تقوم الإدارة بمراجعة الإيصال واعتماد المبلغ المعادل بعملة محفظتك (${u.currencyLabel}).',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF6D4C00)),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildFormCard(DepositMethodSetting method, AppUser u) {
    final isTransfer = method.id == 'transfer';
    return WhiteCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.edit_document, color: AppColors.primary),
              SizedBox(width: 8),
              Text('بيانات طلب التغذية والإيصال',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
            ],
          ),
          const SizedBox(height: 10),
          if (isTransfer) ...[
            const Text('عملة الحوالة',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final c in const [
                  ('YER', 'ريال يمني (YER)'),
                  ('SAR', 'ريال سعودي (SAR)'),
                  ('USD', 'دولار (USD)'),
                ])
                  ChoiceChip(
                    label: Text(c.$2),
                    selected: _transferCurrency == c.$1,
                    onSelected: (_) =>
                        setState(() => _transferCurrency = c.$1),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          AppField(
            controller: _amountCtrl,
            label: 'المبلغ المحوّل / المودع',
            icon: Icons.payments_outlined,
            keyboard: const TextInputType.numberWithOptions(decimal: true),
          ),
          AppField(
            controller: _refCtrl,
            label: isTransfer ? 'رقم الحوالة / المرجع *' : 'رقم الإشعار / السند البنكي *',
            icon: Icons.tag,
          ),
          AppField(
            controller: _senderNameCtrl,
            label: isTransfer ? 'اسم المرسل' : 'اسم المودع',
            icon: Icons.person_outline,
          ),
          AppField(
            controller: _senderPhoneCtrl,
            label: 'رقم هاتف المرسل / المودع',
            icon: Icons.phone_outlined,
            keyboard: TextInputType.phone,
          ),
          AppField(
            controller: _noteCtrl,
            label: 'ملاحظات إضافية (اختياري)',
            icon: Icons.notes,
          ),
          const SizedBox(height: 6),
          DocPicker(
            key: ValueKey(_pickerEpoch),
            label: method.requiresReceipt
                ? 'صورة إيصال الحوالة / الإيداع (إلزامي) *'
                : 'صورة الإيصال (اختياري)',
            onPicked: (b, ext) => setState(() {
              _receiptBytes = b;
              _receiptExt = ext;
            }),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () => _submit(method: method, user: u),
            icon: const Icon(Icons.upload_file),
            label: Text('إرسال طلب ${method.name} للمراجعة'),
          ),
        ],
      ),
    );
  }
}
