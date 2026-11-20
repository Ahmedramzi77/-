import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/pricing.dart';
import '../core/utils.dart';
import '../models/models.dart';
import 'ai_engine.dart';

/// محرك قاعدة بيانات محلي متكامل (يعمل تلقائياً قبل ربط رابط Supabase السحابي،
/// ويحفظ كافة البيانات محلياً مع دعم التحديث الفوري عبر Streams).
class LocalStore {
  LocalStore._();
  static final instance = LocalStore._();

  static const _storageKey = '__alyousifi_local_db_v3';
  static const _sessionKey = '__alyousifi_local_uid_v3';

  final _ctrl = StreamController<int>.broadcast();
  bool _loaded = false;
  int _seq = 0;
  String? currentUid;

  Map<String, dynamic> _db = {};

  Future<void> ensureInitialized() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    currentUid = prefs.getString(_sessionKey);
    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        _db = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {
        _db = {};
      }
    }
    if ((_db['users'] as List?)?.isEmpty ?? true) {
      _seed();
      await _save();
    }
    _loaded = true;
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(_db));
    if (!_ctrl.isClosed) _ctrl.add(++_seq);
  }

  Stream<T> watch<T>(T Function() eval) async* {
    await ensureInitialized();
    yield eval();
    await for (final _ in _ctrl.stream) {
      yield eval();
    }
  }

  List<Json> _list(String key) {
    final l = _db[key] as List?;
    if (l == null) return [];
    return l.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  void _setList(String key, List<Json> items) {
    _db[key] = items;
  }

  String _id(String prefix) {
    _seq++;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_seq';
  }

  int _nextAccNo() {
    final users = _list('users');
    var maxAcc = 70836;
    for (final u in users) {
      final a = toI(u['accountNumber'] ?? u['account_number']);
      if (a > maxAcc) maxAcc = a;
    }
    return maxAcc + 1;
  }

  int _nextNetNo() {
    final nets = _list('wifi_networks');
    var maxNo = 1350;
    for (final n in nets) {
      final no = toI(n['number']);
      if (no > maxNo) maxNo = no;
    }
    return maxNo + 1;
  }

  void _seed() {
    final now = DateTime.now().toIso8601String();
    const adminId = 'admin_715332877';
    final adminPerms = {for (final k in AdminPerms.labels.keys) k: true};
    final allPerms = {for (final k in Perms.labels.keys) k: true};

    _db['users'] = [
      {
        'id': adminId,
        'name': 'احمد رمزي رشاد احمد طربوش',
        'username': '715332877',
        'passwordHash': 'ahmed220033',
        'phone': '715332877',
        'address': 'تعز الواسط بني يوسف',
        'activity': 'تجاره',
        'docType': 'بطاقة شخصية',
        'docNumber': '0101001122',
        'docImage': '',
        'role': Roles.admin,
        'status': UserStatus.active,
        'rejectionReason': '',
        'parentId': null,
        'parentName': null,
        'accountNumber': 70836,
        'balance': 355.0,
        'savings': 0.0,
        'commissionRate': 0.0,
        'permissions': allPerms,
        'adminPerms': adminPerms,
        'createdAt': now,
      },
      {
        'id': 'u_branch_1',
        'name': 'عزالاسلام محمد محمد محمد عبدالله',
        'username': '735274609',
        'passwordHash': '123456',
        'phone': '735274609',
        'address': 'تعز',
        'activity': 'نقطة بيع',
        'docType': 'بطاقة شخصية',
        'docNumber': '10203040',
        'docImage': '',
        'role': Roles.pos,
        'status': UserStatus.active,
        'rejectionReason': '',
        'parentId': adminId,
        'parentName': 'احمد رمزي رشاد احمد طربوش',
        'accountNumber': 70837,
        'balance': 0.0,
        'savings': 0.0,
        'commissionRate': 1.0,
        'permissions': Perms.defaultsFor(Roles.pos),
        'adminPerms': <String, bool>{},
        'createdAt': now,
      },
      {
        'id': 'u_branch_2',
        'name': 'زائد سلطان رشاد احمد طربوش',
        'username': '734771603',
        'passwordHash': '123456',
        'phone': '734771603',
        'address': 'تعز بني يوسف',
        'activity': 'شبكة واي فاي ونقطة بيع',
        'docType': 'بطاقة شخصية',
        'docNumber': '20304050',
        'docImage': '',
        'role': Roles.wifiOwner,
        'status': UserStatus.active,
        'rejectionReason': '',
        'parentId': adminId,
        'parentName': 'احمد رمزي رشاد احمد طربوش',
        'accountNumber': 70838,
        'balance': 31.0,
        'savings': 0.0,
        'commissionRate': 1.0,
        'permissions': Perms.defaultsFor(Roles.wifiOwner),
        'adminPerms': <String, bool>{},
        'createdAt': now,
      },
      {
        'id': 'u_branch_3',
        'name': 'جهان عبدالوارث أحمد طربوش',
        'username': '739728739',
        'passwordHash': '123456',
        'phone': '739728739',
        'address': 'تعز',
        'activity': 'نقطة بيع',
        'docType': 'بطاقة شخصية',
        'docNumber': '30405060',
        'docImage': '',
        'role': Roles.pos,
        'status': UserStatus.active,
        'rejectionReason': '',
        'parentId': adminId,
        'parentName': 'احمد رمزي رشاد احمد طربوش',
        'accountNumber': 70839,
        'balance': 0.0,
        'savings': 0.0,
        'commissionRate': 1.0,
        'permissions': Perms.defaultsFor(Roles.pos),
        'adminPerms': <String, bool>{},
        'createdAt': now,
      },
    ];

    _db['providers'] = [
      {
        'id': 'yemen_mobile',
        'name': 'يمن موبايل',
        'shortName': 'يمن موبايل',
        'color': 0xFFC2185B,
        'prefixes': ['77', '78'],
        'allowCustomAmount': true,
        'minAmount': 100.0,
        'active': true,
        'order': 1,
      },
      {
        'id': 'you',
        'name': 'YOU',
        'shortName': 'YOU',
        'color': 0xFFFBC02D,
        'prefixes': ['73'],
        'allowCustomAmount': true,
        'minAmount': 100.0,
        'active': true,
        'order': 2,
      },
      {
        'id': 'sabafon',
        'name': 'سبأفون',
        'shortName': 'سبأفون',
        'color': 0xFF0D47A1,
        'prefixes': ['71'],
        'allowCustomAmount': true,
        'minAmount': 100.0,
        'active': true,
        'order': 3,
      },
      {
        'id': 'y',
        'name': 'واي',
        'shortName': 'واي',
        'color': 0xFF6A1B9A,
        'prefixes': ['70'],
        'allowCustomAmount': true,
        'minAmount': 100.0,
        'active': true,
        'order': 4,
      },
      {
        'id': 'landline',
        'name': 'الهاتف الثابت',
        'shortName': 'هاتف',
        'color': 0xFFEF6C00,
        'prefixes': ['01', '02', '03', '04', '05', '06', '07'],
        'allowCustomAmount': true,
        'minAmount': 100.0,
        'active': true,
        'order': 5,
      },
      {
        'id': 'yemen_net',
        'name': 'يمن نت ADSL',
        'shortName': 'يمن نت',
        'color': 0xFF00897B,
        'prefixes': <String>[],
        'allowCustomAmount': true,
        'minAmount': 500.0,
        'active': true,
        'order': 6,
      },
      {
        'id': 'aden_net',
        'name': 'عدن نت',
        'shortName': 'عدن نت',
        'color': 0xFF00ACC1,
        'prefixes': ['79'],
        'allowCustomAmount': true,
        'minAmount': 500.0,
        'active': true,
        'order': 7,
      },
      {
        'id': 'yemen_4g',
        'name': 'يمن فورجي 4G',
        'shortName': '4G',
        'color': 0xFF1565C0,
        'prefixes': ['10'],
        'allowCustomAmount': true,
        'minAmount': 500.0,
        'active': true,
        'order': 8,
      },
    ];

    _db['packages'] = [
      // يمن موبايل: أسعار رسمية من yemenmobile.com.ye (شاملة الضرائب)
      {'id': 'pk1', 'providerId': 'yemen_mobile', 'name': 'باقة نت 150 ميجا', 'description': 'شهرية - 3G/4G', 'price': 500.0, 'active': true},
      {'id': 'pk2', 'providerId': 'yemen_mobile', 'name': 'باقة نت 300 ميجا', 'description': 'شهرية - 3G/4G', 'price': 900.0, 'active': true},
      {'id': 'pk3', 'providerId': 'yemen_mobile', 'name': 'باقة نت 450 ميجا', 'description': 'شهرية - 3G/4G', 'price': 1300.0, 'active': true},
      {'id': 'pk4', 'providerId': 'yemen_mobile', 'name': 'باقة نت 700 ميجا', 'description': 'شهرية - 3G/4G', 'price': 1800.0, 'active': true},
      {'id': 'pk5', 'providerId': 'yemen_mobile', 'name': 'باقة نت 1.5 جيجا', 'description': 'شهرية - 3G/4G', 'price': 3300.0, 'active': true},
      {'id': 'pk6', 'providerId': 'yemen_mobile', 'name': 'باقة نت 3 جيجا', 'description': 'شهرية - 3G/4G', 'price': 4500.0, 'active': true},
      {'id': 'pk7', 'providerId': 'yemen_mobile', 'name': 'باقة نت 5 جيجا', 'description': 'شهرية - 3G/4G', 'price': 7000.0, 'active': true},
      {'id': 'pk8', 'providerId': 'yemen_mobile', 'name': 'باقة نت 7 جيجا', 'description': 'شهرية - 3G/4G', 'price': 9000.0, 'active': true},
      {'id': 'pk9', 'providerId': 'yemen_mobile', 'name': 'باقة نت 15 جيجا', 'description': 'شهرية - 3G/4G', 'price': 15000.0, 'active': true},
      {'id': 'pk10', 'providerId': 'yemen_mobile', 'name': 'باقة تواصل', 'description': '600 دقيقة + 600 رسالة محلية - 30 يوماً', 'price': 1500.0, 'active': true},
      // YOU: مصدر خارجي (kbeertech.com) - راجع الأسعار مع الشركة قبل الاعتماد
      {'id': 'pk11', 'providerId': 'you', 'name': 'باقة فورجي 9 جيجا', 'description': 'سعر موحد - راجع السعر', 'price': 3485.0, 'active': true},
      {'id': 'pk12', 'providerId': 'you', 'name': 'باقة مكس 10 جيجا', 'description': 'نت + دقائق - راجع السعر', 'price': 5990.0, 'active': true},
      {'id': 'pk13', 'providerId': 'you', 'name': 'باقة سمارت نت 20 جيجا', 'description': 'فورجي - سعر تقريبي، راجع السعر', 'price': 9680.0, 'active': true},
      {'id': 'pk14', 'providerId': 'you', 'name': 'باقة مكس الكبرى 30 جيجا', 'description': '350 دقيقة + 350 رسالة - راجع السعر', 'price': 14000.0, 'active': true},
      {'id': 'pk15', 'providerId': 'you', 'name': 'باقة سمارت نت 6 جيجا', 'description': 'شهرية - سعر تقريبي، راجع السعر', 'price': 2400.0, 'active': true},
      {'id': 'pk16', 'providerId': 'you', 'name': 'باقة سمارت نت 12 جيجا', 'description': 'شهرية - سعر تقريبي، راجع السعر', 'price': 4500.0, 'active': true},
      {'id': 'pk17', 'providerId': 'you', 'name': 'فورجي مكس الأسبوعية', 'description': '3 جيجا + 200 دقيقة + 200 رسالة - 7 أيام - سعر تقريبي', 'price': 1800.0, 'active': true},
      {'id': 'pk18', 'providerId': 'you', 'name': 'باقة التواصل الاجتماعي الشهرية', 'description': 'واتساب وفيسبوك وتويتر - سعر تقريبي', 'price': 1650.0, 'active': true},
      {'id': 'pk19', 'providerId': 'you', 'name': 'باقة واتساب بلا حدود', 'description': 'مخصصة لواتساب - سعر تقريبي', 'price': 400.0, 'active': true},
      // سبأفون: مصدر خارجي (lightsoftye.com) - راجع الأسعار مع الشركة قبل الاعتماد
      {'id': 'pk20', 'providerId': 'sabafon', 'name': 'سبأنت 4G - 6 جيجا', 'description': '30 يوماً', 'price': 2400.0, 'active': true},
      {'id': 'pk21', 'providerId': 'sabafon', 'name': 'سبأنت 4G - 12 جيجا', 'description': '30 يوماً', 'price': 4500.0, 'active': true},
      {'id': 'pk22', 'providerId': 'sabafon', 'name': 'باقة يابلاش الشهرية', 'description': '4 جيجا + 300 دقيقة + 300 رسالة - 30 يوماً', 'price': 2390.0, 'active': true},
      {'id': 'pk23', 'providerId': 'sabafon', 'name': 'باقة هايبرد فورجي الشهرية', 'description': '5 جيجا + دقائق + 300 رسالة - 30 يوماً', 'price': 3350.0, 'active': true},
      // بقية الشركات: لا توجد أسعار موثّقة؛ أضف باقاتها من لوحة الإدارة أو استخدم السداد بمبلغ مفتوح.
    ];

    final defaultCats = [
      {'id': 'c180', 'name': 'كرت 180 ريال', 'price': 180.0},
      {'id': 'c450', 'name': 'كرت 450 ريال', 'price': 450.0},
      {'id': 'c900', 'name': 'كرت 900 ريال', 'price': 900.0},
    ];

    _db['wifi_networks'] = [
      {
        'id': 'net_4',
        'number': 4,
        'name': 'صبر واي فاي',
        'location': 'تعز',
        'phone': '777421181',
        'ownerId': adminId,
        'ownerName': 'احمد رمزي رشاد احمد طربوش',
        'ownerAccount': 70836,
        'active': true,
        'categories': defaultCats,
      },
      {
        'id': 'net_45',
        'number': 45,
        'name': 'عزوز (الشماسي عقبه العسكري الجحمليه)',
        'location': 'تعز الجحملية',
        'phone': '775183838',
        'ownerId': 'u_branch_2',
        'ownerName': 'زائد سلطان رشاد احمد طربوش',
        'ownerAccount': 70838,
        'active': true,
        'categories': defaultCats,
      },
      {
        'id': 'net_1350',
        'number': 1350,
        'name': 'شبكة ايمن نت (تعز بني يوسف حجره المناخ الدوم)',
        'location': 'تعز بني يوسف',
        'phone': '733565474',
        'ownerId': 'u_branch_2',
        'ownerName': 'زائد سلطان رشاد احمد طربوش',
        'ownerAccount': 70838,
        'active': true,
        'categories': defaultCats,
      },
    ];

    final cards = <Json>[];
    for (final net in _list('wifi_networks')) {
      for (final c in defaultCats) {
        for (var i = 1; i <= 5; i++) {
          cards.add({
            'id': 'card_${net['id']}_${c['id']}_$i',
            'networkId': net['id'],
            'networkName': net['name'],
            'ownerId': net['ownerId'],
            'categoryId': c['id'],
            'categoryName': c['name'],
            'price': c['price'],
            'code': '${net['number']}${toI(c['price'])}${1000 + i}',
            'sold': false,
            'createdAt': now,
          });
        }
      }
    }
    _db['wifi_cards'] = cards;

    _db['products'] = [
      {'id': 'a_tiktok', 'kind': 'app', 'name': 'عملات تيكتوك', 'color': 0xFF1E7B65, 'idLabel': 'اسم المستخدم / ID تيكتوك', 'active': true, 'order': 1},
      {'id': 'a_likee', 'kind': 'app', 'name': 'لايكي Likee', 'color': 0xFFE65100, 'idLabel': 'ID لايكي', 'active': true, 'order': 2},
      {'id': 'a_xena', 'kind': 'app', 'name': 'XENA LIVE (زينا لايف)', 'color': 0xFF6A1B9A, 'idLabel': 'ID الحساب', 'active': true, 'order': 3},
      {'id': 'a_imo', 'kind': 'app', 'name': 'ايمو لايف', 'color': 0xFF1565C0, 'idLabel': 'رقم الحساب / ID', 'active': true, 'order': 4},
      {'id': 'a_yami', 'kind': 'app', 'name': 'يامي ستار', 'color': 0xFFAD1457, 'idLabel': 'ID الحساب', 'active': true, 'order': 5},
      {'id': 'a_upfun', 'kind': 'app', 'name': 'تطبيق اب فن', 'color': 0xFF00838F, 'idLabel': 'ID الحساب', 'active': true, 'order': 6},
      {'id': 'a_wow', 'kind': 'app', 'name': 'واو شات', 'color': 0xFF283593, 'idLabel': 'ID الحساب', 'active': true, 'order': 7},
      {'id': 'a_habi', 'kind': 'app', 'name': 'هابي عربي', 'color': 0xFF2E7D32, 'idLabel': 'ID الحساب', 'active': true, 'order': 8},
      {'id': 'a_jawaker', 'kind': 'app', 'name': 'جواكر', 'color': 0xFFC62828, 'idLabel': 'رقم اللاعب في جواكر', 'active': true, 'order': 9},
      {'id': 'g_ff', 'kind': 'game', 'name': 'فري فاير', 'color': 0xFFE65100, 'idLabel': 'ID اللاعب', 'active': true, 'order': 1},
      {'id': 'g_mlbb', 'kind': 'game', 'name': 'موبايل ليجند', 'color': 0xFF283593, 'idLabel': 'ID اللاعب + السيرفر', 'active': true, 'order': 2},
      {'id': 'g_coc', 'kind': 'game', 'name': 'كلاش اوف كلانس', 'color': 0xFF6A1B9A, 'idLabel': 'وسم اللاعب #', 'active': true, 'order': 3},
      {'id': 'g_lords', 'kind': 'game', 'name': 'جواهر لوردس موبايل', 'color': 0xFFAD1457, 'idLabel': 'ID اللاعب', 'active': true, 'order': 4},
      {'id': 'g_bigo', 'kind': 'game', 'name': 'بيجو لايف', 'color': 0xFF00838F, 'idLabel': 'ID الحساب', 'active': true, 'order': 5},
      {'id': 'g_pubg', 'kind': 'game', 'name': 'شدات بوبجي', 'color': 0xFF1E7B65, 'idLabel': 'ID اللاعب', 'active': true, 'order': 6},
      {'id': 'g_yoyo', 'kind': 'game', 'name': 'كونزات يويو', 'color': 0xFFC2185B, 'idLabel': 'ID الحساب', 'active': true, 'order': 7},
      {'id': 'g_toptop', 'kind': 'game', 'name': 'توب توب', 'color': 0xFF5E35B1, 'idLabel': 'ID الحساب', 'active': true, 'order': 8},
      {'id': 'g_ludo', 'kind': 'game', 'name': 'يلا لودو', 'color': 0xFF0277BD, 'idLabel': 'ID اللاعب', 'active': true, 'order': 9},
    ];

    final offers = <Json>[];
    for (final o in [
      (200, 1297.0, 2.429),
      (350, 2270.0, 4.251),
      (500, 3242.0, 6.072),
      (700, 4540.0, 8.501),
      (1400, 8910.0, 16.686),
    ]) {
      offers.add({
        'id': 'of_tk_${o.$1}',
        'productId': 'a_tiktok',
        'title': 'عملات تيكتوك [ ${o.$1} ] عملة',
        'note': 'الوقت القياسي لتجهيز العمليه 3-15 دقيقة',
        'price': o.$2,
        'priceUsd': o.$3,
        'active': true,
      });
    }
    for (final p in _list('products')) {
      if (p['id'] == 'a_tiktok') continue;
      for (final o in [
        (100, 1300.0, 2.43),
        (300, 3800.0, 7.12),
        (600, 7500.0, 14.04),
      ]) {
        offers.add({
          'id': 'of_${p['id']}_${o.$1}',
          'productId': p['id'],
          'title': '${p['name']} [ ${o.$1} ]',
          'note': 'الوقت القياسي لتجهيز العمليه 3-15 دقيقة',
          'price': o.$2,
          'priceUsd': o.$3,
          'active': true,
        });
      }
    }
    _db['offers'] = offers;

    _db['payment_methods'] = [
      {
        'id': 'pm_kuraimi',
        'name': 'غذي حسابك مباشر (كريمي جوال)',
        'description':
            'خذ الرمز التعريفي من تطبيق الكريمي الاعدادات إنشاء رمز تعريفي عند التغذيه اذا ضهرت لك رساله انك تحاول التغذيه من حسابك مرتفع السيوله تواصل معانا وتس اب 715332877',
        'account': '300112233',
        'color': 0xFF5E35B1,
        'active': true,
        'autoMode': false,
        'order': 1,
      },
      {
        'id': 'pm_jawali',
        'name': 'غذي حسابك مباشر (محفظة جوالي)',
        'description':
            'كود المبلغ خذه من تطبيق جوالي الشرا اونلاين ودخل المبلغ سيضهر لك كود للمبلغ',
        'account': '715332877',
        'color': 0xFFF9A825,
        'active': true,
        'autoMode': false,
        'order': 2,
      },
      {
        'id': 'pm_jaib',
        'name': 'غذي حسابك مباشر (محفظة جيب)',
        'description':
            'كود المبلغ ادخل محفظة جيب الشرا اونلاين ودخل المبلغ سيضهر لك كود انسخه',
        'account': '715332877',
        'color': 0xFFD32F2F,
        'active': true,
        'autoMode': false,
        'order': 3,
      },
      {
        'id': 'pm_floosak',
        'name': 'غذي عبر محفظة فلوسك شمال',
        'description':
            'سجل رقمك المسجل بمحفظة بفلوسك والمبلغ وسيصلك كود المبلغ رساله نصية',
        'account': '715332877',
        'color': 0xFF1565C0,
        'active': true,
        'autoMode': false,
        'order': 4,
      },
      {
        'id': 'pm_cash',
        'name': 'غذي حسابك محفظة كاش',
        'description':
            'تحتاج الى تفعيل كود الشرا اول مره من قسم الاعدادات في محفظة كاش',
        'account': '715332877',
        'color': 0xFF00695C,
        'active': true,
        'autoMode': false,
        'order': 5,
      },
    ];

    // عمليات أولية مطابقة للقطة الشاشة 16
    _db['transactions'] = [
      {
        'id': 'tx_1',
        'userId': adminId,
        'userName': 'احمد رمزي رشاد احمد طربوش',
        'userPhone': '715332877',
        'accountNumber': 70836,
        'parentId': null,
        'type': TxnTypes.wifi,
        'status': TxnStatus.success,
        'title': 'كروت شبكات الواي',
        'target': '777421181',
        'amount': 180.0,
        'charged': 180.0,
        'commission': 0.0,
        'balanceAfter': 355.0,
        'note': '',
        'adminNote': '',
        'cardCode': '41801001',
        'details': {'network': 'صبر واي فاي'},
        'createdAt': now,
      },
      {
        'id': 'tx_2',
        'userId': adminId,
        'userName': 'احمد رمزي رشاد احمد طربوش',
        'userPhone': '715332877',
        'accountNumber': 70836,
        'parentId': null,
        'type': TxnTypes.wifi,
        'status': TxnStatus.success,
        'title': 'كروت شبكات الواي',
        'target': '733957912',
        'amount': 450.0,
        'charged': 450.0,
        'commission': 0.0,
        'balanceAfter': 535.0,
        'note': '',
        'adminNote': '',
        'cardCode': '454501001',
        'details': {'network': 'شبكة ايمن نت'},
        'createdAt': now,
      },
      {
        'id': 'tx_3',
        'userId': adminId,
        'userName': 'احمد رمزي رشاد احمد طربوش',
        'userPhone': '715332877',
        'accountNumber': 70836,
        'parentId': null,
        'type': TxnTypes.wifi,
        'status': TxnStatus.success,
        'title': 'كروت شبكات الواي',
        'target': '733957912',
        'amount': 900.0,
        'charged': 900.0,
        'commission': 0.0,
        'balanceAfter': 985.0,
        'note': '',
        'adminNote': '',
        'cardCode': '13509001001',
        'details': {'network': 'شبكة ايمن نت'},
        'createdAt': now,
      },
    ];

    _db['service_requests'] = <Json>[];
    _db['deposit_requests'] = <Json>[];
    _db['deposit_method_settings'] = [
      {
        'id': 'transfer',
        'name': 'حوالة مالية',
        'description': 'التحويل عبر إحدى شركات الصرافة المعتمدة وإرفاق صورة إيصال الحوالة',
        'active': true,
        'requires_receipt': true,
        'sort_order': 1,
      },
      {
        'id': 'bank_deposit',
        'name': 'إيداع بنكي',
        'description': 'الإيداع في أحد الحسابات البنكية المعتمدة وإرفاق صورة سند أو إشعار الإيداع',
        'active': true,
        'requires_receipt': true,
        'sort_order': 2,
      },
    ];
    _db['exchange_companies'] = [
      {'id': 'exc_kuraimi', 'name': 'الكريمي إكسبرس', 'active': true, 'sort_order': 1},
      {'id': 'exc_qutaibi', 'name': 'القطيبي', 'active': true, 'sort_order': 2},
      {'id': 'exc_najm', 'name': 'النجم', 'active': true, 'sort_order': 3},
      {'id': 'exc_imtiyaz', 'name': 'الامتياز', 'active': true, 'sort_order': 4},
      {'id': 'exc_hazmi', 'name': 'الحزمي', 'active': true, 'sort_order': 5},
      {'id': 'exc_akwa', 'name': 'الأكوع', 'active': true, 'sort_order': 6},
    ];
    _db['transfer_receivers'] = [
      {
        'id': 'rcv_ahmed',
        'full_name': 'أحمد رمزي رشاد أحمد طربوش',
        'phone': '733957912',
        'phone_alt': '715332877',
        'is_default': true,
        'active': true,
        'sort_order': 1,
      },
    ];
    _db['deposit_banks'] = [
      {'id': 'bank_kuraimi', 'name': 'بنك الكريمي الإسلامي', 'short_code': 'KURAIMI', 'special_number': '1590343', 'active': true, 'sort_order': 1},
      {'id': 'bank_qutaibi', 'name': 'بنك القطيبي الإسلامي', 'short_code': 'QUTAIBI', 'special_number': '', 'active': true, 'sort_order': 2},
      {'id': 'bank_aden', 'name': 'بنك عدن الإسلامي', 'short_code': 'ADEN_ISL', 'special_number': '', 'active': true, 'sort_order': 3},
    ];
    _db['deposit_bank_accounts'] = [
      {'id': 'acc_kuraimi_yer', 'bank_id': 'bank_kuraimi', 'account_number': '3125673677', 'account_name': 'أحمد رمزي رشاد أحمد طربوش', 'currency': 'YER', 'currency_label': 'ريال يمني (YER)', 'account_region': 'all', 'active': true, 'sort_order': 1},
      {'id': 'acc_kuraimi_sar', 'bank_id': 'bank_kuraimi', 'account_number': '3021119309', 'account_name': 'أحمد رمزي رشاد أحمد طربوش', 'currency': 'SAR', 'currency_label': 'ريال سعودي (SAR)', 'account_region': 'all', 'active': true, 'sort_order': 2},
      {'id': 'acc_kuraimi_usd', 'bank_id': 'bank_kuraimi', 'account_number': '3107987947', 'account_name': 'أحمد رمزي رشاد أحمد طربوش', 'currency': 'USD', 'currency_label': 'دولار أمريكي (USD)', 'account_region': 'all', 'active': true, 'sort_order': 3},
      {'id': 'acc_qutaibi_yer', 'bank_id': 'bank_qutaibi', 'account_number': '425547106', 'account_name': 'أحمد رمزي رشاد أحمد طربوش', 'currency': 'YER', 'currency_label': 'ريال يمني (YER)', 'account_region': 'all', 'active': true, 'sort_order': 1},
      {'id': 'acc_aden_yer', 'bank_id': 'bank_aden', 'account_number': '1000452', 'account_name': 'أحمد رمزي رشاد أحمد طربوش', 'currency': 'YER', 'currency_label': 'ريال يمني (YER)', 'account_region': 'all', 'active': true, 'sort_order': 1},
    ];
    _db['notifications'] = [
      {
        'id': 'notif_1',
        'title': 'مرحباً بكم في تطبيق اليوسفي نت',
        'body':
            'تسديد فوري وتلقائي لجميع باقات الإنترنت والاتصالات وكروت شبكات الواي فاي في اليمن.',
        'target': 'all',
        'createdAt': now,
      },
    ];
    _db['chats'] = <Json>[];
    _db['chat_messages'] = <Json>[];
    _db['ledger_accounts'] = <Json>[];
    _db['ledger_entries'] = <Json>[];
    _db['app_settings'] = AppSettings.fromMap(null).toMap();
  }

  // ---------------------------------------------------------------------------
  // المصادقة المحلية
  // ---------------------------------------------------------------------------
  AppUser? get currentUser {
    if (currentUid == null) return null;
    final users = _list('users');
    for (final u in users) {
      if (u['id'] == currentUid) return AppUser.fromMap(u);
    }
    return null;
  }

  AppSettings get settings => AppSettings.fromMap(
      _db['app_settings'] == null
          ? null
          : Map<String, dynamic>.from(_db['app_settings'] as Map));

  Future<AppUser> signIn(String phoneOrUser, String password) async {
    await ensureInitialized();
    final p = normalizePhone(phoneOrUser);
    final raw = phoneOrUser.trim().toLowerCase();
    final users = _list('users');
    for (final u in users) {
      final up = normalizePhone('${u['phone'] ?? ''}');
      final un = '${u['username'] ?? ''}'.toLowerCase();
      final pw = '${u['passwordHash'] ?? u['password_hash'] ?? ''}';
      if ((up == p || un == raw) && pw == password) {
        currentUid = '${u['id']}';
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_sessionKey, currentUid!);
        if (!_ctrl.isClosed) _ctrl.add(++_seq);
        return AppUser.fromMap(u);
      }
    }
    throw AppException('رقم الهاتف أو كلمة المرور غير صحيحة');
  }

  Future<void> signOut() async {
    currentUid = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    if (!_ctrl.isClosed) _ctrl.add(++_seq);
  }

  Future<void> changePassword(String currentPass, String newPass) async {
    await ensureInitialized();
    final users = _list('users');
    final idx = users.indexWhere((u) => u['id'] == currentUid);
    if (idx < 0) throw AppException('غير مسجل الدخول');
    if ('${users[idx]['passwordHash'] ?? ''}' != currentPass) {
      throw AppException('كلمة السر الحالية غير صحيحة');
    }
    users[idx]['passwordHash'] = newPass;
    _setList('users', users);
    await _save();
  }

  Future<String> registerUser({
    required String name,
    required String phone,
    required String password,
    required String address,
    required String activity,
    required String docType,
    required String docNumber,
    required String docImageBase64,
    String? parentId,
    String? parentName,
    bool setSession = true,
  }) async {
    await ensureInitialized();
    final cleanPhone = normalizePhone(phone);
    final users = _list('users');
    if (users.any((u) => normalizePhone('${u['phone']}') == cleanPhone)) {
      throw AppException('هذا الرقم مسجل مسبقاً');
    }
    final isFirstAdmin =
        cleanPhone == '715332877' && !users.any((u) => u['role'] == Roles.admin);
    final id = _id('u');
    final accNo = isFirstAdmin ? 70836 : _nextAccNo();
    users.add({
      'id': id,
      'name': name,
      'username': cleanPhone,
      'passwordHash': password,
      'phone': cleanPhone,
      'address': address,
      'activity': activity,
      'docType': docType,
      'docNumber': docNumber,
      'docImage': docImageBase64,
      'role': isFirstAdmin ? Roles.admin : Roles.pos,
      'status': isFirstAdmin ? UserStatus.active : UserStatus.pending,
      'rejectionReason': '',
      'parentId': parentId,
      'parentName': parentName,
      'accountNumber': accNo,
      'balance': 0.0,
      'savings': 0.0,
      'commissionRate': 0.0,
      'permissions':
          Perms.defaultsFor(isFirstAdmin ? Roles.admin : Roles.pos),
      'adminPerms': isFirstAdmin
          ? {for (final k in AdminPerms.labels.keys) k: true}
          : <String, bool>{},
      'createdAt': DateTime.now().toIso8601String(),
    });
    _setList('users', users);
    if (setSession) {
      currentUid = id;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionKey, id);
    }
    await _save();
    return id;
  }

  Future<void> resubmitDoc({
    required String docType,
    required String docNumber,
    required String docImage,
  }) async {
    final users = _list('users');
    final idx = users.indexWhere((u) => u['id'] == currentUid);
    if (idx < 0) return;
    users[idx]['docType'] = docType;
    users[idx]['docNumber'] = docNumber;
    if (docImage.isNotEmpty) users[idx]['docImage'] = docImage;
    users[idx]['status'] = UserStatus.pending;
    users[idx]['rejectionReason'] = '';
    _setList('users', users);
    await _save();
  }

  // ---------------------------------------------------------------------------
  // العمليات المالية والخدمات
  // ---------------------------------------------------------------------------
  String _addTxn({
    required AppUser user,
    required String type,
    required String status,
    required String title,
    required String target,
    required double amount,
    required double charged,
    required double commission,
    required double balanceAfter,
    String note = '',
    String? cardCode,
    Json details = const {},
  }) {
    final txns = _list('transactions');
    final id = _id('tx');
    txns.insert(0, {
      'id': id,
      'userId': user.id,
      'userName': user.name,
      'userPhone': user.phone,
      'accountNumber': user.accountNumber,
      'parentId': user.parentId,
      'type': type,
      'status': status,
      'title': title,
      'target': target,
      'amount': amount,
      'charged': charged,
      'commission': commission,
      'balanceAfter': balanceAfter,
      'note': note,
      'adminNote': '',
      'cardCode': cardCode,
      'details': details,
      'createdAt': DateTime.now().toIso8601String(),
    });
    _setList('transactions', txns);
    return id;
  }

  Future<Json> buyPackage({
    required String providerId,
    String? packageId,
    required String target,
    double amount = 0,
    Map<String, dynamic> options = const {},
  }) async {
    await ensureInitialized();
    final users = _list('users');
    final uIdx = users.indexWhere((u) => u['id'] == currentUid);
    if (uIdx < 0) throw AppException('يجب تسجيل الدخول');
    final u = AppUser.fromMap(users[uIdx]);
    if (!u.isActive) throw AppException('حسابك غير فعال');
    if (!u.can(Perms.topup)) throw AppException('ليس لديك صلاحية السداد');

    final provs = _list('providers').map(TelecomProvider.fromMap).toList();
    final prov = provs.firstWhere((p) => p.id == providerId,
        orElse: () => throw AppException('الشركة غير متوفرة'));

    double price = amount;
    String title = 'سداد ${prov.name}';
    if (packageId != null && packageId.isNotEmpty) {
      final pkgs = _list('packages').map(Package.fromMap).toList();
      final pkg = pkgs.firstWhere((p) => p.id == packageId,
          orElse: () => throw AppException('الباقة غير متوفرة'));
      price = pkg.price;
      title = '${prov.name} - ${pkg.name}';
    } else if (price < prov.minAmount) {
      throw AppException('الحد الأدنى للسداد ${money(prov.minAmount)} ريال');
    }

    final comm = (price * u.commissionRate / 100);
    final charged = price - comm;
    if (u.balance < charged) throw AppException('رصيدك غير كافٍ');
    final after = u.balance - charged;
    users[uIdx]['balance'] = after;
    _setList('users', users);
    final txId = _addTxn(
      user: u,
      type: TxnTypes.topup,
      status: TxnStatus.success,
      title: title,
      target: target,
      amount: price,
      charged: charged,
      commission: comm,
      balanceAfter: after,
    );
    await _save();
    return {'txn_id': txId, 'balance': after};
  }

  Future<Json> buyWifiCard(String networkId, String categoryId) async {
    await ensureInitialized();
    final users = _list('users');
    final uIdx = users.indexWhere((u) => u['id'] == currentUid);
    if (uIdx < 0) throw AppException('يجب تسجيل الدخول');
    final buyer = AppUser.fromMap(users[uIdx]);
    if (!buyer.isActive) throw AppException('حسابك غير فعال');
    if (!buyer.can(Perms.wifi)) {
      throw AppException('ليس لديك صلاحية شراء الكروت');
    }

    final nets = _list('wifi_networks').map(WifiNetwork.fromMap).toList();
    final net = nets.firstWhere((n) => n.id == networkId,
        orElse: () => throw AppException('الشبكة غير متوفرة'));
    final cat = net.categories.firstWhere((c) => c.id == categoryId,
        orElse: () => throw AppException('الفئة غير موجودة'));

    final cards = _list('wifi_cards');
    final cIdx = cards.indexWhere((c) =>
        (c['networkId'] ?? c['network_id']) == networkId &&
        (c['categoryId'] ?? c['category_id']) == categoryId &&
        c['sold'] != true);
    if (cIdx < 0) {
      throw AppException('نفذت كروت هذه الفئة حالياً، تواصل مع صاحب الشبكة');
    }
    if (buyer.balance < cat.price) throw AppException('رصيدك غير كافٍ');

    final code = '${cards[cIdx]['code']}';
    var buyerAfter = buyer.balance - cat.price;
    users[uIdx]['balance'] = buyerAfter;

    // إضافة سعر الكرت تلقائياً لرصيد صاحب الشبكة
    final ownerIdx = users.indexWhere((u) => u['id'] == net.ownerId);
    double ownerAfter = 0;
    if (ownerIdx >= 0) {
      final curOwnerBal = toD(users[ownerIdx]['balance']);
      ownerAfter = curOwnerBal + cat.price;
      users[ownerIdx]['balance'] = ownerAfter;
      if (ownerIdx == uIdx) buyerAfter = ownerAfter;
    }
    _setList('users', users);

    cards[cIdx]['sold'] = true;
    cards[cIdx]['soldTo'] = buyer.id;
    cards[cIdx]['soldToName'] = buyer.name;
    cards[cIdx]['soldAt'] = DateTime.now().toIso8601String();
    _setList('wifi_cards', cards);

    final txId = _addTxn(
      user: buyer,
      type: TxnTypes.wifi,
      status: TxnStatus.success,
      title: 'كرت ${net.name} - ${cat.name}',
      target: net.phone.isEmpty ? net.name : net.phone,
      amount: cat.price,
      charged: cat.price,
      commission: 0,
      balanceAfter: buyerAfter,
      cardCode: code,
    );
    if (ownerIdx >= 0) {
      final owner = AppUser.fromMap(users[ownerIdx]);
      _addTxn(
        user: owner,
        type: TxnTypes.wifiSale,
        status: TxnStatus.success,
        title: 'بيع كرت ${cat.name} (${net.name})',
        target: buyer.name,
        amount: cat.price,
        charged: cat.price,
        commission: 0,
        balanceAfter: ownerAfter,
      );
    }
    await _save();
    return {'txn_id': txId, 'code': code, 'balance': buyerAfter};
  }

  Map<String, int> wifiStock(String networkId) {
    final out = <String, int>{};
    for (final c in _list('wifi_cards')) {
      if ((c['networkId'] ?? c['network_id']) == networkId &&
          c['sold'] != true) {
        final cid = '${c['categoryId'] ?? c['category_id']}';
        out[cid] = (out[cid] ?? 0) + 1;
      }
    }
    return out;
  }

  Future<int> addWifiCards(
      String networkId, String categoryId, List<String> codes) async {
    final nets = _list('wifi_networks').map(WifiNetwork.fromMap).toList();
    final net = nets.firstWhere((n) => n.id == networkId);
    final cat = net.categories.firstWhere((c) => c.id == categoryId);
    final cards = _list('wifi_cards');
    var added = 0;
    for (final raw in codes) {
      final code = raw.trim();
      if (code.isEmpty) continue;
      final exists = cards.any((c) =>
          (c['networkId'] ?? c['network_id']) == networkId &&
          c['code'] == code);
      if (!exists) {
        cards.add({
          'id': _id('card'),
          'networkId': networkId,
          'networkName': net.name,
          'ownerId': net.ownerId,
          'categoryId': categoryId,
          'categoryName': cat.name,
          'price': cat.price,
          'code': code,
          'sold': false,
          'createdAt': DateTime.now().toIso8601String(),
        });
        added++;
      }
    }
    _setList('wifi_cards', cards);
    await _save();
    return added;
  }

  String lookupAccount(int account) {
    for (final u in _list('users')) {
      if (toI(u['accountNumber'] ?? u['account_number']) == account) {
        return '${u['name']}';
      }
    }
    throw AppException('رقم الحساب غير موجود');
  }

  Future<void> transfer(int toAccount, double amount, String note) async {
    final users = _list('users');
    final fromIdx = users.indexWhere((u) => u['id'] == currentUid);
    final toIdx = users.indexWhere(
        (u) => toI(u['accountNumber'] ?? u['account_number']) == toAccount);
    if (fromIdx < 0) throw AppException('غير مسجل الدخول');
    if (toIdx < 0) throw AppException('رقم الحساب غير موجود');
    if (fromIdx == toIdx) throw AppException('لا يمكن التحويل لنفس الحساب');
    final from = AppUser.fromMap(users[fromIdx]);
    final to = AppUser.fromMap(users[toIdx]);
    final fee = settings.transferFee;
    final total = amount + fee;
    if (from.balance < total) throw AppException('رصيدك غير كافٍ');
    final fromAfter = from.balance - total;
    final toAfter = to.balance + amount;
    users[fromIdx]['balance'] = fromAfter;
    users[toIdx]['balance'] = toAfter;
    _setList('users', users);
    _addTxn(
      user: from,
      type: TxnTypes.transferOut,
      status: TxnStatus.success,
      title: 'تحويل إلى ${to.name}',
      target: '${to.accountNumber}',
      amount: amount,
      charged: total,
      commission: 0,
      balanceAfter: fromAfter,
      note: note,
    );
    _addTxn(
      user: to,
      type: TxnTypes.transferIn,
      status: TxnStatus.success,
      title: 'تحويل من ${from.name}',
      target: '${from.accountNumber}',
      amount: amount,
      charged: amount,
      commission: 0,
      balanceAfter: toAfter,
      note: note,
    );
    await _save();
  }

  Future<Json> submitManualDeposit({
    required String methodType,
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
    final u = currentUser;
    if (u == null) throw AppException('يجب تسجيل الدخول');
    final list = _list('deposit_requests');
    final id = _id('dep');
    final reqNum = 1001 + list.length;
    String methodName = methodType == 'transfer' ? 'حوالة مالية' : 'إيداع بنكي';
    String bankName = '';
    String bankAccNum = '';
    String exName = '';
    String rcvName = '';
    String rcvPhone = '';
    if (methodType == 'transfer' && exchangeCompanyId != null) {
      final ex = _list('exchange_companies')
          .where((e) => e['id'] == exchangeCompanyId)
          .firstOrNull;
      if (ex != null) {
        exName = '${ex['name']}';
        methodName = 'حوالة مالية - $exName';
      }
      final rv = _list('transfer_receivers')
          .where((e) => receiverId == null ? true : e['id'] == receiverId)
          .firstOrNull;
      if (rv != null) {
        rcvName = '${rv['full_name']}';
        rcvPhone = '${rv['phone']}';
      }
    } else if (methodType == 'bank_deposit' && bankId != null) {
      final bk = _list('deposit_banks').where((e) => e['id'] == bankId).firstOrNull;
      final ba = _list('deposit_bank_accounts')
          .where((e) => e['id'] == bankAccountId)
          .firstOrNull;
      if (bk != null) {
        bankName = '${bk['name']}';
        methodName = 'إيداع بنكي - $bankName';
      }
      if (ba != null) {
        bankAccNum = '${ba['account_number']}';
        rcvName = '${ba['account_name']}';
      }
    }
    list.insert(0, {
      'id': id,
      'request_number': reqNum,
      'user_id': u.id,
      'user_name': u.name,
      'account_number': u.accountNumber,
      'method_id': methodType,
      'method_name': methodName,
      'method_type': methodType,
      'amount': amount,
      'currency': currency,
      'reference': reference,
      'transfer_number': reference,
      'sender_name': senderName.isNotEmpty ? senderName : u.name,
      'sender_phone': senderPhone,
      'bank_id': bankId,
      'bank_name': bankName,
      'bank_account_id': bankAccountId,
      'bank_account_number': bankAccNum,
      'exchange_company_id': exchangeCompanyId,
      'exchange_company_name': exName,
      'receiver_id': receiverId,
      'receiver_name': rcvName,
      'receiver_phone': rcvPhone,
      'receipt_path': receiptPath,
      'receipt_url': receiptPath,
      'user_note': note,
      'status': TxnStatus.pending,
      'admin_note': '',
      'created_at': DateTime.now().toIso8601String(),
    });
    _setList('deposit_requests', list);
    await _save();
    return {
      'id': id,
      'request_number': reqNum,
      'status': 'pending',
      'method_name': methodName,
      'amount': amount,
      'currency': currency,
    };
  }

  Future<void> submitDeposit({
    required AppUser user,
    required PaymentMethod method,
    required double amount,
    required String reference,
    required String senderName,
  }) async {
    throw AppException('تم إيقاف نموذج الإيداع القديم، استخدم التغذية اليدوية بإيصال');
  }

  Future<void> submitServiceRequest({
    required AppUser user,
    required Product product,
    required String target,
    required String quantity,
    String note = '',
  }) async {
    final list = _list('service_requests');
    list.insert(0, {
      'id': _id('req'),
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
      'status': TxnStatus.pending,
      'admin_note': '',
      'created_at': DateTime.now().toIso8601String(),
    });
    _setList('service_requests', list);
    await _save();
  }

  Future<void> approveDeposit(String id, {double? amount}) async {
    final deps = _list('deposit_requests');
    final idx = deps.indexWhere((d) => d['id'] == id);
    if (idx < 0 || deps[idx]['status'] != TxnStatus.pending) {
      throw AppException('تمت معالجة الطلب مسبقاً');
    }
    final r = DepositRequest.fromMap(deps[idx]);
    final val = amount ?? r.amount;
    deps[idx]['status'] = TxnStatus.success;
    deps[idx]['amount'] = val;
    _setList('deposit_requests', deps);

    final users = _list('users');
    final uIdx = users.indexWhere((u) => u['id'] == r.userId);
    if (uIdx >= 0) {
      final u = AppUser.fromMap(users[uIdx]);
      final after = u.balance + val;
      users[uIdx]['balance'] = after;
      _setList('users', users);
      _addTxn(
        user: u,
        type: TxnTypes.deposit,
        status: TxnStatus.success,
        title: 'تغذية عبر ${r.methodName}',
        target: r.reference,
        amount: val,
        charged: val,
        commission: 0,
        balanceAfter: after,
      );
    }
    await _save();
  }

  Future<void> rejectDeposit(String id, String note) async {
    final deps = _list('deposit_requests');
    final idx = deps.indexWhere((d) => d['id'] == id);
    if (idx >= 0) {
      deps[idx]['status'] = TxnStatus.failed;
      deps[idx]['admin_note'] = note;
      _setList('deposit_requests', deps);
      await _save();
    }
  }

  Future<void> setRequestStatus(String id, String status, String note) async {
    final reqs = _list('service_requests');
    final idx = reqs.indexWhere((r) => r['id'] == id);
    if (idx >= 0) {
      reqs[idx]['status'] = status;
      reqs[idx]['admin_note'] = note;
      _setList('service_requests', reqs);
      await _save();
    }
  }

  Future<void> adjustBalance(
      String userId, double amount, bool credit, String note) async {
    final users = _list('users');
    final idx = users.indexWhere((u) => u['id'] == userId);
    if (idx < 0) throw AppException('المستخدم غير موجود');
    final u = AppUser.fromMap(users[idx]);
    final after = credit ? u.balance + amount : u.balance - amount;
    if (after < 0) throw AppException('الرصيد لا يسمح بالخصم');
    users[idx]['balance'] = after;
    _setList('users', users);
    _addTxn(
      user: u,
      type: credit ? TxnTypes.adminCredit : TxnTypes.adminDebit,
      status: TxnStatus.success,
      title: credit ? 'إيداع من الإدارة' : 'خصم من الإدارة',
      target: '',
      amount: amount,
      charged: amount,
      commission: 0,
      balanceAfter: after,
      note: note,
    );
    await _save();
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
    final users = _list('users');
    final idx = users.indexWhere((x) => x['id'] == u.id);
    if (idx < 0) return;
    if (role != null) users[idx]['role'] = role;
    if (status != null) users[idx]['status'] = status;
    if (commission != null) users[idx]['commissionRate'] = commission;
    if (permissions != null) users[idx]['permissions'] = permissions;
    if (adminPerms != null) users[idx]['adminPerms'] = adminPerms;
    users[idx]['rejectionReason'] = reason;
    if (name != null && name.isNotEmpty) users[idx]['name'] = name;
    if (address != null) users[idx]['address'] = address;
    if (activity != null) users[idx]['activity'] = activity;
    _setList('users', users);
    await _save();
  }

  Json dashboard() {
    final users = _list('users');
    final reqs = _list('service_requests');
    final deps = _list('deposit_requests');
    final txns = _list('transactions').map(Txn.fromMap).toList();
    return {
      'users': users.length,
      'pending_users':
          users.where((u) => u['status'] == UserStatus.pending).length,
      'balances': users.fold<double>(0, (p, u) => p + toD(u['balance'])),
      'pending_requests':
          reqs.where((r) => r['status'] == TxnStatus.pending).length,
      'pending_deposits':
          deps.where((d) => d['status'] == TxnStatus.pending).length,
      'today_ops': txns.length,
      'today_sales': txns
          .where((t) =>
              (t.type == TxnTypes.topup || t.type == TxnTypes.wifi) &&
              t.status == TxnStatus.success)
          .fold<double>(0, (p, t) => p + t.charged),
    };
  }

  Future<void> upsertItem(String table, String id, Json data) async {
    final list = _list(table);
    final idx = list.indexWhere((e) =>
        (e['id'] ?? e['user_id'] ?? e['userId']) == id);
    if (idx >= 0) {
      list[idx] = {...list[idx], ...data};
    } else {
      list.add(data);
    }
    _setList(table, list);
    await _save();
  }

  Future<void> deleteItem(String table, String id) async {
    final list = _list(table);
    list.removeWhere(
        (e) => (e['id'] ?? e['user_id'] ?? e['userId']) == id);
    _setList(table, list);
    await _save();
  }

  Future<void> saveNetwork(WifiNetwork n, {bool isNew = false}) async {
    final list = _list('wifi_networks');
    final id = isNew || n.id.isEmpty ? _id('net') : n.id;
    final no = isNew || n.number == 0 ? _nextNetNo() : n.number;
    final m = n.toMap()
      ..['id'] = id
      ..['number'] = no;
    final idx = list.indexWhere((e) => e['id'] == id);
    if (idx >= 0) {
      list[idx] = m;
    } else {
      list.add(m);
    }
    _setList('wifi_networks', list);
    await _save();
  }

  Future<void> saveSettings(AppSettings s) async {
    _db['app_settings'] = s.toMap();
    await _save();
  }

  Future<void> addLedgerEntry(String accountId,
      {required bool isCredit,
      required double amount,
      required String note}) async {
    final accs = _list('ledger_accounts');
    final idx = accs.indexWhere((a) => a['id'] == accountId);
    if (idx < 0) return;
    accs[idx]['balance'] =
        toD(accs[idx]['balance']) + (isCredit ? amount : -amount);
    accs[idx]['updated_at'] = DateTime.now().toIso8601String();
    _setList('ledger_accounts', accs);

    final entries = _list('ledger_entries');
    entries.insert(0, {
      'id': _id('le'),
      'account_id': accountId,
      'user_id': currentUid,
      'is_credit': isCredit,
      'amount': amount,
      'note': note,
      'created_at': DateTime.now().toIso8601String(),
    });
    _setList('ledger_entries', entries);
    await _save();
  }

  List<T> getAll<T>(String table, T Function(Json) fromMap) =>
      _list(table).map(fromMap).toList();

  Future<Json> askAiAssistant(String question) async {
    await ensureInitialized();
    final rates = _list('exchange_rates').map(ExchangeRate.fromMap).toList();
    final pricing = rates.isNotEmpty
        ? PricingConfig.fromRates(rates)
        : const PricingConfig();
    final ctx = AiOfflineContext(
      user: currentUser,
      settings: settings,
      conversionRate: pricing.effectiveConversionRate,
      northSar: pricing.northSar,
      southSar: pricing.southSar,
      packages: _list('packages').map(Package.fromMap).toList(),
      recentTxns: _list('transactions').map(Txn.fromMap).toList(),
      banks: _list('deposit_banks').map(DepositBank.fromMap).toList(),
      bankAccounts: _list('deposit_bank_accounts')
          .map(DepositBankAccount.fromMap)
          .toList(),
      exchangeCompanies:
          _list('exchange_companies').map(ExchangeCompany.fromMap).toList(),
      receivers:
          _list('transfer_receivers').map(TransferReceiver.fromMap).toList(),
    );
    return AlYousifiAiEngine.answer(
      question,
      ctx: ctx,
      isOfflineFallback: true,
    );
  }
}
