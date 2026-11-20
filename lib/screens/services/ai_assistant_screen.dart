import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/pricing.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/ai_engine.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';

class _ChatEntry {
  final bool isUser;
  final String text;
  final List<Map<String, dynamic>> cards;
  final List<Map<String, dynamic>> copyItems;
  final List<String> suggestions;
  final bool usedLlm;
  final bool isOffline;

  const _ChatEntry({
    required this.isUser,
    required this.text,
    this.cards = const [],
    this.copyItems = const [],
    this.suggestions = const [],
    this.usedLlm = false,
    this.isOffline = false,
  });
}

/// المساعد الذكي الخاص بتطبيق اليوسفي نت (اليوسفي AI)
/// يدعم الاتصال المباشر عبر السحابة، ويتحول تلقائياً إلى المحرك المحلي المدرَّب عند ضياع الإنترنت.
class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final List<_ChatEntry> _messages = [];
  bool _loading = false;
  bool _bootstrapped = false;
  AiOfflineContext _offlineCtx = const AiOfflineContext();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initWelcome());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _initWelcome() async {
    if (_bootstrapped || !mounted) return;
    _bootstrapped = true;
    final auth = context.read<AuthService>();
    final u = auth.user;
    final s = auth.settings;
    final isReportAdmin =
        u != null && (u.isAdmin || u.adminCan(AdminPerms.reports));

    if (u != null) {
      final cached = await AlYousifiAiEngine.loadCache(
        userId: u.id,
        allowAdminSummary: isReportAdmin,
      );
      if (mounted) {
        setState(() {
          _offlineCtx = cached.copyWith(user: u, settings: s);
        });
      }
      unawaited(_syncOfflineCache(u, s, isReportAdmin));
    }

    final rate = _offlineCtx.conversionRate > 0
        ? _offlineCtx.conversionRate
        : PricingConfig.defaultConversionRate;

    if (!mounted) return;
    setState(() {
      _messages.add(
        _ChatEntry(
          isUser: false,
          text: u == null
              ? 'مرحباً بك في «اليوسفي AI». اسألني عن تحويل العملات أو أسعار الباقات وقواعد البوابات.'
              : 'أهلاً بك ${u.name} في «اليوسفي AI» المساعد الذكي للتطبيق.\n'
                  'أستطيع حساب التحويل فوراً (1 قديم = $rate جديد)، فحص رصيدك وآخر عملياتك، توضيح أسعار سبأفون وYOO، وإظهار حسابات الإيداع البنكية${isReportAdmin ? '، وتحليل تكلفة صنعاء كاش وصافي الربح' : ''} — وأستمر بالعمل حتى لو انقطع الإنترنت.',
          cards: u == null
              ? const []
              : [
                  {
                    'title': 'رصيدك الحالي',
                    'value': '${money(u.balance)} ${u.currencyShort}',
                    'tone': 'success',
                  },
                  {
                    'title': 'نوع الحساب',
                    'value': u.regionLabel,
                    'subtitle': 'مقيد من الإدارة فقط',
                    'tone': 'info',
                  },
                ],
          suggestions: [
            'كم رصيدي الحالي؟',
            'احسب تحويل 1000 قديم إلى جديد',
            'أسعار سبأفون وYOO',
            'طرق التغذية البنكية والحوالات',
            'شروط تسديد يمن موبايل',
            if (isReportAdmin) 'كم كلفنا في صنعاء كاش وكم استفدنا اليوم؟',
            if (isReportAdmin) 'ملخص الأرباح الشهري',
          ],
        ),
      );
    });
  }

  Future<void> _syncOfflineCache(
    AppUser u,
    AppSettings s,
    bool isReportAdmin,
  ) async {
    try {
      final rates = await Db.instance
          .exchangeRatesStream()
          .first
          .timeout(const Duration(seconds: 6));
      final pricing = rates.isNotEmpty
          ? PricingConfig.fromRates(rates)
          : const PricingConfig();

      List<DepositBank> banks = const [];
      List<DepositBankAccount> accounts = const [];
      List<ExchangeCompany> exchanges = const [];
      List<TransferReceiver> receivers = const [];
      List<Txn> txns = const [];
      final pkgs = <Package>[];
      Map<String, dynamic>? adminSummary;

      await Future.wait([
        Db.instance
            .depositBanksStream(onlyActive: true)
            .first
            .timeout(const Duration(seconds: 6))
            .then((v) => banks = v)
            .catchError((_) => const <DepositBank>[]),
        Db.instance
            .depositBankAccountsStream(onlyActive: true)
            .first
            .timeout(const Duration(seconds: 6))
            .then((v) => accounts = v)
            .catchError((_) => const <DepositBankAccount>[]),
        Db.instance
            .exchangeCompaniesStream(onlyActive: true)
            .first
            .timeout(const Duration(seconds: 6))
            .then((v) => exchanges = v)
            .catchError((_) => const <ExchangeCompany>[]),
        Db.instance
            .transferReceiversStream(onlyActive: true)
            .first
            .timeout(const Duration(seconds: 6))
            .then((v) => receivers = v)
            .catchError((_) => const <TransferReceiver>[]),
        Db.instance
            .userTxns(u.id, limit: 15)
            .first
            .timeout(const Duration(seconds: 6))
            .then((v) => txns = v)
            .catchError((_) => const <Txn>[]),
        for (final pid in const ['yemen_mobile', 'sabafon', 'you', 'yemen_4g'])
          Db.instance
              .packagesStream(pid)
              .first
              .timeout(const Duration(seconds: 6))
              .then((v) {
                pkgs.addAll(v);
                return v;
              })
              .catchError((_) => const <Package>[]),
        if (isReportAdmin)
          Db.instance
              .accountingSummary(
                from: DateTime(
                  DateTime.now().year,
                  DateTime.now().month,
                  DateTime.now().day,
                ),
                to: DateTime.now(),
              )
              .timeout(const Duration(seconds: 6))
              .then((v) => adminSummary = v)
              .catchError((_) => <String, dynamic>{}),
      ]);

      await AlYousifiAiEngine.saveCache(
        userId: u.id,
        conversionRate: pricing.effectiveConversionRate,
        northSar: pricing.northSar,
        southSar: pricing.southSar,
        packages: pkgs.isNotEmpty ? pkgs : null,
        recentTxns: txns.isNotEmpty ? txns : null,
        banks: banks.isNotEmpty ? banks : null,
        bankAccounts: accounts.isNotEmpty ? accounts : null,
        exchangeCompanies: exchanges.isNotEmpty ? exchanges : null,
        receivers: receivers.isNotEmpty ? receivers : null,
        adminSummary: (adminSummary != null && adminSummary!.isNotEmpty)
            ? adminSummary
            : null,
        allowAdminSummary: isReportAdmin,
      );

      if (!mounted) return;
      final refreshed = await AlYousifiAiEngine.loadCache(
        userId: u.id,
        allowAdminSummary: isReportAdmin,
      );
      if (!mounted) return;
      setState(() {
        _offlineCtx = refreshed.copyWith(
          user: context.read<AuthService>().user ?? u,
          settings: context.read<AuthService>().settings,
        );
      });
    } catch (_) {
      // في حال انقطاع الإنترنت نكتفي بالكاش المحلي دون أي إزعاج للمستخدم
    }
  }

  Future<void> _send(String raw) async {
    final q = raw.trim();
    if (q.isEmpty || _loading) return;
    _ctrl.clear();
    final auth = context.read<AuthService>();
    final liveCtx = _offlineCtx.copyWith(
      user: auth.user,
      settings: auth.settings,
    );

    setState(() {
      _messages.add(_ChatEntry(isUser: true, text: q));
      _loading = true;
    });
    _scrollToBottom();

    try {
      final res = await Db.instance.askAiAssistant(q, offlineContext: liveCtx);
      final cards = (res['cards'] is List)
          ? List<Map<String, dynamic>>.from(
              (res['cards'] as List).map((e) => Map<String, dynamic>.from(e)),
            )
          : const <Map<String, dynamic>>[];
      final copyItems = (res['copy_items'] is List)
          ? List<Map<String, dynamic>>.from(
              (res['copy_items'] as List)
                  .map((e) => Map<String, dynamic>.from(e)),
            )
          : const <Map<String, dynamic>>[];
      final suggestions = (res['suggestions'] is List)
          ? List<String>.from(
              (res['suggestions'] as List).map((e) => '$e'),
            )
          : const <String>[];

      if (!mounted) return;
      setState(() {
        _messages.add(
          _ChatEntry(
            isUser: false,
            text: '${res['reply'] ?? ''}',
            cards: cards,
            copyItems: copyItems,
            suggestions: suggestions,
            usedLlm: res['used_llm'] == true,
            isOffline: res['offline'] == true,
          ),
        );
      });
    } catch (e) {
      // fallback أمان إضافي للوضع المحلي
      final fallback = AlYousifiAiEngine.answer(
        q,
        ctx: liveCtx,
        isOfflineFallback: true,
      );
      if (!mounted) return;
      setState(() {
        _messages.add(
          _ChatEntry(
            isUser: false,
            text: '${fallback['reply'] ?? friendlyError(e)}',
            cards: (fallback['cards'] as List? ?? const [])
                .map((x) => Map<String, dynamic>.from(x as Map))
                .toList(),
            copyItems: (fallback['copy_items'] as List? ?? const [])
                .map((x) => Map<String, dynamic>.from(x as Map))
                .toList(),
            suggestions: (fallback['suggestions'] as List? ?? const [])
                .map((x) => '$x')
                .toList(),
            isOffline: true,
          ),
        );
      });
    } finally {
      if (mounted) setState(() => _loading = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Color _toneColor(String? tone) => switch (tone) {
        'success' => AppColors.success,
        'danger' => AppColors.danger,
        'warning' => AppColors.accent,
        _ => AppColors.info,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome, size: 20, color: AppColors.yellow),
            SizedBox(width: 8),
            Text('اليوسفي AI — المساعد الذكي'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'محادثة جديدة',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() {
                _messages.clear();
                _bootstrapped = false;
              });
              _initWelcome();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
              itemCount: _messages.length + (_loading ? 1 : 0),
              itemBuilder: (c, i) {
                if (_loading && i == _messages.length) {
                  return Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: WhiteCard(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Text(
                            'اليوسفي AI يحلل البيانات...',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final msg = _messages[i];
                if (msg.isUser) {
                  return Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10, right: 40),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        gradient: AppColors.gradient,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        msg.text,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  );
                }

                return Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12, left: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.black12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .04),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.auto_awesome,
                                size: 16, color: AppColors.primary),
                            const SizedBox(width: 6),
                            const Text(
                              'اليوسفي AI',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: AppColors.primary,
                                fontSize: 12.5,
                              ),
                            ),
                            if (msg.isOffline) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.accent.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'وضع بدون إنترنت',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.accent,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                            if (msg.usedLlm) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: AppColors.softPrimary,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'ذكي',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.primaryDark,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          msg.text,
                          style: const TextStyle(
                            fontSize: 13.5,
                            height: 1.5,
                            color: AppColors.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (msg.cards.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final card in msg.cards)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: _toneColor('${card['tone']}')
                                        .withValues(alpha: .08),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: _toneColor('${card['tone']}')
                                          .withValues(alpha: .28),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '${card['title'] ?? ''}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.muted,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${card['value'] ?? ''}',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: _toneColor('${card['tone']}'),
                                        ),
                                      ),
                                      if ('${card['subtitle'] ?? ''}'
                                          .isNotEmpty)
                                        Text(
                                          '${card['subtitle']}',
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (msg.copyItems.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          for (final ci in msg.copyItems)
                            Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.field,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${ci['label'] ?? ''}: ${ci['value'] ?? ''}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.copy,
                                        size: 16, color: AppColors.primary),
                                    onPressed: () {
                                      Clipboard.setData(
                                        ClipboardData(
                                            text: '${ci['value'] ?? ''}'),
                                      );
                                      showMsg(context, 'تم النسخ للحافظة');
                                    },
                                  ),
                                ],
                              ),
                            ),
                        ],
                        if (msg.suggestions.isNotEmpty &&
                            i == _messages.length - 1) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final s in msg.suggestions)
                                ActionChip(
                                  label: Text(
                                    s,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  backgroundColor: AppColors.softPrimary,
                                  side: BorderSide(
                                    color: AppColors.primary
                                        .withValues(alpha: .25),
                                  ),
                                  onPressed: () => _send(s),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.black12)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: InputDecoration(
                        hintText:
                            'اسأل عن رصيدك، تحويل، باقة، تغذية، أو الأرباح...',
                        filled: true,
                        fillColor: AppColors.field,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: AppColors.primary,
                    child: IconButton(
                      icon: const Icon(Icons.send_rounded,
                          color: Colors.white, size: 20),
                      onPressed: _loading ? null : () => _send(_ctrl.text),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
