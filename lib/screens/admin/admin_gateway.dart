import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/supabase_config.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';

/// إعداد الربط الحقيقي (API) لشركة اتصالات: الرابط، الهيدرز السرية، قالب الطلب،
/// وكيفية قراءة نتيجة النجاح من رد الشركة.
class AdminGatewayScreen extends StatefulWidget {
  final TelecomProvider provider;
  const AdminGatewayScreen({super.key, required this.provider});

  @override
  State<AdminGatewayScreen> createState() => _AdminGatewayScreenState();
}

class _AdminGatewayScreenState extends State<AdminGatewayScreen> {
  final _url = TextEditingController();
  final _headers = TextEditingController();
  final _body = TextEditingController();
  final _okPath = TextEditingController();
  final _okValue = TextEditingController();
  final _refPath = TextEditingController();
  final _msgPath = TextEditingController();
  final _timeout = TextEditingController(text: '25');
  String _method = 'POST';
  bool _live = false;
  bool _hasHeaders = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final g = await Db.instance.getGateway(widget.provider.id);
      if (!mounted) return;
      setState(() {
        _live = '${g['mode']}' == 'live';
        _url.text = '${g['api_url'] ?? ''}';
        _method = '${g['http_method'] ?? 'POST'}';
        _body.text = '${g['body_template'] ?? ''}';
        _okPath.text = '${g['success_path'] ?? ''}';
        _okValue.text = '${g['success_value'] ?? ''}';
        _refPath.text = '${g['ref_path'] ?? ''}';
        _msgPath.text = '${g['message_path'] ?? ''}';
        _timeout.text = '${g['timeout_sec'] ?? 25}';
        _hasHeaders = g['has_headers'] == true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showMsg(context, friendlyError(e), error: true);
    }
  }

  Future<void> _save() async {
    Map<String, dynamic>? headers;
    final h = _headers.text.trim();
    if (h.isNotEmpty) {
      try {
        final d = jsonDecode(h);
        if (d is! Map) throw const FormatException();
        headers = Map<String, dynamic>.from(d);
      } catch (_) {
        showMsg(context, 'الهيدرز يجب أن تكون JSON صحيحاً، مثال: {"Authorization":"Bearer KEY"}',
            error: true);
        return;
      }
    }
    if (_live && _url.text.trim().isEmpty) {
      showMsg(context, 'أدخل رابط API قبل تفعيل الوضع الحقيقي', error: true);
      return;
    }
    if (_live) {
      final okLive = await confirmDialog(
        context,
        title: 'تفعيل الوضع الحقيقي',
        message:
            'ستُرسل عمليات سداد ${widget.provider.name} إلى الشركة فعلياً وتُخصم من أرصدة العملاء. هل أنت متأكد؟',
        ok: 'تفعيل',
      );
      if (!okLive || !mounted) return;
    }
    final ok = await runBusy(
      context,
      () => Db.instance.saveGateway(
        widget.provider.id,
        mode: _live ? 'live' : 'sandbox',
        apiUrl: _url.text.trim(),
        method: _method,
        headers: headers,
        bodyTemplate: _body.text.trim(),
        successPath: _okPath.text.trim(),
        successValue: _okValue.text.trim(),
        refPath: _refPath.text.trim(),
        messagePath: _msgPath.text.trim(),
        timeout: int.tryParse(toEnDigits(_timeout.text.trim())) ?? 25,
      ),
      success: 'تم حفظ إعدادات الربط',
    );
    if (ok && mounted) {
      _headers.clear();
      _load();
    }
  }

  Widget _f(TextEditingController c, String label,
      {String? hint, int lines = 1, bool ltr = true}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        minLines: lines,
        maxLines: lines,
        textDirection: ltr ? TextDirection.ltr : null,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('ربط API - ${widget.provider.name}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                WhiteCard(
                  margin: const EdgeInsets.only(bottom: 14),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _live,
                    activeColor: AppColors.success,
                    title: Text(_live ? 'وضع حقيقي (Live)' : 'وضع تجريبي (Sandbox)',
                        style: const TextStyle(fontWeight: FontWeight.w900)),
                    subtitle: Text(_live
                        ? 'العمليات تُرسل لشركة الاتصالات فعلياً، وعند الفشل يُسترجع المبلغ تلقائياً.'
                        : 'خصم وتسجيل محاسبي فقط، لا يصل أي شحن حقيقي للرقم.'),
                    onChanged: (v) => setState(() => _live = v),
                  ),
                ),
                _f(_url, 'رابط API', hint: 'https://api.example.com/topup'),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<String>(
                    value: _method,
                    decoration: const InputDecoration(labelText: 'نوع الطلب'),
                    items: const ['POST', 'GET', 'PUT']
                        .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                        .toList(),
                    onChanged: (v) => setState(() => _method = v ?? 'POST'),
                  ),
                ),
                _f(_headers, 'الهيدرز (JSON) - سرية',
                    hint: _hasHeaders
                        ? 'محفوظة - اتركها فارغة للإبقاء عليها'
                        : '{"Authorization":"Bearer KEY"}',
                    lines: 3),
                _f(_body, 'قالب الطلب (JSON)',
                    hint:
                        '{"msisdn":"{{target}}","amount":{{amount}},"product":"{{code}}","ref":"{{ref}}"}',
                    lines: 4),
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                      'المتغيرات: {{target}} الرقم • {{amount}} المبلغ • {{code}} كود الباقة • {{ref}} رقم العملية (يصلح كمعرّف فريد).',
                      style: TextStyle(color: AppColors.muted, fontSize: 12)),
                ),
                const DividerTitle('قراءة نتيجة الشركة'),
                _f(_okPath, 'مسار حقل النجاح في الرد', hint: 'status  أو  data.result'),
                _f(_okValue, 'قيمة النجاح', hint: 'OK  أو  0  أو  true'),
                _f(_refPath, 'مسار رقم العملية عند الشركة (اختياري)', hint: 'data.txid'),
                _f(_msgPath, 'مسار رسالة الخطأ (اختياري)', hint: 'message'),
                _f(_timeout, 'مهلة الانتظار (ثانية)'),
                const SizedBox(height: 4),
                FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.save),
                  label: const Text('حفظ إعدادات الربط'),
                ),
              ],
            ),
    );
  }
}

/// إعداد بوابة التغذية الفورية التلقائية (بنك الكريمي حاسب أو المحافظ الإلكترونية)
class AdminDepositGatewayScreen extends StatefulWidget {
  final PaymentMethod method;
  const AdminDepositGatewayScreen({super.key, required this.method});

  @override
  State<AdminDepositGatewayScreen> createState() =>
      _AdminDepositGatewayScreenState();
}

class _AdminDepositGatewayScreenState extends State<AdminDepositGatewayScreen> {
  static const _kuraimiTemplate =
      '{"SCustID":"{{customer_id}}","REFNO":"{{ref}}","AMOUNT":{{amount}},"CRCY":"{{currency}}","MRCHNTNAME":"AlyousifiNet","PINPASS":"{{pin}}"}';

  final _url = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _body = TextEditingController();
  final _okPath = TextEditingController(text: 'Code');
  final _okValue = TextEditingController(text: '1');
  final _refPath = TextEditingController(text: 'Data.TransactionID');
  final _msgPath = TextEditingController(text: 'Message');
  final _timeout = TextEditingController(text: '25');
  String _type = 'kuraimi';
  String _currency = 'YER';
  bool _live = false;
  bool _hasSecret = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final g = await Db.instance.getDepositGateway(widget.method.id);
      if (!mounted) return;
      setState(() {
        _live = '${g['mode']}' == 'live';
        _type = '${g['gateway_type'] ?? 'kuraimi'}';
        _currency = '${g['currency_zone'] ?? 'YER'}';
        _url.text = '${g['api_url'] ?? ''}';
        _user.text = '${g['merchant_user'] ?? ''}';
        _body.text = '${g['body_template'] ?? ''}';
        _okPath.text = '${g['success_path'] ?? 'Code'}';
        _okValue.text = '${g['success_value'] ?? '1'}';
        _refPath.text = '${g['ref_path'] ?? 'Data.TransactionID'}';
        _msgPath.text = '${g['message_path'] ?? 'Message'}';
        _timeout.text = '${g['timeout_sec'] ?? 25}';
        _hasSecret = g['has_secret'] == true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showMsg(context, friendlyError(e), error: true);
    }
  }

  void _fillKuraimiPreset() {
    setState(() {
      _type = 'kuraimi';
      if (_url.text.trim().isEmpty) {
        _url.text =
            'https://web.kuraimibank.com:443/alkuraimi/api/v1/SendPayment';
      }
      _body.text = _kuraimiTemplate;
      _okPath.text = 'Code';
      _okValue.text = '1';
      _refPath.text = 'Data.TransactionID';
      _msgPath.text = 'Message';
    });
    showMsg(context, 'تم تعبئة قالب حاسب (SendPayment) الافتراضي');
  }

  Future<void> _save() async {
    if (_live && _url.text.trim().isEmpty) {
      showMsg(context, 'أدخل رابط API قبل تفعيل التغذية الفورية', error: true);
      return;
    }
    if (_live) {
      final okLive = await confirmDialog(
        context,
        title: 'تفعيل التغذية التلقائية (Live)',
        message:
            'سيتم سحب مبالغ التغذية عبر (${widget.method.name}) وإضافتها فوراً لأرصدة العملاء عبر بوابة البنك.',
        ok: 'تفعيل الآن',
      );
      if (!okLive || !mounted) return;
    }
    final ok = await runBusy(
      context,
      () => Db.instance.saveDepositGateway(
        widget.method.id,
        mode: _live ? 'live' : 'manual',
        gatewayType: _type,
        apiUrl: _url.text.trim(),
        merchantUser: _user.text.trim(),
        merchantPass: _pass.text.trim(),
        currencyZone: _currency,
        bodyTemplate: _body.text.trim(),
        successPath: _okPath.text.trim(),
        successValue: _okValue.text.trim(),
        refPath: _refPath.text.trim(),
        messagePath: _msgPath.text.trim(),
        timeout: int.tryParse(toEnDigits(_timeout.text.trim())) ?? 25,
      ),
      success: 'تم حفظ إعدادات بوابة التغذية',
    );
    if (ok && mounted) {
      _pass.clear();
      _load();
    }
  }

  Widget _f(TextEditingController c, String label,
      {String? hint, int lines = 1, bool obscure = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        minLines: lines,
        maxLines: obscure ? 1 : lines,
        obscureText: obscure,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('بوابة التغذية - ${widget.method.name}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                WhiteCard(
                  margin: const EdgeInsets.only(bottom: 14),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _live,
                    activeColor: AppColors.success,
                    title: Text(
                        _live
                            ? 'تغذية فورية تلقائية (Live API)'
                            : 'تغذية يدوية عبر الإدارة (Manual)',
                        style: const TextStyle(fontWeight: FontWeight.w900)),
                    subtitle: Text(_live
                        ? 'يتحقق السيرفر من الرمز التعريفي / كود الشراء عبر API ويضيف الرصيد تلقائياً في لحظتها.'
                        : 'يرسل العميل رقم الإشعار، ويتم إضافة الرصيد بعد مراجعة واعتماد الإدارة.'),
                    onChanged: (v) => setState(() => _live = v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<String>(
                    value: _type,
                    decoration: const InputDecoration(labelText: 'نوع البوابة'),
                    items: const [
                      DropdownMenuItem(
                          value: 'kuraimi',
                          child: Text('بنك الكريمي (حاسب / SendPayment)')),
                      DropdownMenuItem(
                          value: 'wallet',
                          child: Text('محفظة إلكترونية (جوالي / جيب / كاش)')),
                      DropdownMenuItem(
                          value: 'custom', child: Text('بوابة دفع مخصصة')),
                    ],
                    onChanged: (v) => setState(() => _type = v ?? 'kuraimi'),
                  ),
                ),
                if (_type == 'kuraimi')
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: OutlinedButton.icon(
                      onPressed: _fillKuraimiPreset,
                      icon: const Icon(Icons.auto_fix_high),
                      label: const Text('تعبئة قالب الكريمي حاسب الافتراضي'),
                    ),
                  ),
                _f(_url, 'رابط بوابة الدفع (Endpoint URL)',
                    hint: 'https://.../SendPayment'),
                _f(_user, 'اسم مستخدم التاجر (API Username)',
                    hint: 'merchant_user'),
                _f(_pass, 'كلمة مرور / مفتاح التاجر (سرّي)',
                    hint: _hasSecret
                        ? 'محفوظة - اتركها فارغة للإبقاء عليها'
                        : 'merchant_password',
                    obscure: true),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<String>(
                    value: _currency,
                    decoration: const InputDecoration(labelText: 'العملة'),
                    items: const ['YER', 'SAR', 'USD']
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setState(() => _currency = v ?? 'YER'),
                  ),
                ),
                _f(_body, 'قالب طلب الدفع (JSON)',
                    hint: _kuraimiTemplate, lines: 4),
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                      'المتغيرات المتاحة: {{customer_id}} رقم الحساب/المميز • {{pin}} الرمز التعريفي/كود الشراء • {{amount}} المبلغ • {{currency}} العملة • {{ref}} رقم الطلب.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12)),
                ),
                const DividerTitle('قراءة رد البنك / المحفظة'),
                _f(_okPath, 'مسار حقل النجاح', hint: 'Code'),
                _f(_okValue, 'قيمة النجاح', hint: '1'),
                _f(_refPath, 'مسار رقم العملية المرجعي',
                    hint: 'Data.TransactionID'),
                _f(_msgPath, 'مسار رسالة البنك', hint: 'Message'),
                _f(_timeout, 'مهلة الانتظار (ثانية)'),
                const SizedBox(height: 4),
                FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.save),
                  label: const Text('حفظ إعدادات بوابة التغذية'),
                ),
              ],
            ),
    );
  }
}

/// لوحة تحكم ومراقبة بوابة صنعاء كاش المتكاملة (SanaaCash API Integration)
class AdminSanaaCashScreen extends StatefulWidget {
  const AdminSanaaCashScreen({super.key});

  @override
  State<AdminSanaaCashScreen> createState() => _AdminSanaaCashScreenState();
}

class _AdminSanaaCashScreenState extends State<AdminSanaaCashScreen> {
  final _baseUrl = TextEditingController();
  final _serverIp = TextEditingController();
  final _userid = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _live = true;
  bool _hasPassword = true;
  bool _loading = true;
  String _selectedGateway = 'default'; // 'default' (south) | 'north'
  double _agentBalance = 0;
  DateTime? _balanceAt;
  String _txnFilter = 'all';

  String get _webhookUrl {
    final base = SupabaseConfig.url.isNotEmpty
        ? SupabaseConfig.url.replaceAll(RegExp(r'/+$'), '')
        : 'https://fgfnqkxxeywwjgtsstia.supabase.co';
    return '$base/functions/v1/sanaacash-webhook';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _serverIp.dispose();
    _userid.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final g = await Db.instance.getSanaaConfig(gateway: _selectedGateway);
      if (!mounted) return;
      final isNorth = _selectedGateway == 'north';
      setState(() {
        _baseUrl.text = '${g['base_url'] ?? 'https://sanaacash.yrbso.net/api/yr/'}';
        _serverIp.text = '${g['server_ip'] ?? '185.11.8.122'}';
        _userid.text = '${g['userid'] ?? (isNorth ? '715332877' : '30628')}';
        _username.text = '${g['username'] ?? (isNorth ? '715332877' : '733957912')}';
        _live = g['live_mode'] != false;
        _hasPassword = g['has_password'] != false;
        _agentBalance = toD(g['last_balance']);
        _balanceAt = parseDate(g['last_balance_at']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showMsg(context, friendlyError(e), error: true);
    }
  }

  Future<void> _checkBalance() async {
    final res = await runBusyValue(
      context,
      () => Db.instance.getSanaaAgentBalance(gateway: _selectedGateway),
    );
    if (res != null && mounted) {
      final code = '${res['resultCode'] ?? ''}';
      if (code == '0' && res['balance'] != null) {
        setState(() {
          _agentBalance = toD(res['balance']);
          _balanceAt = DateTime.now();
        });
        showMsg(
          context,
          'رصيدنا في ${_selectedGateway == 'north' ? 'بوابة الشمال' : 'بوابة الجنوب'}: ${money(_agentBalance)} ريال',
        );
      } else {
        showMsg(
          context,
          'رد البوابة ($code): ${res['resultDesc'] ?? res['message'] ?? ''}',
          error: true,
        );
      }
    }
  }

  Future<void> _syncPending() async {
    final res = await runBusyValue(context, Db.instance.syncPendingSanaaOrders);
    if (res != null && mounted) {
      showMsg(
        context,
        'تم فحص ${res['checked'] ?? 0} عملية: نجحت ${res['succeeded'] ?? 0}، أُلغيت/استُرجعت ${res['failed'] ?? 0}، لا تزال معلقة ${res['still_pending'] ?? 0}',
      );
    }
  }

  Future<void> _save() async {
    if (_baseUrl.text.trim().isEmpty ||
        _userid.text.trim().isEmpty ||
        _username.text.trim().isEmpty) {
      showMsg(context, 'أدخل رابط API ورقم الحساب واسم المستخدم', error: true);
      return;
    }
    final ok = await runBusy(
      context,
      () => Db.instance.saveSanaaConfig(
        baseUrl: _baseUrl.text.trim(),
        serverIp: _serverIp.text.trim(),
        userid: _userid.text.trim(),
        username: _username.text.trim(),
        password: _password.text.trim(),
        liveMode: _live,
        gateway: _selectedGateway,
      ),
      success:
          'تم حفظ إعدادات ${_selectedGateway == 'north' ? 'بوابة الشمال' : 'بوابة الجنوب'}',
    );
    if (ok && mounted) {
      _password.clear();
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('بوابة صنعاء كاش (SanaaCash API)'),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              icon: const Icon(Icons.refresh),
              onPressed: _load,
            ),
          ],
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: AppColors.yellow,
            tabs: [
              Tab(icon: Icon(Icons.settings_ethernet), text: 'الربط والرصيد'),
              Tab(icon: Icon(Icons.receipt_long), text: 'سجل عمليات الربط'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      // اختيار ملف البوابة (بوابة الجنوب / بوابة الشمال)
                      WhiteCard(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('اختر بوابة التسديد لإدارتها',
                                style: TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 14)),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: ChoiceChip(
                                    label: const Center(
                                        child: Text('بوابة الجنوب (عدن)')),
                                    selected: _selectedGateway == 'default',
                                    onSelected: (_) {
                                      if (_selectedGateway != 'default') {
                                        _selectedGateway = 'default';
                                        _password.clear();
                                        _load();
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ChoiceChip(
                                    label: const Center(
                                        child: Text('بوابة الشمال (صنعاء)')),
                                    selected: _selectedGateway == 'north',
                                    onSelected: (_) {
                                      if (_selectedGateway != 'north') {
                                        _selectedGateway = 'north';
                                        _password.clear();
                                        _load();
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      // بطاقة رصيد الوكيل والعمليات المعلقة
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: _selectedGateway == 'north'
                                ? const [AppColors.primary, AppColors.primaryDark]
                                : const [Color(0xFF004D40), Color(0xFF00796B)],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const CircleAvatar(
                                  backgroundColor: Colors.white24,
                                  child: Icon(Icons.account_balance,
                                      color: Colors.white),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text('رصيد الوكيل في صنعاء كاش',
                                          style: TextStyle(
                                              color: Colors.white70,
                                              fontSize: 12)),
                                      Text('${money(_agentBalance)} ر.ي',
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 22,
                                              fontWeight: FontWeight.w900)),
                                    ],
                                  ),
                                ),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: const Color(0xFF004D40),
                                  ),
                                  onPressed: _checkBalance,
                                  icon: const Icon(Icons.sync, size: 18),
                                  label: const Text('فحص الرصيد'),
                                ),
                              ],
                            ),
                            if (_balanceAt != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                  'آخر تحديث: ${fmtDate(_balanceAt)}',
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 11)),
                            ],
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side:
                                      const BorderSide(color: Colors.white54),
                                ),
                                onPressed: _syncPending,
                                icon: const Icon(Icons.playlist_add_check),
                                label: const Text(
                                    'فحص ومزامنة جميع العمليات المعلّقة (info?action=status)'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      WhiteCard(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _live,
                          activeColor: AppColors.success,
                          title: Text(
                            _live
                                ? 'الربط الأوتوماتيكي مفعّل (SanaaCash Live)'
                                : 'الربط الأوتوماتيكي متوقف (Sandbox)',
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          subtitle: const Text(
                            'تفعيل تسديد يمن موبايل، يمن 4G، ADSL، الثابت، عدن نت، يو، سبأفون، واي، الواي فاي والألعاب تلقائياً.',
                          ),
                          onChanged: (v) => setState(() => _live = v),
                        ),
                      ),
                      WhiteCard(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('رابط استقبال تقارير Webhook (backurl)',
                                style: TextStyle(fontWeight: FontWeight.w900)),
                            const SizedBox(height: 4),
                            const Text(
                              'يُرسل تلقائياً مع كل عملية لاستلام التحديث الفوري (done / ban) وإرجاع المبلغ تلقائياً عند الإلغاء:',
                              style: TextStyle(
                                  color: AppColors.muted, fontSize: 12),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.field,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: SelectableText(
                                      _webhookUrl,
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'نسخ الرابط',
                                    icon: const Icon(Icons.copy,
                                        color: AppColors.primary),
                                    onPressed: () {
                                      Clipboard.setData(
                                          ClipboardData(text: _webhookUrl));
                                      showMsg(context, 'تم نسخ رابط الـ Webhook');
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const DividerTitle('بيانات الاعتماد الأساسية'),
                      WhiteCard(
                        margin: EdgeInsets.zero,
                        child: Column(
                          children: [
                            AppField(
                              controller: _baseUrl,
                              label: 'رابط الـ API الأساسي',
                              icon: Icons.link,
                            ),
                            AppField(
                              controller: _serverIp,
                              label: 'عنوان الآيبي (Server IP)',
                              icon: Icons.dns,
                            ),
                            AppField(
                              controller: _userid,
                              label: 'رقم الحساب (userid)',
                              icon: Icons.badge,
                              keyboard: TextInputType.number,
                            ),
                            AppField(
                              controller: _username,
                              label: 'اسم المستخدم (username)',
                              icon: Icons.person,
                            ),
                            AppField(
                              controller: _password,
                              label: _hasPassword
                                  ? 'كلمة المرور (محفوظة - اتركها فارغة للإبقاء عليها)'
                                  : 'كلمة المرور',
                              icon: Icons.lock,
                              obscure: true,
                            ),
                            ElevatedButton.icon(
                              onPressed: _save,
                              icon: const Icon(Icons.save),
                              label: const Text('حفظ إعدادات صنعاء كاش'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final s in [
                                ('all', 'الكل'),
                                (TxnStatus.pending, 'قيد المعالجة (-2)'),
                                (TxnStatus.success, 'ناجحة (0)'),
                                (TxnStatus.failed, 'ملغاة / مسترجعة'),
                              ])
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4),
                                  child: ChoiceChip(
                                    label: Text(s.$2),
                                    selected: _txnFilter == s.$1,
                                    onSelected: (_) =>
                                        setState(() => _txnFilter = s.$1),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: StreamView<List<SanaaCashTxn>>(
                          stream: Db.instance.sanaaTxnsStream(),
                          builder: (context, items) {
                            final list = _txnFilter == 'all'
                                ? items
                                : items
                                    .where((e) => e.status == _txnFilter)
                                    .toList();
                            if (list.isEmpty) {
                              return const EmptyView(
                                  text: 'لا توجد عمليات في سجل صنعاء كاش');
                            }
                            return ListView.builder(
                              padding: const EdgeInsets.all(12),
                              itemCount: list.length,
                              itemBuilder: (c, i) {
                                final t = list[i];
                                return WhiteCard(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                       Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '#${t.transId} • ${t.service} (${t.action})',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w900),
                                            ),
                                          ),
                                          Container(
                                            margin: const EdgeInsetsDirectional.only(end: 6),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: (t.gatewayProfile == 'north'
                                                      ? AppColors.primary
                                                      : Colors.teal)
                                                  .withValues(alpha: .12),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              t.gatewayProfile == 'north'
                                                  ? 'شمال'
                                                  : 'جنوب',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: t.gatewayProfile == 'north'
                                                    ? AppColors.primary
                                                    : Colors.teal.shade700,
                                              ),
                                            ),
                                          ),
                                          StatusChip(t.status),
                                        ],
                                      ),
                                      const Divider(height: 12),
                                      InfoRow('الهاتف / المعرف', t.mobile),
                                      InfoRow('المبلغ / المخصوم',
                                          '${money(t.amount)} / ${money(t.charged)} ر.ي'),
                                      if (t.operatorCode.isNotEmpty)
                                        InfoRow('الكود', t.operatorCode),
                                      if (t.resultCode.isNotEmpty)
                                        InfoRow('كود النتيجة',
                                            '${t.resultCode} ${t.resultDesc}'),
                                      if (t.cardNumber.isNotEmpty)
                                        InfoRow('الكرت',
                                            '${t.cardNumber}${t.cardPassword.isNotEmpty ? ' / ${t.cardPassword}' : ''}'),
                                      if (t.refunded)
                                        const Text(
                                            '✓ تم إرجاع المبلغ تلقائياً لمحفظة العميل',
                                            style: TextStyle(
                                                color: AppColors.success,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 12)),
                                      Text(fmtDate(t.createdAt),
                                          style: const TextStyle(
                                              color: AppColors.muted,
                                              fontSize: 11)),
                                      if (t.status == TxnStatus.pending) ...[
                                        const SizedBox(height: 8),
                                        OutlinedButton.icon(
                                          onPressed: () async {
                                            final r = await runBusyValue(
                                              context,
                                              () => Db.instance
                                                  .checkSanaaOrderStatus(
                                                      transId: t.transId),
                                            );
                                            if (r != null && context.mounted) {
                                              showMsg(context,
                                                  '${r['message'] ?? r['status'] ?? ''}');
                                            }
                                          },
                                          icon: const Icon(Icons.sync, size: 17),
                                          label: const Text(
                                              'فحص حالة العملية (info?action=status)'),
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
                ],
              ),
      ),
    );
  }
}
