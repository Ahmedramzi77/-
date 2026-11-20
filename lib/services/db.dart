import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/pricing.dart';
import '../core/supabase_config.dart';
import '../core/utils.dart';
import '../models/models.dart';
import 'ai_engine.dart';
import 'local_store.dart';

/// طبقة الوصول للبيانات (تعمل عبر Supabase Cloud عند ربطه، أو عبر المحرك المحلي الفوري تلقائياً).
class Db {
  Db._();
  static final instance = Db._();

  bool get _cloud => SupabaseConfig.isConnected;
  SupabaseClient get c => SupabaseConfig.client!;
  LocalStore get _loc => LocalStore.instance;

  String get uid => _cloud ? c.auth.currentUser!.id : (_loc.currentUid ?? '');

  final StreamController<String> _refreshCtrl =
      StreamController<String>.broadcast();

  Stream<String> refreshStream(String table) =>
      _refreshCtrl.stream.where((t) => t == '*' || t == table);

  void notifyTableChanged(String table) {
    if (!_refreshCtrl.isClosed) _refreshCtrl.add(table);
  }

  void refreshAll() => notifyTableChanged('*');

  // ---------------------------------------------------------------------------
  // مساعدات البث المرن (HTTP-first + Realtime بالخلفية بلا انقطاع عند فشل WebSocket)
  // ---------------------------------------------------------------------------
  Stream<List<T>> _stream<T>(
    String table,
    T Function(Json) fromMap, {
    String? eqCol,
    Object? eqVal,
    int? limit,
    bool Function(T)? where,
    int Function(T, T)? sort,
  }) {
    if (!_cloud) {
      return _loc.watch(() {
        var l = _loc.getAll(table, fromMap);
        if (where != null) l = l.where(where).toList();
        if (sort != null) l.sort(sort);
        if (limit != null && l.length > limit) l = l.sublist(0, limit);
        return l;
      });
    }

    List<T> transform(List<dynamic> rows) {
      var l = rows
          .whereType<Map>()
          .map((e) => fromMap(Map<String, dynamic>.from(e)))
          .toList();
      if (where != null) l = l.where(where).toList();
      if (sort != null) l.sort(sort);
      if (limit != null && l.length > limit) l = l.sublist(0, limit);
      return l;
    }

    late StreamController<List<T>> ctrl;
    StreamSubscription? rtSub;
    StreamSubscription? busSub;
    var emitted = false;

    Future<void> fetchHttp({bool reportError = false}) async {
      try {
        dynamic q = c.from(table).select();
        if (eqCol != null && eqVal != null) {
          q = q.eq(eqCol, eqVal);
        }
        final rows = await q;
        if (!ctrl.isClosed && rows is List) {
          emitted = true;
          ctrl.add(transform(rows));
        }
      } catch (e) {
        if (reportError && !emitted && !ctrl.isClosed) {
          ctrl.addError(e);
        }
      }
    }

    ctrl = StreamController<List<T>>.broadcast(
      onListen: () {
        // 1) تحميل فوري via HTTP
        fetchHttp(reportError: true);

        // 2) تحديث عند أي تغيير محلي في نفس الجدول
        busSub = refreshStream(table).listen((_) => fetchHttp());

        // 3) بث Realtime بالخلفية مع تجاهل أي انقطاع مؤقت
        try {
          final pk = table == 'chats'
              ? 'user_id'
              : (table == 'sanaacash_transactions' ? 'trans_id' : 'id');
          dynamic sb = c.from(table).stream(primaryKey: [pk]);
          if (eqCol != null && eqVal != null) {
            sb = sb.eq(eqCol, eqVal);
          }
          rtSub = (sb as Stream<List<Map<String, dynamic>>>).listen((rows) {
            if (!ctrl.isClosed) {
              emitted = true;
              ctrl.add(transform(rows));
            }
          }, onError: (_) {
            // تجاهل RealtimeSubscribeException(timedOut) طالما HTTP يعمل
          });
        } catch (_) {}
      },
      onCancel: () {
        rtSub?.cancel();
        busSub?.cancel();
        ctrl.close();
      },
    );

    return ctrl.stream;
  }

  int _byDateDesc(DateTime? a, DateTime? b) =>
      (b ?? DateTime(2000)).compareTo(a ?? DateTime(2000));

  Future<Json> _rpc(String fn, Map<String, dynamic> params) async {
    final r = await c.rpc(fn, params: params);
    if (r is Map) return Map<String, dynamic>.from(r);
    return {'result': r};
  }

  // ---------------------------------------------------------------------------
  // القراءات (Streams)
  // ---------------------------------------------------------------------------
  Stream<List<TelecomProvider>> providersStream({bool onlyActive = true}) =>
      _stream('providers', TelecomProvider.fromMap,
          where: onlyActive ? (e) => e.active : null,
          sort: (a, b) => a.order.compareTo(b.order));

  Stream<List<Package>> packagesStream(String providerId,
          {bool onlyActive = true}) =>
      _stream('packages', Package.fromMap,
          where: (e) => e.providerId == providerId && (!onlyActive || e.active),
          sort: (a, b) => a.price.compareTo(b.price));

  Stream<List<WifiNetwork>> wifiStream({bool onlyActive = true}) =>
      _stream('wifi_networks', WifiNetwork.fromMap,
          where: onlyActive ? (e) => e.active : null,
          sort: (a, b) => a.number.compareTo(b.number));

  Stream<List<WifiNetwork>> myNetworks() => _stream(
      'wifi_networks', WifiNetwork.fromMap,
      where: (e) => e.ownerId == uid,
      sort: (a, b) => a.number.compareTo(b.number));

  Stream<List<Product>> productsStream(String kind, {bool onlyActive = true}) =>
      _stream('products', Product.fromMap,
          where: (e) => e.kind == kind && (!onlyActive || e.active),
          sort: (a, b) => a.order.compareTo(b.order));

  Stream<List<Offer>> offersStream(String productId,
          {bool onlyActive = true}) =>
      _stream('offers', Offer.fromMap,
          where: (e) => e.productId == productId && (!onlyActive || e.active),
          sort: (a, b) => a.price.compareTo(b.price));

  Stream<List<PaymentMethod>> paymentMethodsStream({bool onlyActive = true}) =>
      _stream('payment_methods', PaymentMethod.fromMap,
          where: onlyActive ? (e) => e.active : null,
          sort: (a, b) => a.order.compareTo(b.order));

  Stream<List<Txn>> userTxns(String userId, {int limit = 100}) => _stream(
      'transactions', Txn.fromMap,
      eqCol: 'user_id',
      eqVal: userId,
      where: (e) => e.userId == userId,
      limit: limit,
      sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt));

  Stream<List<Txn>> allTxns({int limit = 300}) => _stream(
      'transactions', Txn.fromMap,
      limit: limit, sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt));

  Stream<List<ServiceRequest>> userRequests(String userId) => _stream(
      'service_requests', ServiceRequest.fromMap,
      eqCol: 'user_id',
      eqVal: userId,
      where: (e) => e.userId == userId,
      sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt));

  Stream<List<ServiceRequest>> allRequests() => _stream(
      'service_requests', ServiceRequest.fromMap,
      limit: 300, sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt));

  Stream<List<DepositRequest>> userDeposits(String userId) => _stream(
      'deposit_requests', DepositRequest.fromMap,
      eqCol: 'user_id',
      eqVal: userId,
      where: (e) => e.userId == userId,
      sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt));

  Stream<List<DepositRequest>> allDeposits() => _stream(
      'deposit_requests', DepositRequest.fromMap,
      limit: 300, sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt));

  Stream<List<AppUser>> allUsers() => _stream('users', AppUser.fromMap,
      sort: (a, b) => a.accountNumber.compareTo(b.accountNumber));

  Stream<List<AppUser>> childUsers(String parentId) => _stream(
      'users', AppUser.fromMap,
      eqCol: 'parent_id',
      eqVal: parentId,
      where: (e) => e.parentId == parentId,
      sort: (a, b) => a.accountNumber.compareTo(b.accountNumber));

  Stream<List<AppNotification>> myNotifications() => _stream(
      'notifications', AppNotification.fromMap,
      limit: 100,
      where: (e) => e.target == 'all' || e.target == uid,
      sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt));

  Stream<List<AppNotification>> allNotifications() => _stream(
      'notifications', AppNotification.fromMap,
      limit: 100, sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt));

  Stream<List<ChatThread>> chatThreads() => _stream(
      'chats', ChatThread.fromMap,
      sort: (a, b) => _byDateDesc(a.updatedAt, b.updatedAt));

  Stream<List<ChatMessage>> chatMessages(String userId) => _stream(
      'chat_messages', ChatMessage.fromMap,
      eqCol: 'user_id',
      eqVal: userId,
      where: (e) => e.userId == userId,
      sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt));

  Stream<List<LedgerAccount>> ledgerStream() => _stream(
      'ledger_accounts', LedgerAccount.fromMap,
      eqCol: 'user_id',
      eqVal: uid,
      where: (e) => e.userId == uid,
      sort: (a, b) => a.name.compareTo(b.name));

  Stream<List<LedgerEntry>> ledgerEntries(String accountId) => _stream(
      'ledger_entries', LedgerEntry.fromMap,
      eqCol: 'account_id',
      eqVal: accountId,
      where: (e) => e.accountId == accountId,
      sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt));

  Future<Map<String, int>> wifiStock(String networkId) async {
    if (!_cloud) return _loc.wifiStock(networkId);
    final r = await c.rpc('wifi_stock', params: {'p_network': networkId});
    final out = <String, int>{};
    for (final row in (r as List)) {
      out[row['category_id'] as String] = toI(row['stock']);
    }
    return out;
  }

  Stream<List<WifiCardItem>> networkCards(String networkId) => _stream(
      'wifi_cards', WifiCardItem.fromMap,
      eqCol: 'network_id',
      eqVal: networkId,
      where: (e) => e.networkId == networkId,
      sort: (a, b) => a.sold == b.sold ? 0 : (a.sold ? 1 : -1));

  Future<Json> dashboard() async =>
      _cloud ? _rpc('dashboard_stats', {}) : _loc.dashboard();

  Stream<List<SanaaCashTxn>> sanaaTxnsStream({int limit = 150}) => _cloud
      ? _stream('sanaacash_transactions', SanaaCashTxn.fromMap,
          limit: limit, sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt))
      : Stream.value(const []);

  Future<Json> _invokeDispatch(Map<String, dynamic> payload) async {
    if (!_cloud) {
      throw AppException('بوابة صنعاء كاش تتطلب الاتصال بـ Supabase Cloud');
    }
    try {
      final res = await c.functions.invoke('topup-dispatch', body: payload);
      if (res.data is Map) return Map<String, dynamic>.from(res.data as Map);
      return <String, dynamic>{};
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map && d['message'] != null) {
        throw AppException('${d['message']}');
      }
      throw AppException(e.reasonPhrase ?? 'تعذر الاتصال ببوابة صنعاء كاش');
    }
  }

  // ---------------------------------------------------------------------------
  // العمليات المالية وخدمات بوابة صنعاء كاش (SanaaCash API)
  // ---------------------------------------------------------------------------
  Future<Json> buyPackage({
    required String providerId,
    String? packageId,
    required String target,
    double amount = 0,
    Map<String, dynamic> options = const {},
  }) async {
    if (!_cloud) {
      return _loc.buyPackage(
        providerId: providerId,
        packageId: packageId,
        target: target,
        amount: amount,
        options: options,
      );
    }
    final r = await _rpc('buy_package_v2', {
      'p_provider': providerId,
      'p_package': packageId ?? '',
      'p_target': target,
      'p_amount': amount,
      'p_options': options,
    });
    notifyTableChanged('users');
    notifyTableChanged('transactions');
    if ('${r['status']}' != 'pending') return r;

    // عملية حقيقية: الخصم تم، والآن تُرسل للبوابة عبر Edge Function وتُحسم نتيجتها.
    try {
      final d = await _invokeDispatch(
          {'action': 'dispatch', 'txn_id': r['txn_id']});
      notifyTableChanged('users');
      notifyTableChanged('transactions');
      notifyTableChanged('sanaacash_transactions');
      final st = '${d['status'] ?? 'pending'}';
      final msg = '${d['message'] ?? ''}';
      if (st == 'failed') {
        throw AppException(msg.isEmpty
            ? 'فشل التسديد من المزود وتم استرجاع المبلغ لرصيدك'
            : 'فشل التسديد وتم استرجاع المبلغ لرصيدك: $msg');
      }
      return {
        ...r,
        'status': st,
        'message': msg,
        if (d['trans_id'] != null) 'trans_id': d['trans_id'],
        if (d['ref'] != null) 'ref': d['ref'],
        if (d['raw'] != null) 'raw': d['raw'],
      };
    } on AppException {
      notifyTableChanged('users');
      notifyTableChanged('transactions');
      rethrow;
    } catch (_) {
      // تعذّر تأكيد الاستجابة: العملية تبقى معلّقة وتُتابع عبر Webhook أو info?action=status
      return {
        ...r,
        'status': 'pending',
        'message':
            'العملية قيد المعالجة لدى المزود، وسيتم تحديثها أو إرجاع المبلغ تلقائياً',
      };
    }
  }

  /// استعلام فوري (يمن موبايل رصيد/باقات/سلفة، يمن 4G، يمن نت/الثابت، عدن نت)
  Future<Json> queryTelecom({
    required String queryType,
    required String mobile,
    String num = '',
    String gatewayProfile = '',
  }) async {
    final d = await _invokeDispatch({
      'action': 'query',
      'query_type': queryType,
      'mobile': mobile.trim(),
      if (num.trim().isNotEmpty) 'num': num.trim(),
      if (gatewayProfile.trim().isNotEmpty)
        'gateway_profile': gatewayProfile.trim(),
    });
    final code = '${d['resultCode'] ?? ''}';
    if (code.isNotEmpty && code != '0') {
      final desc = '${d['resultDesc'] ?? d['message'] ?? 'تعذر تنفيذ الاستعلام'}';
      throw AppException('($code) $desc');
    }
    return d;
  }

  /// جلب شبكات الواي فاي المباشرة من صنعاء كاش (action=getnets)
  Future<List<Json>> sanaaWifiNetworks({String gatewayProfile = ''}) async {
    final d = await _invokeDispatch({
      'action': 'wifi_getnets',
      if (gatewayProfile.isNotEmpty) 'gateway_profile': gatewayProfile,
    });
    final code = '${d['resultCode'] ?? ''}';
    if (code != '0') {
      throw AppException(
          '${d['resultDesc'] ?? d['message'] ?? 'تعذر جلب شبكات الواي فاي'}');
    }
    final list = d['networks'];
    if (list is! List) return [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// جلب فئات شبكة واي فاي من صنعاء كاش (action=getunits)
  Future<List<Json>> sanaaWifiUnits(String networkId,
      {String gatewayProfile = ''}) async {
    final d = await _invokeDispatch({
      'action': 'wifi_getunits',
      'network_id': networkId,
      if (gatewayProfile.isNotEmpty) 'gateway_profile': gatewayProfile,
    });
    final code = '${d['resultCode'] ?? ''}';
    if (code != '0') {
      throw AppException(
          '${d['resultDesc'] ?? d['message'] ?? 'تعذر جلب فئات الشبكة'}');
    }
    final list = d['units'];
    if (list is! List) return [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// شراء كرت واي فاي فوري من بوابة صنعاء كاش (action=bill)
  Future<Json> buySanaaWifiCard({
    required String networkId,
    required String networkName,
    required String unitId,
    required String unitName,
    required double price,
    required String mobile,
  }) async {
    if (!_cloud) {
      throw AppException('شراء كروت صنعاء كاش يتطلب الاتصال بالسحابة');
    }
    final r = await _rpc('init_sanaacash_wifi_bill', {
      'p_net_id': networkId,
      'p_net_name': networkName,
      'p_unit_id': unitId,
      'p_unit_name': unitName,
      'p_price': price,
      'p_mobile': mobile.trim(),
    });
    try {
      final d = await _invokeDispatch(
          {'action': 'dispatch', 'txn_id': r['txn_id']});
      final st = '${d['status'] ?? 'pending'}';
      final msg = '${d['message'] ?? ''}';
      if (st == 'failed') {
        throw AppException(msg.isEmpty
            ? 'فشل شراء الكرت وتم استرجاع المبلغ لحسابك'
            : 'فشل شراء الكرت وتم استرجاع المبلغ: $msg');
      }
      final raw = d['raw'] is Map
          ? Map<String, dynamic>.from(d['raw'] as Map)
          : <String, dynamic>{};
      return {
        ...r,
        'status': st,
        'message': msg,
        'trans_id': d['trans_id'] ?? r['trans_id'],
        'card_number': d['card_number'] ?? raw['card_number'] ?? '',
        'card_password': d['card_password'] ?? raw['card_password'] ?? '',
        'raw_msg': raw['msg'] ?? '',
      };
    } on AppException {
      rethrow;
    } catch (_) {
      return {
        ...r,
        'status': 'pending',
        'message': 'الطلب قيد المعالجة لدى المزود، راجع سجل العمليات بعد لحظات',
      };
    }
  }

  /// الشحن الفوري للألعاب والبطاقات الرقمية عبر بوابة صنعاء كاش (gameswcards)
  Future<Json> buyGameOrCard({
    required Product product,
    required Offer offer,
    required String target,
    String playerName = '',
    String zoneId = '',
    String email = '',
    String mobile = '',
    String note = '',
  }) async {
    if (!_cloud) {
      throw AppException('الشحن الفوري يتطلب الاتصال بـ Supabase Cloud');
    }
    final r = await _rpc('init_sanaacash_game_order', {
      'p_product_id': product.id,
      'p_offer_id': offer.id,
      'p_target': target.trim(),
      'p_extra': {
        'playername': playerName.trim(),
        'zoneid': zoneId.trim(),
        'email': email.trim(),
        'mobile': mobile.trim(),
        'note': note.trim(),
      },
    });
    try {
      final d = await _invokeDispatch(
          {'action': 'dispatch', 'txn_id': r['txn_id']});
      final st = '${d['status'] ?? 'pending'}';
      final msg = '${d['message'] ?? ''}';
      if (st == 'failed') {
        throw AppException(msg.isEmpty
            ? 'فشل تنفيذ الشحن وتم استرجاع المبلغ لمحفظتك'
            : 'فشل تنفيذ الشحن وتم استرجاع المبلغ: $msg');
      }
      return {
        ...r,
        'status': st,
        'message': msg,
        if (d['trans_id'] != null) 'trans_id': d['trans_id'],
      };
    } on AppException {
      rethrow;
    } catch (_) {
      return {
        ...r,
        'status': 'pending',
        'message': 'طلب الشحن قيد المعالجة لدى المزود وسيتم تحديثه تلقائياً',
      };
    }
  }

  /// فحص حالة عملية واحدة من صنعاء كاش (info?action=status)
  Future<Json> checkSanaaOrderStatus({String? transId, String? txnId}) =>
      _invokeDispatch({
        'action': 'check_status',
        if (transId != null && transId.isNotEmpty) 'trans_id': transId,
        if (txnId != null && txnId.isNotEmpty) 'txn_id': txnId,
      });

  /// مزامنة جميع العمليات المعلّقة من صنعاء كاش (للإدارة)
  Future<Json> syncPendingSanaaOrders() =>
      _invokeDispatch({'action': 'sync_pending'});

  /// فحص رصيد الوكيل في صنعاء كاش (info?action=balance) للجنوب ('default') أو الشمال ('north')
  Future<Json> getSanaaAgentBalance({String gateway = 'default'}) =>
      _invokeDispatch({
        'action': 'agent_balance',
        'gateway_profile': gateway == 'north' ? 'north' : 'default',
      });

  Future<Json> getSanaaConfig({String gateway = 'default'}) async {
    final g = gateway == 'north' ? 'north' : 'default';
    if (!_cloud) {
      return {
        'id': g,
        'gateway_region': g == 'north' ? 'north' : 'south',
        'label': g == 'north'
            ? 'بوابة الشمال (صنعاء - ريال قديم)'
            : 'بوابة الجنوب (عدن - ريال جديد)',
        'base_url': 'https://sanaacash.yrbso.net/api/yr/',
        'server_ip': '185.11.8.122',
        'userid': g == 'north' ? '715332877' : '30628',
        'username': g == 'north' ? '715332877' : '733957912',
        'live_mode': true,
        'has_password': true,
      };
    }
    return _rpc('admin_get_sanaacash_profile', {'p_gateway': g});
  }

  Future<void> saveSanaaConfig({
    required String baseUrl,
    required String serverIp,
    required String userid,
    required String username,
    String password = '',
    required bool liveMode,
    String gateway = 'default',
  }) async {
    if (!_cloud) {
      throw AppException('حفظ إعدادات صنعاء كاش يتطلب ربط Supabase Cloud');
    }
    await _rpc('admin_set_sanaacash_profile', {
      'p_base_url': baseUrl,
      'p_server_ip': serverIp,
      'p_userid': userid,
      'p_username': username,
      'p_password': password,
      'p_live_mode': liveMode,
      'p_gateway': gateway == 'north' ? 'north' : 'default',
    });
    notifyTableChanged('admin_audit_logs');
  }

  // ---- إعدادات الربط مع الشركات (للمدير) ----
  Future<Json> getGateway(String providerId) async {
    if (!_cloud) return {'mode': 'sandbox'};
    return _rpc('admin_get_gateway', {'p_provider': providerId});
  }

  Future<void> saveGateway(
    String providerId, {
    required String mode,
    required String apiUrl,
    required String method,
    Map<String, dynamic>? headers,
    required String bodyTemplate,
    required String successPath,
    required String successValue,
    required String refPath,
    required String messagePath,
    required int timeout,
  }) async {
    if (!_cloud) {
      throw AppException('الربط الحقيقي يتطلب ربط التطبيق بـ Supabase أولاً');
    }
    await _rpc('admin_set_gateway', {
      'p_provider': providerId,
      'p_mode': mode,
      'p_api_url': apiUrl,
      'p_http_method': method,
      'p_headers': headers,
      'p_body_template': bodyTemplate,
      'p_success_path': successPath,
      'p_success_value': successValue,
      'p_ref_path': refPath,
      'p_message_path': messagePath,
      'p_timeout': timeout,
    });
  }

  /// حسم يدوي لعملية معلّقة (نجاح = تأكيد، فشل = استرجاع الرصيد للعميل).
  Future<void> resolveTopup(String txnId, bool ok, [String note = '']) async {
    if (!_cloud) return;
    await _rpc('admin_resolve_topup',
        {'p_txn': txnId, 'p_ok': ok, 'p_note': note});
    notifyTableChanged('transactions');
    notifyTableChanged('users');
  }

  Future<Json> buyWifiCard(String networkId, String categoryId) async {
    if (!_cloud) return _loc.buyWifiCard(networkId, categoryId);
    final res = await _rpc(
        'buy_wifi_card', {'p_network': networkId, 'p_category': categoryId});
    notifyTableChanged('users');
    notifyTableChanged('transactions');
    return res;
  }

  Future<String> lookupAccount(int account) async {
    if (!_cloud) return _loc.lookupAccount(account);
    final r = await _rpc('lookup_account', {'p_account': account});
    return '${r['name']}';
  }

  Future<void> transfer(int toAccount, double amount, String note) async {
    if (!_cloud) return _loc.transfer(toAccount, amount, note);
    await _rpc('transfer_balance',
        {'p_to_account': toAccount, 'p_amount': amount, 'p_note': note});
    notifyTableChanged('users');
    notifyTableChanged('transactions');
  }

  // ---------------------------------------------------------------------------
  // التغذية اليدوية الموثّقة بالإيصال وقنوات الإيداع الديناميكية
  // ---------------------------------------------------------------------------
  Stream<List<DepositMethodSetting>> depositMethodSettingsStream(
          {bool onlyActive = false}) =>
      _stream('deposit_method_settings', DepositMethodSetting.fromMap,
          where: onlyActive ? (e) => e.active : null,
          sort: (a, b) => a.sortOrder.compareTo(b.sortOrder));

  Stream<List<DepositBank>> depositBanksStream({bool onlyActive = false}) =>
      _stream('deposit_banks', DepositBank.fromMap,
          where: onlyActive ? (e) => e.active : null,
          sort: (a, b) => a.sortOrder.compareTo(b.sortOrder));

  Stream<List<DepositBankAccount>> depositBankAccountsStream(
          {String? bankId, bool onlyActive = false}) =>
      _stream('deposit_bank_accounts', DepositBankAccount.fromMap,
          where: (e) =>
              (!onlyActive || e.active) &&
              (bankId == null || e.bankId == bankId),
          sort: (a, b) => a.sortOrder.compareTo(b.sortOrder));

  Stream<List<ExchangeCompany>> exchangeCompaniesStream(
          {bool onlyActive = false}) =>
      _stream('exchange_companies', ExchangeCompany.fromMap,
          where: onlyActive ? (e) => e.active : null,
          sort: (a, b) => a.sortOrder.compareTo(b.sortOrder));

  Stream<List<TransferReceiver>> transferReceiversStream(
          {bool onlyActive = false}) =>
      _stream('transfer_receivers', TransferReceiver.fromMap,
          where: onlyActive ? (e) => e.active : null,
          sort: (a, b) => a.sortOrder.compareTo(b.sortOrder));

  Future<String> uploadDepositReceipt(Uint8List bytes, String ext) async {
    final safeExt = ext.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final finalExt = safeExt.isEmpty ? 'jpg' : safeExt;
    if (!_cloud) {
      return 'data:image/$finalExt;base64,${base64Encode(bytes)}';
    }
    final path =
        '$uid/receipt_${DateTime.now().millisecondsSinceEpoch}.$finalExt';
    final mime = switch (finalExt) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      _ => 'image/jpeg',
    };
    await c.storage.from('receipts').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mime, upsert: false),
        );
    return path;
  }

  Future<String?> receiptUrl(String path) async {
    if (path.isEmpty) return null;
    if (!_cloud || path.startsWith('data:') || path.startsWith('http')) {
      return path;
    }
    try {
      return await c.storage.from('receipts').createSignedUrl(path, 600);
    } catch (_) {
      return null;
    }
  }

  Future<Json> submitDepositRequest({
    required String methodType, // 'transfer' | 'bank_deposit'
    required double amount,
    String currency = 'YER',
    required String reference,
    String senderName = '',
    String senderPhone = '',
    String? bankId,
    String? bankAccountId,
    String? exchangeCompanyId,
    String? receiverId,
    required String receiptPath,
    String note = '',
  }) async {
    if (amount <= 0) throw AppException('أدخل مبلغاً صحيحاً');
    if (reference.trim().isEmpty) {
      throw AppException('أدخل رقم الحوالة أو الإشعار المرجعي');
    }
    if (receiptPath.trim().isEmpty) {
      throw AppException('إرفاق صورة الإيصال إلزامي لإرسال الطلب');
    }
    if (!_cloud) {
      return _loc.submitManualDeposit(
        methodType: methodType,
        amount: amount,
        currency: currency,
        reference: reference.trim(),
        senderName: senderName.trim(),
        senderPhone: senderPhone.trim(),
        bankId: bankId,
        bankAccountId: bankAccountId,
        exchangeCompanyId: exchangeCompanyId,
        receiverId: receiverId,
        receiptPath: receiptPath.trim(),
        note: note.trim(),
      );
    }
    final res = await _rpc('submit_deposit_request', {
      'p_method_type': methodType,
      'p_amount': amount,
      'p_currency': currency,
      'p_reference': reference.trim(),
      'p_sender_name': senderName.trim(),
      'p_sender_phone': senderPhone.trim(),
      'p_bank_id': bankId,
      'p_bank_account_id': bankAccountId,
      'p_exchange_company_id': exchangeCompanyId,
      'p_receiver_id': receiverId,
      'p_receipt_path': receiptPath.trim(),
      'p_receipt_url': receiptPath.trim(),
      'p_note': note.trim(),
    });
    notifyTableChanged('deposit_requests');
    notifyTableChanged('notifications');
    return res;
  }

  Future<void> saveDepositMethodSetting(DepositMethodSetting m) async {
    if (!_cloud) {
      await _loc.upsertItem('deposit_method_settings', m.id, m.toMap());
      return;
    }
    await c.from('deposit_method_settings').upsert(m.toMap());
    notifyTableChanged('deposit_method_settings');
    notifyTableChanged('admin_audit_logs');
  }

  Future<void> saveDepositBank(DepositBank b, {bool isNew = false}) async {
    if (!_cloud) {
      final id = isNew && b.id.isEmpty
          ? 'bank_${DateTime.now().millisecondsSinceEpoch}'
          : b.id;
      await _loc.upsertItem('deposit_banks', id, {...b.toMap(), 'id': id});
      return;
    }
    if (isNew && b.id.isEmpty) {
      await c.from('deposit_banks').insert(b.toMap());
    } else {
      await c.from('deposit_banks').upsert({...b.toMap(), 'id': b.id});
    }
    notifyTableChanged('deposit_banks');
    notifyTableChanged('admin_audit_logs');
  }

  Future<void> saveDepositBankAccount(DepositBankAccount a,
      {bool isNew = false}) async {
    if (!_cloud) {
      final id = isNew && a.id.isEmpty
          ? 'acc_${DateTime.now().millisecondsSinceEpoch}'
          : a.id;
      await _loc.upsertItem(
          'deposit_bank_accounts', id, {...a.toMap(), 'id': id});
      return;
    }
    if (isNew && a.id.isEmpty) {
      await c.from('deposit_bank_accounts').insert(a.toMap());
    } else {
      await c.from('deposit_bank_accounts').upsert({...a.toMap(), 'id': a.id});
    }
    notifyTableChanged('deposit_bank_accounts');
    notifyTableChanged('admin_audit_logs');
  }

  Future<void> saveExchangeCompany(ExchangeCompany ex,
      {bool isNew = false}) async {
    if (!_cloud) {
      final id = isNew && ex.id.isEmpty
          ? 'exc_${DateTime.now().millisecondsSinceEpoch}'
          : ex.id;
      await _loc.upsertItem('exchange_companies', id, {...ex.toMap(), 'id': id});
      return;
    }
    if (isNew && ex.id.isEmpty) {
      await c.from('exchange_companies').insert(ex.toMap());
    } else {
      await c.from('exchange_companies').upsert({...ex.toMap(), 'id': ex.id});
    }
    notifyTableChanged('exchange_companies');
    notifyTableChanged('admin_audit_logs');
  }

  Future<void> saveTransferReceiver(TransferReceiver rv,
      {bool isNew = false}) async {
    if (!_cloud) {
      final id = isNew && rv.id.isEmpty
          ? 'rcv_${DateTime.now().millisecondsSinceEpoch}'
          : rv.id;
      await _loc.upsertItem('transfer_receivers', id, {...rv.toMap(), 'id': id});
      return;
    }
    if (isNew && rv.id.isEmpty) {
      await c.from('transfer_receivers').insert(rv.toMap());
    } else {
      await c.from('transfer_receivers').upsert({...rv.toMap(), 'id': rv.id});
    }
    notifyTableChanged('transfer_receivers');
    notifyTableChanged('admin_audit_logs');
  }

  Future<void> submitDeposit({
    required AppUser user,
    required PaymentMethod method,
    required double amount,
    required String reference,
    required String senderName,
  }) async {
    throw AppException(
        'تم إيقاف نموذج الإيداع القديم، يرجى استخدام التغذية اليدوية (حوالة مالية أو إيداع بنكي) مع إرفاق صورة الإيصال');
  }

  Future<Json> submitAutoDeposit({
    required AppUser user,
    required PaymentMethod method,
    required double amount,
    required String customerId,
    required String code,
  }) async {
    throw AppException(
        'تم إيقاف التغذية التلقائية نهائياً، يرجى استخدام التغذية اليدوية (حوالة مالية أو إيداع بنكي) مع إرفاق صورة الإيصال');
  }

  // ---- إعدادات بوابة التغذية التلقائية (الكريمي والمحافظ - للمدير) ----
  Future<Json> getDepositGateway(String methodId) async {
    if (!_cloud) {
      return {
        'mode': 'manual',
        'gateway_type': 'kuraimi',
        'currency_zone': 'YER',
        'success_path': 'Code',
        'success_value': '1',
        'ref_path': 'Data.TransactionID',
        'message_path': 'Message',
        'timeout_sec': 25,
      };
    }
    return _rpc('admin_get_deposit_gateway', {'p_method': methodId});
  }

  Future<void> saveDepositGateway(
    String methodId, {
    required String mode,
    required String gatewayType,
    required String apiUrl,
    required String merchantUser,
    String? merchantPass,
    required String currencyZone,
    Map<String, dynamic>? headers,
    required String bodyTemplate,
    required String successPath,
    required String successValue,
    required String refPath,
    required String messagePath,
    required int timeout,
  }) async {
    if (!_cloud) {
      throw AppException(
          'ربط بوابات البنوك والمحافظ يتطلب ربط التطبيق بـ Supabase Cloud أولاً');
    }
    await _rpc('admin_set_deposit_gateway', {
      'p_method': methodId,
      'p_mode': mode,
      'p_gateway_type': gatewayType,
      'p_api_url': apiUrl,
      'p_merchant_user': merchantUser,
      'p_merchant_pass': merchantPass ?? '',
      'p_currency_zone': currencyZone,
      'p_headers': headers,
      'p_body_template': bodyTemplate,
      'p_success_path': successPath,
      'p_success_value': successValue,
      'p_ref_path': refPath,
      'p_message_path': messagePath,
      'p_timeout': timeout,
    });
  }

  Future<void> submitServiceRequest({
    required AppUser user,
    required Product product,
    required String target,
    required String quantity,
    String note = '',
  }) async {
    if (!_cloud) {
      return _loc.submitServiceRequest(
        user: user,
        product: product,
        target: target,
        quantity: quantity,
        note: note,
      );
    }
    await c.from('service_requests').insert({
      'user_id': user.id,
      'user_name': user.name,
      'user_phone': user.phone,
      'account_number': user.accountNumber,
      'kind': product.kind,
      'product_id': product.id,
      'product_name': product.name,
      'target': target,
      'quantity': quantity,
      'note': note,
    });
  }

  // ---------------------------------------------------------------------------
  // الإدارة
  // ---------------------------------------------------------------------------
  Future<void> approveDeposit(String id, {double? amount}) async {
    if (!_cloud) {
      await _loc.approveDeposit(id, amount: amount);
      return;
    }
    await _rpc('approve_deposit', {'p_id': id, 'p_amount': amount});
    notifyTableChanged('deposit_requests');
    notifyTableChanged('users');
    notifyTableChanged('transactions');
    notifyTableChanged('notifications');
    notifyTableChanged('admin_audit_logs');
  }

  Future<void> rejectDeposit(String id, String note) async {
    if (!_cloud) {
      await _loc.rejectDeposit(id, note);
      return;
    }
    await _rpc('reject_deposit', {'p_id': id, 'p_note': note});
    notifyTableChanged('deposit_requests');
    notifyTableChanged('notifications');
    notifyTableChanged('admin_audit_logs');
  }

  Future<void> setRequestStatus(String id, String status, String note) async {
    if (!_cloud) {
      await _loc.setRequestStatus(id, status, note);
      return;
    }
    await c
        .from('service_requests')
        .update({'status': status, 'admin_note': note}).eq('id', id);
    notifyTableChanged('service_requests');
  }

  Future<void> adjustBalance(
      String userId, double amount, bool credit, String note) async {
    if (!_cloud) {
      await _loc.adjustBalance(userId, amount, credit, note);
      return;
    }
    await _rpc('admin_adjust', {
      'p_user': userId,
      'p_amount': amount,
      'p_credit': credit,
      'p_note': note
    });
    notifyTableChanged('users');
    notifyTableChanged('transactions');
  }

  Future<void> updateUser(
    AppUser u, {
    String? role,
    String? status,
    double? commission,
    Map<String, bool>? permissions,
    Map<String, bool>? adminPerms,
    String reason = '',
    String? name,
    String? address,
    String? activity,
  }) async {
    if (!_cloud) {
      await _loc.updateUser(
        u,
        role: role,
        status: status,
        commission: commission,
        permissions: permissions,
        adminPerms: adminPerms,
        reason: reason,
        name: name,
        address: address,
        activity: activity,
      );
      return;
    }
    await _rpc('admin_update_user', {
      'p_user': u.id,
      'p_role': role ?? u.role,
      'p_status': status ?? u.status,
      'p_commission': commission ?? u.commissionRate,
      'p_permissions': permissions ?? u.permissions,
      'p_admin_perms': adminPerms ?? u.adminPerms,
      'p_reason': reason,
      'p_name': name,
      'p_address': address,
      'p_activity': activity,
    });
    notifyTableChanged('users');
  }

  Future<String?> docUrl(String path) async {
    if (path.isEmpty) return null;
    if (!_cloud) return path;
    return c.storage.from('docs').createSignedUrl(path, 600);
  }

  Future<void> sendNotification(String title, String body,
      {String target = 'all'}) async {
    if (!_cloud) {
      return _loc.upsertItem('notifications', 'n_${DateTime.now().millisecondsSinceEpoch}', {
        'id': 'n_${DateTime.now().millisecondsSinceEpoch}',
        'title': title,
        'body': body,
        'target': target,
        'createdAt': DateTime.now().toIso8601String(),
      });
    }
    await c
        .from('notifications')
        .insert({'title': title, 'body': body, 'target': target});
  }

  Future<void> deleteNotification(String id) => _cloud
      ? c.from('notifications').delete().eq('id', id)
      : _loc.deleteItem('notifications', id);

  Future<void> saveSettings(AppSettings s) async {
    if (!_cloud) {
      await _loc.saveSettings(s);
      return;
    }
    await c.from('app_settings').upsert({'id': 'app', 'data': s.toMap()});
    notifyTableChanged('app_settings');
  }

  // الكتالوج
  Future<void> saveProvider(TelecomProvider p, {bool isNew = false}) async {
    if (!_cloud) return _loc.upsertItem('providers', p.id, p.toMap());
    final data = {
      'name': p.name,
      'short_name': p.shortName,
      'color': p.color,
      'prefixes': p.prefixes,
      'allow_custom_amount': p.allowCustomAmount,
      'min_amount': p.minAmount,
      'active': p.active,
      'sort_order': p.order,
    };
    if (isNew) {
      await c.from('providers').insert(data);
    } else {
      await c.from('providers').update(data).eq('id', p.id);
    }
  }

  Future<void> deleteProvider(String id) => _cloud
      ? c.from('providers').delete().eq('id', id)
      : _loc.deleteItem('providers', id);

  Future<void> savePackage(Package p, {bool isNew = false}) async {
    if (!_cloud) return _loc.upsertItem('packages', p.id, p.toMap());
    final data = {
      'provider_id': p.providerId,
      'name': p.name,
      'description': p.description,
      'price': p.price,
      'active': p.active,
      'operator_code': p.operatorCode,
      'cost_price': p.costPrice,
      'south_price': p.southPrice,
      'category': p.category,
      'package_kind': p.packageKind,
      'line_type': p.lineType,
      'sim_type': p.simType,
      'region_target': p.regionTarget,
      'data_info': p.dataInfo,
      'calls_info': p.callsInfo,
      'sms_info': p.smsInfo,
      'validity_info': p.validityInfo,
      'ussd_code': p.ussdCode,
      'bank_fee_rate': p.bankFeeRate,
    };
    if (isNew) {
      await c.from('packages').insert(data);
    } else {
      await c.from('packages').update(data).eq('id', p.id);
    }
  }

  // ---------------------------------------------------------------------------
  // العملات وأسعار الصرف والمحاسبة والإقفال وكلمات المرور
  // ---------------------------------------------------------------------------
  Stream<List<ExchangeRate>> exchangeRatesStream() => _cloud
      ? _stream('exchange_rates', ExchangeRate.fromMap,
          sort: (a, b) => a.id.compareTo(b.id))
      : Stream.value([
          ExchangeRate(
              id: 'old_to_new_rate',
              regionName: 'system',
              currency: 'OLD_TO_NEW',
              buyRate: 2.96,
              sellRate: 2.96),
          ExchangeRate(
              id: 'south_gateway_ratio',
              regionName: 'south',
              currency: 'GATEWAY_RATIO',
              buyRate: 2.96,
              sellRate: 2.96),
          ExchangeRate(
              id: 'north_sar',
              regionName: 'north',
              currency: 'SAR',
              buyRate: 140,
              sellRate: 140),
          ExchangeRate(
              id: 'south_sar',
              regionName: 'south',
              currency: 'SAR',
              buyRate: 414.4,
              sellRate: 414.4),
        ]);

  Stream<List<ExchangeRateLog>> exchangeRateLogsStream({int limit = 100}) =>
      _cloud
          ? _stream('exchange_rate_logs', ExchangeRateLog.fromMap,
              limit: limit, sort: (a, b) => b.createdAt.compareTo(a.createdAt))
          : Stream.value(const []);

  Stream<List<AdminAuditLog>> adminAuditLogsStream({int limit = 150}) =>
      _cloud
          ? _stream('admin_audit_logs', AdminAuditLog.fromMap,
              limit: limit, sort: (a, b) => _byDateDesc(a.createdAt, b.createdAt))
          : Stream.value(const []);

  Future<void> setExchangeRate(ExchangeRate r, double buy, double sell,
      {String note = ''}) async {
    if (!_cloud) throw AppException('تعديل الصرف يتطلب الاتصال بالسحابة');
    await _rpc('admin_set_exchange_rate_logged', {
      'p_id': r.id,
      'p_region_name': r.regionName,
      'p_currency': r.currency,
      'p_buy': buy,
      'p_sell': sell,
      'p_note': note,
    });
    notifyTableChanged('exchange_rates');
    notifyTableChanged('exchange_rate_logs');
    notifyTableChanged('admin_audit_logs');
  }

  Future<void> setMyRegionCurrency(String region, String currency) async {
    if (!_cloud) return;
    await _rpc('set_my_region_currency',
        {'p_region': region, 'p_currency': currency});
    notifyTableChanged('users');
  }

  Future<void> adminSetUserRegion(
      String userId, String region, String currency) async {
    if (!_cloud) {
      await _loc.upsertItem(
          'users', userId, {'region': region, 'currency': currency});
      return;
    }
    await _rpc('admin_set_user_region', {
      'p_user': userId,
      'p_region': region,
      'p_currency': currency,
    });
    notifyTableChanged('users');
    notifyTableChanged('admin_audit_logs');
  }

  Future<void> adminSetDefaultRegion(String region) async {
    if (!_cloud) {
      final cur = _loc.settings;
      await _loc.saveSettings(cur.copyWith(defaultAccountRegion: region));
      return;
    }
    await _rpc('admin_set_default_region', {'p_region': region});
    notifyTableChanged('app_settings');
    notifyTableChanged('admin_audit_logs');
  }

  Future<Json> accountingSummary({
    required DateTime from,
    required DateTime to,
    String region = 'all',
    String currency = 'all',
  }) async {
    if (!_cloud) return {};
    return _rpc('accounting_summary', {
      'p_from': from.toUtc().toIso8601String(),
      'p_to': to.toUtc().toIso8601String(),
      'p_region': region,
      'p_currency': currency,
    });
  }

  /// المساعد الذكي لتطبيق اليوسفي نت (مع تحوّل تلقائي فوري للمحرك المحلي عند انقطاع الإنترنت)
  Future<Json> askAiAssistant(
    String question, {
    AiOfflineContext? offlineContext,
  }) async {
    if (!_cloud) return _loc.askAiAssistant(question);
    try {
      final res = await c.functions
          .invoke('ai-assistant', body: {'question': question.trim()})
          .timeout(const Duration(seconds: 12));
      if (res.data is Map) {
        final out = Map<String, dynamic>.from(res.data as Map);
        out['offline'] = false;
        return out;
      }
    } on FunctionException catch (e) {
      if (e.status == 403 || e.status == 401) {
        final d = e.details;
        if (d is Map && d['message'] != null) {
          throw AppException('${d['message']}');
        }
        throw AppException(e.reasonPhrase ?? 'غير مصرّح باستخدام المساعد');
      }
      // أي خطأ شبكة أو خادم: انتقل فوراً للمحرك المحلي المدرَّب بدون إنترنت
    } catch (_) {
      // انقطاع الإنترنت أو انتهاء المهلة: انتقل فوراً للمحرك المحلي المدرَّب
    }
    return AlYousifiAiEngine.answer(
      question,
      ctx: offlineContext ?? const AiOfflineContext(),
      isOfflineFallback: true,
    );
  }

  Future<void> addExpense({
    required String title,
    required String category,
    required double amount,
    String region = 'north',
    String currency = 'old_yer',
    String note = '',
  }) async {
    if (!_cloud) throw AppException('المصروفات تتطلب الاتصال بالسحابة');
    await c.rpc('admin_add_expense', params: {
      'p_title': title,
      'p_category': category,
      'p_amount': amount,
      'p_region': region,
      'p_currency': currency,
      'p_note': note,
    });
  }

  /// تغيير كلمة مرور أي مستخدم من لوحة الإدارة (Edge Function بصلاحية آمنة)
  Future<void> adminResetPassword(String userId, String newPassword) async {
    final d = await _invokeDispatch({
      'action': 'admin_reset_password',
      'user_id': userId,
      'new_password': newPassword,
    });
    if ('${d['status']}' != 'success') {
      throw AppException('${d['message'] ?? 'تعذر تغيير كلمة المرور'}');
    }
  }

  /// طلب استعادة كلمة المرور (من شاشة الدخول قبل تسجيل الدخول)
  Future<Json> requestPasswordReset(String phone,
      {String name = '', String note = ''}) async {
    if (!_cloud) return {};
    final r = await c.rpc('request_password_reset', params: {
      'p_phone': normalizePhone(phone),
      'p_name': name,
      'p_note': note,
    });
    return r is Map ? Map<String, dynamic>.from(r) : {};
  }

  /// آخر عملية لرقم معين (لنافذة تأكيد الطلب)
  Future<Txn?> lastTxnForTarget(String target) async {
    if (!_cloud || target.isEmpty) return null;
    final r = await c
        .from('transactions')
        .select()
        .eq('user_id', uid)
        .eq('target', target)
        .order('created_at', ascending: false)
        .limit(1);
    if ((r as List).isEmpty) return null;
    return Txn.fromMap(Map<String, dynamic>.from(r.first));
  }

  Stream<List<Package>> allPackagesStream(String providerId) =>
      packagesStream(providerId, onlyActive: false);

  Future<void> deletePackage(String id) => _cloud
      ? c.from('packages').delete().eq('id', id)
      : _loc.deleteItem('packages', id);

  Future<void> saveProduct(Product p, {bool isNew = false}) async {
    if (!_cloud) return _loc.upsertItem('products', p.id, p.toMap());
    final data = {
      'kind': p.kind,
      'name': p.name,
      'color': p.color,
      'id_label': p.idLabel,
      'service_code': p.serviceCode,
      'active': p.active,
      'sort_order': p.order,
    };
    if (isNew) {
      await c.from('products').insert(data);
    } else {
      await c.from('products').update(data).eq('id', p.id);
    }
  }

  Future<void> deleteProduct(String id) => _cloud
      ? c.from('products').delete().eq('id', id)
      : _loc.deleteItem('products', id);

  Future<void> saveOffer(Offer o, {bool isNew = false}) async {
    if (!_cloud) return _loc.upsertItem('offers', o.id, o.toMap());
    final data = {
      'product_id': o.productId,
      'title': o.title,
      'note': o.note,
      'price': o.price,
      'price_usd': o.priceUsd,
      'cost_price': o.costPrice,
      'operator_code': o.operatorCode,
      'active': o.active,
    };
    if (isNew) {
      await c.from('offers').insert(data);
    } else {
      await c.from('offers').update(data).eq('id', o.id);
    }
  }

  Future<void> deleteOffer(String id) => _cloud
      ? c.from('offers').delete().eq('id', id)
      : _loc.deleteItem('offers', id);

  Future<void> savePaymentMethod(PaymentMethod m, {bool isNew = false}) async {
    if (!_cloud) return _loc.upsertItem('payment_methods', m.id, m.toMap());
    final data = {
      'name': m.name,
      'description': m.description,
      'account': m.account,
      'color': m.color,
      'active': m.active,
      'auto_mode': m.autoMode,
      'sort_order': m.order,
    };
    if (isNew) {
      await c.from('payment_methods').insert(data);
    } else {
      await c.from('payment_methods').update(data).eq('id', m.id);
    }
  }

  Future<void> deletePaymentMethod(String id) => _cloud
      ? c.from('payment_methods').delete().eq('id', id)
      : _loc.deleteItem('payment_methods', id);

  Future<void> saveNetwork(WifiNetwork n, {bool isNew = false}) async {
    if (!_cloud) return _loc.saveNetwork(n, isNew: isNew);
    final data = {
      'name': n.name,
      'location': n.location,
      'phone': n.phone,
      'owner_id': n.ownerId,
      'owner_name': n.ownerName,
      'owner_account': n.ownerAccount,
      'active': n.active,
      'categories': n.categories.map((e) => e.toMap()).toList(),
    };
    if (isNew) {
      await c.from('wifi_networks').insert(data);
    } else {
      await c.from('wifi_networks').update(data).eq('id', n.id);
    }
  }

  Future<void> deleteNetwork(String id) => _cloud
      ? c.from('wifi_networks').delete().eq('id', id)
      : _loc.deleteItem('wifi_networks', id);

  Future<AppUser?> findUserByAccount(int account) async {
    if (!_cloud) {
      for (final u in _loc.getAll('users', AppUser.fromMap)) {
        if (u.accountNumber == account) return u;
      }
      return null;
    }
    final r = await c.from('users').select().eq('account_number', account);
    if ((r as List).isEmpty) return null;
    return AppUser.fromMap(Map<String, dynamic>.from(r.first));
  }

  Future<int> addWifiCards(
      String networkId, String categoryId, List<String> codes) async {
    if (!_cloud) return _loc.addWifiCards(networkId, categoryId, codes);
    final r = await c.rpc('add_wifi_cards', params: {
      'p_network': networkId,
      'p_category': categoryId,
      'p_codes': codes,
    });
    return toI(r);
  }

  Future<void> deleteCard(String id) => _cloud
      ? c.from('wifi_cards').delete().eq('id', id)
      : _loc.deleteItem('wifi_cards', id);

  // الدعم الفني
  Future<void> sendChat({
    required String threadUid,
    required String threadName,
    required String text,
    required bool fromAdmin,
    required String senderName,
  }) async {
    if (!_cloud) {
      final msgId = 'cm_${DateTime.now().millisecondsSinceEpoch}';
      await _loc.upsertItem('chat_messages', msgId, {
        'id': msgId,
        'user_id': threadUid,
        'text': text,
        'from_admin': fromAdmin,
        'sender_name': senderName,
        'created_at': DateTime.now().toIso8601String(),
      });
      await _loc.upsertItem('chats', threadUid, {
        'user_id': threadUid,
        'user_name': threadName,
        'last_message': text,
        'updated_at': DateTime.now().toIso8601String(),
        'unread_admin': !fromAdmin,
        'unread_user': fromAdmin,
      });
      return;
    }
    await c.from('chat_messages').insert({
      'user_id': threadUid,
      'text': text,
      'from_admin': fromAdmin,
      'sender_name': senderName,
    });
    await c.from('chats').upsert({
      'user_id': threadUid,
      'user_name': threadName,
      'last_message': text,
      'updated_at': DateTime.now().toIso8601String(),
      'unread_admin': !fromAdmin,
      'unread_user': fromAdmin,
    });
  }

  Future<void> markChatRead(String userId, {required bool admin}) async {
    if (!_cloud) return;
    await c
        .from('chats')
        .update({admin ? 'unread_admin' : 'unread_user': false})
        .eq('user_id', userId);
  }

  // الدفتر المحاسبي
  Future<void> addLedgerAccount({
    required String name,
    required String phone,
    required String category,
  }) async {
    if (!_cloud) {
      final id = 'la_${DateTime.now().millisecondsSinceEpoch}';
      return _loc.upsertItem('ledger_accounts', id, {
        'id': id,
        'user_id': uid,
        'name': name,
        'phone': phone,
        'category': category.isEmpty ? 'عام' : category,
        'balance': 0.0,
        'updated_at': DateTime.now().toIso8601String(),
      });
    }
    await c.from('ledger_accounts').insert({
      'user_id': uid,
      'name': name,
      'phone': phone,
      'category': category.isEmpty ? 'عام' : category,
    });
  }

  Future<void> addLedgerEntry(String accountId,
          {required bool isCredit,
          required double amount,
          required String note}) =>
      _cloud
          ? _rpc('ledger_add', {
              'p_account': accountId,
              'p_credit': isCredit,
              'p_amount': amount,
              'p_note': note
            })
          : _loc.addLedgerEntry(accountId,
              isCredit: isCredit, amount: amount, note: note);

  Future<void> deleteLedgerAccount(String id) => _cloud
      ? c.from('ledger_accounts').delete().eq('id', id)
      : _loc.deleteItem('ledger_accounts', id);

  Future<String> uploadDoc(SupabaseClient client, String userId,
      Uint8List bytes, String ext) async {
    final path = '$userId/doc_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await client.storage.from('docs').uploadBinary(path, bytes,
        fileOptions: FileOptions(
            contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
            upsert: true));
    return path;
  }
}

/// طلب شحن برنامج/لعبة
class ServiceRequest {
  final String id;
  final String userId;
  final String userName;
  final String userPhone;
  final int accountNumber;
  final String kind;
  final String productName;
  final String target;
  final String quantity;
  final String note;
  final String status;
  final String adminNote;
  final DateTime? createdAt;

  ServiceRequest({
    required this.id,
    required this.userId,
    required this.userName,
    required this.userPhone,
    required this.accountNumber,
    required this.kind,
    required this.productName,
    required this.target,
    required this.quantity,
    required this.note,
    required this.status,
    required this.adminNote,
    required this.createdAt,
  });

  factory ServiceRequest.fromMap(Json m) => ServiceRequest(
        id: '${m['id'] ?? ''}',
        userId: '${m['user_id'] ?? ''}',
        userName: '${m['user_name'] ?? ''}',
        userPhone: '${m['user_phone'] ?? ''}',
        accountNumber: toI(m['account_number']),
        kind: '${m['kind'] ?? 'app'}',
        productName: '${m['product_name'] ?? ''}',
        target: '${m['target'] ?? ''}',
        quantity: '${m['quantity'] ?? ''}',
        note: '${m['note'] ?? ''}',
        status: '${m['status'] ?? 'pending'}',
        adminNote: '${m['admin_note'] ?? ''}',
        createdAt: parseDate(m['created_at']),
      );
}
