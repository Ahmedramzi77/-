import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';
import '../../widgets/doc_picker.dart';
import 'transfer_screen.dart';
import 'txn_screens.dart';

/// شاشة إدارة النقاط والفروع (مطابقة للقطتي الشاشة 13 و 18)
class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final u = context.watch<AuthService>().user!;

    return Scaffold(
      appBar: LightHeader(
        title: 'إدارة النقاط والفروع',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppColors.primary),
            onPressed: () => setState(() {}),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => push(context, const AddCustomerScreen()),
        child: const Icon(Icons.add, size: 30),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: SearchField(
                    hint: 'الاسم | رقم الحساب | الموبايل',
                    onChanged: (v) => setState(() => _q = v.trim()),
                  ),
                ),
                const SizedBox(width: 10),
                PurpleSquareButton(
                  icon: Icons.filter_list,
                  onTap: () => setState(() {}),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamView<List<AppUser>>(
              stream: Db.instance.childUsers(u.id),
              builder: (context, users) {
                final list = _q.isEmpty
                    ? users
                    : users
                        .where((c) =>
                            c.name.contains(_q) ||
                            c.phone.contains(_q) ||
                            '${c.accountNumber}'.contains(_q))
                        .toList();

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('العدد : ${list.length}',
                          style: const TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w800,
                              fontSize: 16)),
                    ),
                    if (list.isEmpty)
                      const Expanded(
                        child: EmptyView(
                          icon: Icons.groups_outlined,
                          text: 'لا يوجد عملاء أو نقاط تابعة لك حالياً',
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 80),
                          itemCount: list.length,
                          itemBuilder: (c, i) {
                            final item = list[i];
                            return WhiteCard(
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.name,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 16),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item.phone,
                                          style: const TextStyle(
                                              color: AppColors.muted,
                                              fontWeight: FontWeight.w700),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              'الرصيد: ${money(item.balance)}',
                                              style: const TextStyle(
                                                  color: AppColors.danger,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 15),
                                            ),
                                            Text(
                                              'الحالة: ${UserStatus.label(item.status)}',
                                              style: TextStyle(
                                                  color: UserStatus.color(
                                                      item.status),
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 15),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    onSelected: (act) {
                                      if (act == 'transfer') {
                                        push(
                                          context,
                                          TransferScreen(
                                            initialAccount: item.accountNumber,
                                            initialName: item.name,
                                          ),
                                        );
                                      } else if (act == 'txns') {
                                        push(
                                          context,
                                          TxnListScreen(
                                            title: 'عمليات ${item.name}',
                                            userId: item.id,
                                          ),
                                        );
                                      } else if (act == 'wa') {
                                        openWhatsApp(context,
                                            phone: item.phone,
                                            message: 'مرحباً ${item.name}');
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                          value: 'transfer',
                                          child: Text('تغذية / تحويل رصيد')),
                                      PopupMenuItem(
                                          value: 'txns',
                                          child: Text('كشف عمليات العميل')),
                                      PopupMenuItem(
                                          value: 'wa',
                                          child: Text('مراسلة واتساب')),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// شاشة اضافة عميل جديد (مطابقة للقطة الشاشة 18)
class AddCustomerScreen extends StatefulWidget {
  const AddCustomerScreen({super.key});

  @override
  State<AddCustomerScreen> createState() => _AddCustomerScreenState();
}

class _AddCustomerScreenState extends State<AddCustomerScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _name = TextEditingController();
  final _activity = TextEditingController();
  final _address = TextEditingController();
  final _username = TextEditingController();
  final _pass = TextEditingController();
  final _docNo = TextEditingController();
  String _docType = docTypes.first;
  String? _accountRegion;
  bool _hidePass = true;
  Uint8List? _docBytes;
  String _docExt = 'jpg';

  @override
  void initState() {
    super.initState();
    _phone.addListener(() {
      if (_username.text.isEmpty ||
          _username.text ==
              _phone.text.substring(
                  0, (_phone.text.length - 1).clamp(0, _phone.text.length))) {
        _username.text = _phone.text;
      }
    });
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final auth = context.read<AuthService>();
    final me = auth.user!;
    final selectedRegion =
        _accountRegion ?? auth.settings.defaultAccountRegion;
    if (!me.isAdmin && _docBytes == null) {
      showMsg(context, 'يرجى إرفاق صورة البطاقة أو الجواز لتوثيق العميل',
          error: true);
      return;
    }
    final nav = Navigator.of(context);
    final createdId = await runBusyValue(
      context,
      () async {
        final id = await auth.createAccountFor(
          name: _name.text.trim(),
          phone: normalizePhone(_phone.text),
          password: _pass.text,
          address: _address.text.trim(),
          activity: _activity.text.trim(),
          docType: _docType,
          docNumber: toEnDigits(_docNo.text.trim()),
          docBytes: _docBytes,
          docExt: _docExt,
          parentId: me.id,
        );
        if (me.isAdmin) {
          await Db.instance.adminSetUserRegion(
            id,
            selectedRegion,
            selectedRegion == 'south' ? 'new_yer' : 'old_yer',
          );
        }
        return id;
      },
      success: me.isAdmin
          ? 'تمت إضافة الحساب، يمكنك تفعيله من لوحة الإدارة'
          : 'تم إرسال طلب إضافة العميل لمراجعة وموافقة الإدارة',
    );
    if (createdId != null) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final me = auth.user!;
    _accountRegion ??= auth.settings.defaultAccountRegion;

    return Scaffold(
      appBar: const LightHeader(title: 'اضافة عميل جديد'),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const DividerTitle('البيانات الشخصية'),
            AppField(
              controller: _phone,
              label: 'رقم الهاتف',
              icon: Icons.phone,
              keyboard: TextInputType.phone,
              validator: requiredV,
              suffix: const Icon(Icons.person_add_alt_1),
            ),
            AppField(
              controller: _name,
              label: 'الاسم الرباعي مع اللقب',
              icon: Icons.person,
              validator: requiredV,
            ),
            AppField(
              controller: _activity,
              label: 'النشاط التجاري',
              icon: Icons.account_balance,
              validator: requiredV,
            ),
            AppField(
              controller: _address,
              label: 'العنوان',
              icon: Icons.location_on_outlined,
              validator: requiredV,
            ),
            const DividerTitle('بيانات الدخول'),
            AppField(
              controller: _username,
              label: 'اسم الدخول (رقم الهاتف)',
              icon: Icons.person_outline,
              validator: requiredV,
            ),
            AppField(
              controller: _pass,
              label: 'كلمة السر',
              icon: Icons.lock_outline,
              obscure: _hidePass,
              validator: (v) =>
                  (v ?? '').length < 6 ? '6 أحرف على الأقل' : null,
              suffix: IconButton(
                icon: Icon(
                    _hidePass ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _hidePass = !_hidePass),
              ),
            ),
            const Align(
              alignment: Alignment.centerRight,
              child: Text('اختر نوع الوثيقة',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ),
            const SizedBox(height: 8),
            DocTypeSelector(
              value: _docType,
              onChanged: (v) => setState(() => _docType = v),
            ),
            AppField(
              controller: _docNo,
              label: 'رقم الوثيقة',
              icon: Icons.badge_outlined,
              validator: requiredV,
            ),
            DocPicker(
              onPicked: (b, e) {
                _docBytes = b;
                _docExt = e;
              },
            ),
            if (me.isAdmin) ...[
              const SizedBox(height: 8),
              const DividerTitle('نوع الحساب والنطاق (للمدير فقط)'),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('حساب شمال (ريال قديم)')),
                      selected: _accountRegion == 'north',
                      onSelected: (_) => setState(() => _accountRegion = 'north'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('حساب جنوب (ريال جديد)')),
                      selected: _accountRegion == 'south',
                      onSelected: (_) => setState(() => _accountRegion = 'south'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            ElevatedButton(onPressed: _submit, child: const Text('إضافة')),
          ],
        ),
      ),
    );
  }
}
