import '../core/utils.dart';

typedef Json = Map<String, dynamic>;

DateTime? parseDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  if (v is String && v.isNotEmpty) return DateTime.tryParse(v);
  return null;
}

double toD(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

int toI(dynamic v) => v is int
    ? v
    : v is num
        ? v.toInt()
        : int.tryParse('$v') ?? 0;

Map<String, bool> toBoolMap(dynamic v) {
  if (v is Map) {
    return v.map((k, val) => MapEntry('$k', val == true));
  }
  return {};
}

/// المستخدم (مدير / موظف / وكيل / صاحب شبكة / عميل)
class AppUser {
  final String id;
  final String name;
  final String username;
  final String passwordHash;
  final String phone;
  final String address;
  final String activity;
  final String docType; // بطاقة شخصية | جواز سفر | بطاقة عائلية | سجل تجاري
  final String docNumber; // رقم البطاقة أو الجواز
  final String docImage; // صورة البطاقة أو الجواز (Base64 أو رابط)
  final String role;
  final String status; // pending | active | rejected | suspended
  final String rejectionReason;
  final String? parentId;
  final String? parentName;
  final int accountNumber;
  final double balance;
  final double savings; // الحصالة
  final double commissionRate;
  final Map<String, bool> permissions;
  final Map<String, bool> adminPerms;
  final DateTime? createdAt;
  final String region; // north | south
  final String currency; // old_yer | new_yer

  AppUser({
    required this.id,
    required this.name,
    required this.username,
    this.passwordHash = '',
    required this.phone,
    required this.address,
    required this.activity,
    required this.docType,
    this.docNumber = '',
    this.docImage = '',
    required this.role,
    required this.status,
    this.rejectionReason = '',
    required this.parentId,
    required this.parentName,
    required this.accountNumber,
    required this.balance,
    this.savings = 0,
    required this.commissionRate,
    required this.permissions,
    required this.adminPerms,
    required this.createdAt,
    this.region = 'north',
    this.currency = 'old_yer',
  });

  bool get isSouth => region == 'south';
  bool get isNewCurrency => currency == 'new_yer';
  String get currencyLabel =>
      isNewCurrency ? 'ريال جديد (عدن)' : 'ريال قديم (صنعاء)';
  String get currencyShort => isNewCurrency ? 'ريال جديد' : 'ريال قديم';
  String get regionLabel => isSouth ? 'عدن (الجنوب)' : 'صنعاء (الشمال)';

  factory AppUser.fromMap(Json m) {
    return AppUser(
      id: '${m['id'] ?? ''}',
      name: '${m['name'] ?? ''}',
      username: '${m['username'] ?? ''}',
      passwordHash: '${m['passwordHash'] ?? m['password_hash'] ?? ''}',
      phone: '${m['phone'] ?? ''}',
      address: '${m['address'] ?? ''}',
      activity: '${m['activity'] ?? ''}',
      docType: '${m['docType'] ?? m['doc_type'] ?? 'بطاقة شخصية'}',
      docNumber: '${m['docNumber'] ?? m['doc_number'] ?? ''}',
      docImage: '${m['docImage'] ?? m['doc_image'] ?? ''}',
      role: '${m['role'] ?? Roles.pos}',
      status: '${m['status'] ?? UserStatus.active}',
      rejectionReason:
          '${m['rejectionReason'] ?? m['rejection_reason'] ?? ''}',
      parentId: (m['parentId'] ?? m['parent_id'])?.toString(),
      parentName: (m['parentName'] ?? m['parent_name'])?.toString(),
      accountNumber: toI(m['accountNumber'] ?? m['account_number']),
      balance: toD(m['balance']),
      savings: toD(m['savings']),
      commissionRate: toD(m['commissionRate'] ?? m['commission_rate']),
      permissions: toBoolMap(m['permissions']),
      adminPerms: toBoolMap(m['adminPerms'] ?? m['admin_perms']),
      createdAt: parseDate(m['createdAt'] ?? m['created_at']),
      region: '${m['region'] ?? 'north'}',
      currency: '${m['currency'] ?? 'old_yer'}',
    );
  }

  Json toMap() => {
        'id': id,
        'name': name,
        'username': username,
        'passwordHash': passwordHash,
        'phone': phone,
        'address': address,
        'activity': activity,
        'docType': docType,
        'docNumber': docNumber,
        'docImage': docImage,
        'role': role,
        'status': status,
        'rejectionReason': rejectionReason,
        'parentId': parentId,
        'parentName': parentName,
        'accountNumber': accountNumber,
        'balance': balance,
        'savings': savings,
        'commissionRate': commissionRate,
        'permissions': permissions,
        'adminPerms': adminPerms,
        'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
        'region': region,
        'currency': currency,
      };

  bool get isAdmin => role == Roles.admin;
  bool get isStaff => role == Roles.staff;
  bool get isActive => status == UserStatus.active;
  bool get isPending => status == UserStatus.pending;

  /// يستطيع الدخول للوحة الإدارة
  bool get hasAdminPanel =>
      isAdmin || (isStaff && adminPerms.values.any((v) => v));

  bool can(String perm) =>
      isAdmin || (isActive && permissions[perm] == true);

  bool adminCan(String perm) =>
      isAdmin || (isStaff && adminPerms[perm] == true);
}

/// شركة اتصالات / إنترنت
class TelecomProvider {
  final String id;
  final String name;
  final String shortName;
  final int color;
  final List<String> prefixes;
  final bool allowCustomAmount;
  final double minAmount;
  final bool active;
  final int order;

  TelecomProvider({
    required this.id,
    required this.name,
    required this.shortName,
    required this.color,
    required this.prefixes,
    required this.allowCustomAmount,
    required this.minAmount,
    required this.active,
    required this.order,
  });

  factory TelecomProvider.fromMap(Json m) => TelecomProvider(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        shortName: '${m['shortName'] ?? m['short_name'] ?? m['name'] ?? ''}',
        color: toI(m['color'] ?? 0xFF4E406E),
        prefixes: List<String>.from(m['prefixes'] ?? const []),
        allowCustomAmount:
            (m['allowCustomAmount'] ?? m['allow_custom_amount']) ?? true,
        minAmount: toD(m['minAmount'] ?? m['min_amount'] ?? 100),
        active: m['active'] ?? true,
        order: toI(m['order'] ?? m['sort_order']),
      );

  Json toMap() => {
        'id': id,
        'name': name,
        'shortName': shortName,
        'color': color,
        'prefixes': prefixes,
        'allowCustomAmount': allowCustomAmount,
        'minAmount': minAmount,
        'active': active,
        'order': order,
      };
}

/// باقة تابعة لشركة (تُسدد تلقائياً عند توفر الرصيد)
class Package {
  final String id;
  final String providerId;
  final String name;
  final String description;
  final double price; // سعر البيع بالعملة القديمة (صنعاء)
  final bool active;

  /// كود الباقة عند شركة الاتصالات (يُرسل في API كـ {{code}})
  final String operatorCode;

  final double costPrice; // سعر الشراء من المورد
  final double southPrice; // السعر في الجنوب (عدن) بالعملة الجديدة
  final String category; // قسم الباقة (يظهر كأكورديون)
  final String packageKind; // package | instant
  final String lineType; // prepaid | postpaid | both
  final String simType; // all | sim | prog | 4g
  final String regionTarget; // all | north | south
  final String dataInfo;
  final String callsInfo;
  final String smsInfo;
  final String validityInfo;
  final String ussdCode;
  final double bankFeeRate;

  Package({
    required this.id,
    required this.providerId,
    required this.name,
    required this.description,
    required this.price,
    required this.active,
    this.operatorCode = '',
    this.costPrice = 0,
    this.southPrice = 0,
    this.category = 'عام',
    this.packageKind = 'package',
    this.lineType = 'prepaid',
    this.simType = 'all',
    this.regionTarget = 'all',
    this.dataInfo = '',
    this.callsInfo = '',
    this.smsInfo = '',
    this.validityInfo = '',
    this.ussdCode = '',
    this.bankFeeRate = 0,
  });

  bool get isInstant => packageKind == 'instant';
  bool get isSouthOnly => regionTarget == 'south';
  bool get isNorthOnly => regionTarget == 'north';
  double get profit => price - costPrice;
  double get profitPercent => price <= 0 ? 0 : (profit / price) * 100;

  factory Package.fromMap(Json m) => Package(
        id: '${m['id'] ?? ''}',
        providerId: '${m['providerId'] ?? m['provider_id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        description: '${m['description'] ?? ''}',
        price: toD(m['price']),
        active: m['active'] ?? true,
        operatorCode: '${m['operatorCode'] ?? m['operator_code'] ?? ''}',
        costPrice: toD(m['costPrice'] ?? m['cost_price']),
        southPrice: toD(m['southPrice'] ?? m['south_price']),
        category: '${m['category'] ?? 'عام'}',
        packageKind: '${m['packageKind'] ?? m['package_kind'] ?? 'package'}',
        lineType: '${m['lineType'] ?? m['line_type'] ?? 'prepaid'}',
        simType: '${m['simType'] ?? m['sim_type'] ?? 'all'}',
        regionTarget: '${m['regionTarget'] ?? m['region_target'] ?? 'all'}',
        dataInfo: '${m['dataInfo'] ?? m['data_info'] ?? ''}',
        callsInfo: '${m['callsInfo'] ?? m['calls_info'] ?? ''}',
        smsInfo: '${m['smsInfo'] ?? m['sms_info'] ?? ''}',
        validityInfo: '${m['validityInfo'] ?? m['validity_info'] ?? ''}',
        ussdCode: '${m['ussdCode'] ?? m['ussd_code'] ?? ''}',
        bankFeeRate: toD(m['bankFeeRate'] ?? m['bank_fee_rate']),
      );

  Json toMap() => {
        'id': id,
        'providerId': providerId,
        'name': name,
        'description': description,
        'price': price,
        'active': active,
        'operatorCode': operatorCode,
        'costPrice': costPrice,
        'southPrice': southPrice,
        'category': category,
        'packageKind': packageKind,
        'lineType': lineType,
        'simType': simType,
        'regionTarget': regionTarget,
        'dataInfo': dataInfo,
        'callsInfo': callsInfo,
        'smsInfo': smsInfo,
        'validityInfo': validityInfo,
        'ussdCode': ussdCode,
        'bankFeeRate': bankFeeRate,
      };
}

/// فئة كرت داخل شبكة واي فاي
class WifiCategory {
  final String id;
  final String name;
  final double price;
  WifiCategory({required this.id, required this.name, required this.price});

  factory WifiCategory.fromMap(Json m) => WifiCategory(
      id: '${m['id'] ?? ''}',
      name: '${m['name'] ?? ''}',
      price: toD(m['price']));
  Json toMap() => {'id': id, 'name': name, 'price': price};
}

/// شبكة واي فاي (مربوطة بصاحب الشبكة ليُضاف سعر الكرت لرصيده تلقائياً)
class WifiNetwork {
  final String id;
  final int number;
  final String name;
  final String location;
  final String phone;
  final String ownerId;
  final String ownerName;
  final int ownerAccount;
  final bool active;
  final List<WifiCategory> categories;

  WifiNetwork({
    required this.id,
    required this.number,
    required this.name,
    required this.location,
    required this.phone,
    this.ownerId = 'admin_715332877',
    this.ownerName = 'الإدارة',
    this.ownerAccount = 70836,
    required this.active,
    required this.categories,
  });

  String get title =>
      '$number - $name ${location.isEmpty ? '' : '($location)'} $phone'.trim();

  factory WifiNetwork.fromMap(Json m) => WifiNetwork(
        id: '${m['id'] ?? ''}',
        number: toI(m['number']),
        name: '${m['name'] ?? ''}',
        location: '${m['location'] ?? ''}',
        phone: '${m['phone'] ?? ''}',
        ownerId: '${m['ownerId'] ?? m['owner_id'] ?? 'admin_715332877'}',
        ownerName: '${m['ownerName'] ?? m['owner_name'] ?? 'الإدارة'}',
        ownerAccount: toI(m['ownerAccount'] ?? m['owner_account'] ?? 70836),
        active: m['active'] ?? true,
        categories: ((m['categories'] ?? const []) as List)
            .map((e) => WifiCategory.fromMap(Map<String, dynamic>.from(e)))
            .toList(),
      );

  Json toMap() => {
        'id': id,
        'number': number,
        'name': name,
        'location': location,
        'phone': phone,
        'ownerId': ownerId,
        'ownerName': ownerName,
        'ownerAccount': ownerAccount,
        'active': active,
        'categories': categories.map((e) => e.toMap()).toList(),
      };
}

/// كرت واي فاي في المخزون
class WifiCardItem {
  final String id;
  final String networkId;
  final String networkName;
  final String ownerId;
  final String categoryId;
  final String categoryName;
  final double price;
  final String code;
  final bool sold;
  final String? soldTo;
  final String? soldToName;
  final DateTime? soldAt;

  WifiCardItem({
    required this.id,
    required this.networkId,
    required this.networkName,
    required this.ownerId,
    required this.categoryId,
    required this.categoryName,
    required this.price,
    required this.code,
    required this.sold,
    this.soldTo,
    this.soldToName,
    this.soldAt,
  });

  factory WifiCardItem.fromMap(Json m) => WifiCardItem(
        id: '${m['id'] ?? ''}',
        networkId: '${m['networkId'] ?? m['network_id'] ?? ''}',
        networkName: '${m['networkName'] ?? m['network_name'] ?? ''}',
        ownerId: '${m['ownerId'] ?? m['owner_id'] ?? ''}',
        categoryId: '${m['categoryId'] ?? m['category_id'] ?? ''}',
        categoryName: '${m['categoryName'] ?? m['category_name'] ?? ''}',
        price: toD(m['price']),
        code: '${m['code'] ?? ''}',
        sold: m['sold'] == true,
        soldTo: m['soldTo']?.toString(),
        soldToName: m['soldToName']?.toString(),
        soldAt: parseDate(m['soldAt']),
      );

  Json toMap() => {
        'id': id,
        'networkId': networkId,
        'networkName': networkName,
        'ownerId': ownerId,
        'categoryId': categoryId,
        'categoryName': categoryName,
        'price': price,
        'code': code,
        'sold': sold,
        'soldTo': soldTo,
        'soldToName': soldToName,
        'soldAt': soldAt?.toIso8601String(),
      };
}

/// منتج (لعبة أو برنامج أو بطاقة إلكترونية)
class Product {
  final String id;
  final String kind; // game | app
  final String name;
  final int color;
  final String idLabel;
  final String serviceCode; // كود الخدمة في بوابة صنعاء كاش (gameswcards)
  final bool active;
  final int order;

  Product({
    required this.id,
    required this.kind,
    required this.name,
    required this.color,
    required this.idLabel,
    this.serviceCode = '',
    required this.active,
    required this.order,
  });

  factory Product.fromMap(Json m) => Product(
        id: '${m['id'] ?? ''}',
        kind: '${m['kind'] ?? 'game'}',
        name: '${m['name'] ?? ''}',
        color: toI(m['color'] ?? 0xFF1E7B65),
        idLabel: '${m['idLabel'] ?? m['id_label'] ?? 'رقم الحساب / ID'}',
        serviceCode: '${m['serviceCode'] ?? m['service_code'] ?? ''}',
        active: m['active'] ?? true,
        order: toI(m['order'] ?? m['sort_order']),
      );

  Json toMap() => {
        'id': id,
        'kind': kind,
        'name': name,
        'color': color,
        'idLabel': idLabel,
        'serviceCode': serviceCode,
        'active': active,
        'order': order,
      };
}

/// عرض/فئة شحن داخل منتج
class Offer {
  final String id;
  final String productId;
  final String title;
  final String note;
  final double price; // بالريال
  final double priceUsd;
  final String operatorCode; // كود الفئة الموحد uniqcode في gameswcards
  final double costPrice; // سعر التكلفة في صنعاء كاش
  final bool active;

  Offer({
    required this.id,
    required this.productId,
    required this.title,
    required this.note,
    required this.price,
    required this.priceUsd,
    this.operatorCode = '',
    this.costPrice = 0,
    required this.active,
  });

  factory Offer.fromMap(Json m) => Offer(
        id: '${m['id'] ?? ''}',
        productId: '${m['productId'] ?? m['product_id'] ?? ''}',
        title: '${m['title'] ?? ''}',
        note: '${m['note'] ?? ''}',
        price: toD(m['price']),
        priceUsd: toD(m['priceUsd'] ?? m['price_usd']),
        operatorCode: '${m['operatorCode'] ?? m['operator_code'] ?? ''}',
        costPrice: toD(m['costPrice'] ?? m['cost_price']),
        active: m['active'] ?? true,
      );

  Json toMap() => {
        'id': id,
        'productId': productId,
        'title': title,
        'note': note,
        'price': price,
        'priceUsd': priceUsd,
        'operatorCode': operatorCode,
        'costPrice': costPrice,
        'active': active,
      };
}

/// عملية مالية
class Txn {
  final String id;
  final String userId;
  final String userName;
  final String userPhone;
  final int accountNumber;
  final String? parentId;
  final String type;
  final String status;
  final String title;
  final String target;
  final double amount;
  final double charged;
  final double commission;
  final double balanceAfter;
  final String note;
  final String adminNote;
  final String? cardCode;
  final Json details;
  final DateTime? createdAt;
  final String region;
  final String currency;
  final String gatewayRegion;
  final String accountRegion;
  final double originalAmount;
  final double gatewayAmount;
  final double conversionRate;
  final double costAmount;
  final double sanaacashCost;
  final double bankFee;
  final String costSource;
  final double profitAmount;
  final double netProfit;

  Txn({
    required this.id,
    required this.userId,
    required this.userName,
    this.userPhone = '',
    required this.accountNumber,
    required this.parentId,
    required this.type,
    required this.status,
    required this.title,
    required this.target,
    required this.amount,
    required this.charged,
    required this.commission,
    required this.balanceAfter,
    required this.note,
    required this.adminNote,
    required this.cardCode,
    required this.details,
    required this.createdAt,
    this.region = 'north',
    this.currency = 'old_yer',
    this.gatewayRegion = '',
    this.accountRegion = '',
    this.originalAmount = 0,
    this.gatewayAmount = 0,
    this.conversionRate = 1,
    this.costAmount = 0,
    this.sanaacashCost = 0,
    this.bankFee = 0,
    this.costSource = '',
    this.profitAmount = 0,
    this.netProfit = 0,
  });

  bool get isCredit => TxnTypes.isCredit(type);

  factory Txn.fromMap(Json m) {
    final det = Map<String, dynamic>.from(m['details'] ?? const {});
    final reg = '${m['region'] ?? det['region'] ?? 'north'}';
    final amt = toD(m['amount']);
    final gwReg = '${m['gateway_region'] ?? m['gatewayRegion'] ?? det['gateway_region'] ?? reg}';
    final accReg = '${m['account_region'] ?? m['accountRegion'] ?? det['account_region'] ?? reg}';
    final orig = toD(m['original_amount'] ?? m['originalAmount'] ?? det['original_amount'] ?? amt);
    final gwAmt = toD(m['gateway_amount'] ?? m['gatewayAmount'] ?? det['gateway_amount'] ?? amt);
    final rate = toD(m['conversion_rate'] ?? m['conversionRate'] ?? det['conversion_rate'] ?? 1);
    return Txn(
      id: '${m['id'] ?? ''}',
      userId: '${m['userId'] ?? m['user_id'] ?? ''}',
      userName: '${m['userName'] ?? m['user_name'] ?? ''}',
      userPhone: '${m['userPhone'] ?? m['user_phone'] ?? ''}',
      accountNumber: toI(m['accountNumber'] ?? m['account_number']),
      parentId: (m['parentId'] ?? m['parent_id'])?.toString(),
      type: '${m['type'] ?? ''}',
      status: '${m['status'] ?? TxnStatus.success}',
      title: '${m['title'] ?? ''}',
      target: '${m['target'] ?? ''}',
      amount: amt,
      charged: toD(m['charged']),
      commission: toD(m['commission']),
      balanceAfter: toD(m['balanceAfter'] ?? m['balance_after']),
      note: '${m['note'] ?? ''}',
      adminNote: '${m['adminNote'] ?? m['admin_note'] ?? ''}',
      cardCode: (m['cardCode'] ?? m['card_code'])?.toString(),
      details: det,
      createdAt: parseDate(m['createdAt'] ?? m['created_at']),
      region: reg,
      currency: '${m['currency'] ?? det['currency'] ?? 'old_yer'}',
      gatewayRegion: gwReg,
      accountRegion: accReg,
      originalAmount: orig > 0 ? orig : amt,
      gatewayAmount: gwAmt > 0 ? gwAmt : amt,
      conversionRate: rate > 0 ? rate : 1,
      costAmount: toD(m['cost_amount'] ?? m['costAmount']),
      sanaacashCost: toD(m['sanaacash_cost'] ?? m['sanaacashCost'] ?? det['sanaacash_cost']),
      bankFee: toD(m['bank_fee'] ?? m['bankFee'] ?? det['bank_fee']),
      costSource: '${m['cost_source'] ?? m['costSource'] ?? det['cost_source'] ?? ''}',
      profitAmount: toD(m['profit_amount'] ?? m['profitAmount']),
      netProfit: toD(m['net_profit'] ?? m['netProfit']),
    );
  }

  Json toMap() => {
        'id': id,
        'userId': userId,
        'userName': userName,
        'userPhone': userPhone,
        'accountNumber': accountNumber,
        'parentId': parentId,
        'type': type,
        'status': status,
        'title': title,
        'target': target,
        'amount': amount,
        'charged': charged,
        'commission': commission,
        'balanceAfter': balanceAfter,
        'note': note,
        'adminNote': adminNote,
        'cardCode': cardCode,
        'details': details,
        'region': region,
        'currency': currency,
        'gatewayRegion': gatewayRegion,
        'accountRegion': accountRegion,
        'originalAmount': originalAmount,
        'gatewayAmount': gatewayAmount,
        'conversionRate': conversionRate,
        'costAmount': costAmount,
        'sanaacashCost': sanaacashCost,
        'bankFee': bankFee,
        'costSource': costSource,
        'profitAmount': profitAmount,
        'netProfit': netProfit,
        'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
      };
}

/// طريقة تغذية (كريمي، جوالي، ...)
class PaymentMethod {
  final String id;
  final String name;
  final String description;
  final String account;
  final int color;
  final bool active;
  final bool autoMode;
  final int order;

  PaymentMethod({
    required this.id,
    required this.name,
    required this.description,
    required this.account,
    required this.color,
    required this.active,
    this.autoMode = false,
    required this.order,
  });

  factory PaymentMethod.fromMap(Json m) => PaymentMethod(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        description: '${m['description'] ?? ''}',
        account: '${m['account'] ?? ''}',
        color: toI(m['color'] ?? 0xFF5E35B1),
        active: m['active'] ?? true,
        autoMode: m['autoMode'] == true || m['auto_mode'] == true,
        order: toI(m['order'] ?? m['sort_order']),
      );

  Json toMap() => {
        'id': id,
        'name': name,
        'description': description,
        'account': account,
        'color': color,
        'active': active,
        'autoMode': autoMode,
        'order': order,
      };
}

/// طلب تغذية حساب
class DepositRequest {
  final String id;
  final int requestNumber;
  final String userId;
  final String userName;
  final int accountNumber;
  final String methodId;
  final String methodName;
  final String methodType; // 'transfer' | 'bank_deposit' | 'manual'
  final double amount;
  final String currency; // 'YER' | 'SAR' | 'USD'
  final String reference;
  final String transferNumber;
  final String senderName;
  final String senderPhone;
  final String? bankId;
  final String bankName;
  final String? bankAccountId;
  final String bankAccountNumber;
  final String? exchangeCompanyId;
  final String exchangeCompanyName;
  final String? receiverId;
  final String receiverName;
  final String receiverPhone;
  final String receiptPath;
  final String receiptUrl;
  final String userNote;
  final String status;
  final String adminNote;
  final String rejectionReason;
  final String? reviewedBy;
  final String reviewedByName;
  final DateTime? reviewedAt;
  final String? txnId;
  final DateTime? createdAt;

  DepositRequest({
    required this.id,
    this.requestNumber = 0,
    required this.userId,
    required this.userName,
    required this.accountNumber,
    required this.methodId,
    required this.methodName,
    this.methodType = 'manual',
    required this.amount,
    this.currency = 'YER',
    required this.reference,
    this.transferNumber = '',
    required this.senderName,
    this.senderPhone = '',
    this.bankId,
    this.bankName = '',
    this.bankAccountId,
    this.bankAccountNumber = '',
    this.exchangeCompanyId,
    this.exchangeCompanyName = '',
    this.receiverId,
    this.receiverName = '',
    this.receiverPhone = '',
    this.receiptPath = '',
    this.receiptUrl = '',
    this.userNote = '',
    required this.status,
    required this.adminNote,
    this.rejectionReason = '',
    this.reviewedBy,
    this.reviewedByName = '',
    this.reviewedAt,
    this.txnId,
    required this.createdAt,
  });

  String get displayNumber =>
      requestNumber > 0 ? '#$requestNumber' : '#${id.substring(0, id.length > 6 ? 6 : id.length)}';

  String get methodLabel => switch (methodType) {
        'transfer' => 'حوالة مالية',
        'bank_deposit' => 'إيداع بنكي',
        _ => methodName,
      };

  factory DepositRequest.fromMap(Json m) => DepositRequest(
        id: '${m['id'] ?? ''}',
        requestNumber: toI(m['requestNumber'] ?? m['request_number']),
        userId: '${m['userId'] ?? m['user_id'] ?? ''}',
        userName: '${m['userName'] ?? m['user_name'] ?? ''}',
        accountNumber: toI(m['accountNumber'] ?? m['account_number']),
        methodId: '${m['methodId'] ?? m['method_id'] ?? ''}',
        methodName: '${m['methodName'] ?? m['method_name'] ?? ''}',
        methodType: '${m['methodType'] ?? m['method_type'] ?? 'manual'}',
        amount: toD(m['amount']),
        currency: '${m['currency'] ?? 'YER'}',
        reference: '${m['reference'] ?? ''}',
        transferNumber: '${m['transferNumber'] ?? m['transfer_number'] ?? m['reference'] ?? ''}',
        senderName: '${m['senderName'] ?? m['sender_name'] ?? ''}',
        senderPhone: '${m['senderPhone'] ?? m['sender_phone'] ?? ''}',
        bankId: (m['bankId'] ?? m['bank_id'])?.toString(),
        bankName: '${m['bankName'] ?? m['bank_name'] ?? ''}',
        bankAccountId: (m['bankAccountId'] ?? m['bank_account_id'])?.toString(),
        bankAccountNumber: '${m['bankAccountNumber'] ?? m['bank_account_number'] ?? ''}',
        exchangeCompanyId: (m['exchangeCompanyId'] ?? m['exchange_company_id'])?.toString(),
        exchangeCompanyName: '${m['exchangeCompanyName'] ?? m['exchange_company_name'] ?? ''}',
        receiverId: (m['receiverId'] ?? m['receiver_id'])?.toString(),
        receiverName: '${m['receiverName'] ?? m['receiver_name'] ?? ''}',
        receiverPhone: '${m['receiverPhone'] ?? m['receiver_phone'] ?? ''}',
        receiptPath: '${m['receiptPath'] ?? m['receipt_path'] ?? ''}',
        receiptUrl: '${m['receiptUrl'] ?? m['receipt_url'] ?? ''}',
        userNote: '${m['userNote'] ?? m['user_note'] ?? ''}',
        status: '${m['status'] ?? TxnStatus.pending}',
        adminNote: '${m['adminNote'] ?? m['admin_note'] ?? ''}',
        rejectionReason: '${m['rejectionReason'] ?? m['rejection_reason'] ?? m['admin_note'] ?? ''}',
        reviewedBy: (m['reviewedBy'] ?? m['reviewed_by'])?.toString(),
        reviewedByName: '${m['reviewedByName'] ?? m['reviewed_by_name'] ?? ''}',
        reviewedAt: parseDate(m['reviewedAt'] ?? m['reviewed_at']),
        txnId: (m['txnId'] ?? m['txn_id'])?.toString(),
        createdAt: parseDate(m['createdAt'] ?? m['created_at']),
      );

  Json toMap() => {
        'id': id,
        'requestNumber': requestNumber,
        'userId': userId,
        'userName': userName,
        'accountNumber': accountNumber,
        'methodId': methodId,
        'methodName': methodName,
        'methodType': methodType,
        'amount': amount,
        'currency': currency,
        'reference': reference,
        'transferNumber': transferNumber,
        'senderName': senderName,
        'senderPhone': senderPhone,
        'bankId': bankId,
        'bankName': bankName,
        'bankAccountId': bankAccountId,
        'bankAccountNumber': bankAccountNumber,
        'exchangeCompanyId': exchangeCompanyId,
        'exchangeCompanyName': exchangeCompanyName,
        'receiverId': receiverId,
        'receiverName': receiverName,
        'receiverPhone': receiverPhone,
        'receiptPath': receiptPath,
        'receiptUrl': receiptUrl,
        'userNote': userNote,
        'status': status,
        'adminNote': adminNote,
        'rejectionReason': rejectionReason,
        'reviewedBy': reviewedBy,
        'reviewedByName': reviewedByName,
        'reviewedAt': reviewedAt?.toIso8601String(),
        'txnId': txnId,
        'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
      };
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final String target;
  final DateTime? createdAt;

  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.target,
    required this.createdAt,
  });

  factory AppNotification.fromMap(Json m) => AppNotification(
        id: '${m['id'] ?? ''}',
        title: '${m['title'] ?? ''}',
        body: '${m['body'] ?? ''}',
        target: '${m['target'] ?? 'all'}',
        createdAt: parseDate(m['createdAt'] ?? m['created_at']),
      );

  Json toMap() => {
        'id': id,
        'title': title,
        'body': body,
        'target': target,
        'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
      };
}

class ChatThread {
  final String userId;
  final String userName;
  final String lastMessage;
  final bool unreadAdmin;
  final bool unreadUser;
  final DateTime? updatedAt;

  ChatThread({
    required this.userId,
    required this.userName,
    required this.lastMessage,
    required this.unreadAdmin,
    required this.unreadUser,
    required this.updatedAt,
  });

  factory ChatThread.fromMap(Json m) => ChatThread(
        userId: '${m['userId'] ?? m['user_id'] ?? ''}',
        userName: '${m['userName'] ?? m['user_name'] ?? ''}',
        lastMessage: '${m['lastMessage'] ?? m['last_message'] ?? ''}',
        unreadAdmin: (m['unreadAdmin'] ?? m['unread_admin']) == true,
        unreadUser: (m['unreadUser'] ?? m['unread_user']) == true,
        updatedAt: parseDate(m['updatedAt'] ?? m['updated_at']),
      );

  Json toMap() => {
        'userId': userId,
        'userName': userName,
        'lastMessage': lastMessage,
        'unreadAdmin': unreadAdmin,
        'unreadUser': unreadUser,
        'updatedAt': (updatedAt ?? DateTime.now()).toIso8601String(),
      };
}

class ChatMessage {
  final String id;
  final String userId;
  final String text;
  final bool fromAdmin;
  final String senderName;
  final DateTime? createdAt;

  ChatMessage({
    required this.id,
    required this.userId,
    required this.text,
    required this.fromAdmin,
    required this.senderName,
    required this.createdAt,
  });

  factory ChatMessage.fromMap(Json m) => ChatMessage(
        id: '${m['id'] ?? ''}',
        userId: '${m['userId'] ?? m['user_id'] ?? ''}',
        text: '${m['text'] ?? ''}',
        fromAdmin: (m['fromAdmin'] ?? m['from_admin']) == true,
        senderName: '${m['senderName'] ?? m['sender_name'] ?? ''}',
        createdAt: parseDate(m['createdAt'] ?? m['created_at']),
      );

  Json toMap() => {
        'id': id,
        'userId': userId,
        'text': text,
        'fromAdmin': fromAdmin,
        'senderName': senderName,
        'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
      };
}

/// حساب في الدفتر المحاسبي
class LedgerAccount {
  final String id;
  final String userId;
  final String name;
  final String phone;
  final String category;
  final double balance; // موجب = لكم، سالب = عليكم
  final DateTime? updatedAt;

  LedgerAccount({
    required this.id,
    required this.userId,
    required this.name,
    required this.phone,
    required this.category,
    required this.balance,
    required this.updatedAt,
  });

  factory LedgerAccount.fromMap(Json m) => LedgerAccount(
        id: '${m['id'] ?? ''}',
        userId: '${m['userId'] ?? m['user_id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        phone: '${m['phone'] ?? ''}',
        category: '${m['category'] ?? 'عام'}',
        balance: toD(m['balance']),
        updatedAt: parseDate(m['updatedAt'] ?? m['updated_at']),
      );

  Json toMap() => {
        'id': id,
        'userId': userId,
        'name': name,
        'phone': phone,
        'category': category,
        'balance': balance,
        'updatedAt': (updatedAt ?? DateTime.now()).toIso8601String(),
      };
}

class LedgerEntry {
  final String id;
  final String accountId;
  final String userId;
  final bool isCredit;
  final double amount;
  final String note;
  final DateTime? createdAt;

  LedgerEntry({
    required this.id,
    required this.accountId,
    required this.userId,
    required this.isCredit,
    required this.amount,
    required this.note,
    required this.createdAt,
  });

  factory LedgerEntry.fromMap(Json m) => LedgerEntry(
        id: '${m['id'] ?? ''}',
        accountId: '${m['accountId'] ?? m['account_id'] ?? ''}',
        userId: '${m['userId'] ?? m['user_id'] ?? ''}',
        isCredit: (m['isCredit'] ?? m['is_credit']) ?? true,
        amount: toD(m['amount']),
        note: '${m['note'] ?? ''}',
        createdAt: parseDate(m['createdAt'] ?? m['created_at']),
      );

  Json toMap() => {
        'id': id,
        'accountId': accountId,
        'userId': userId,
        'isCredit': isCredit,
        'amount': amount,
        'note': note,
        'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
      };
}

/// بنر / إعلان ترويجي في الشاشة الرئيسية
class AdBanner {
  final String id;
  final String title;
  final String subtitle;
  final String badge;
  final int color;
  final String imageUrl;
  final String targetType; // none | topup | wifi | deposit | games | whatsapp
  final bool active;

  const AdBanner({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.badge = '',
    this.color = 0xFF4E406E,
    this.imageUrl = '',
    this.targetType = 'none',
    this.active = true,
  });

  factory AdBanner.fromMap(Json m) => AdBanner(
        id: '${m['id'] ?? 'ad_${DateTime.now().microsecondsSinceEpoch}'}',
        title: '${m['title'] ?? ''}',
        subtitle: '${m['subtitle'] ?? ''}',
        badge: '${m['badge'] ?? ''}',
        color: toI(m['color'] ?? 0xFF4E406E),
        imageUrl: '${m['imageUrl'] ?? m['image_url'] ?? ''}',
        targetType: '${m['targetType'] ?? m['target_type'] ?? 'none'}',
        active: m['active'] ?? true,
      );

  Json toMap() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'badge': badge,
        'color': color,
        'imageUrl': imageUrl,
        'targetType': targetType,
        'active': active,
      };
}

/// إعدادات التطبيق العامة
class AppSettings {
  final String appName;
  final String marquee;
  final String supportPhone;
  final String whatsapp;
  final String managerName;
  final String managerPhone;
  final String rechargeManagerName;
  final String rechargeWhatsapp;
  final String whatsappManagerName;
  final String supportManagerName;
  final double usdRate;
  final double transferFee;
  final double minTransfer;
  final List<String> banners;
  final List<AdBanner> ads;
  final bool maintenance;
  final String defaultAccountRegion;

  AppSettings({
    required this.appName,
    required this.marquee,
    required this.supportPhone,
    required this.whatsapp,
    this.managerName = 'المدير العام',
    this.managerPhone = '715332877',
    this.rechargeManagerName = 'مسؤول الشحن والتغذية',
    this.rechargeWhatsapp = '715332877',
    this.whatsappManagerName = 'مسؤول الواتس والتوثيق',
    this.supportManagerName = 'مسؤول الدعم الفني',
    required this.usdRate,
    required this.transferFee,
    required this.minTransfer,
    required this.banners,
    this.ads = const [],
    required this.maintenance,
    this.defaultAccountRegion = 'north',
  });

  static List<AdBanner> _adsFromLegacyBanners(List<String> list) {
    const palette = [0xFF4E406E, 0xFF00796B, 0xFF1565C0, 0xFFC2185B];
    const badges = ['تغذية فورية ⚡', 'خدمة سريعة 🚀', 'عرض خاص 🔥', 'جديد ✨'];
    return [
      for (var i = 0; i < list.length; i++)
        AdBanner(
          id: 'ad_legacy_$i',
          title: list[i],
          subtitle: list[i].contains('كريمي') || list[i].contains('تغذ')
              ? 'اضغط هنا لتغذية رصيدك عبر الكريمي والمحافظ'
              : 'اضغط للانتقال السريع إلى الخدمة وتنفيذ عملياتك فوراً',
          badge: badges[i % badges.length],
          color: palette[i % palette.length],
          targetType: list[i].contains('كريمي') || list[i].contains('تغذ')
              ? 'deposit'
              : (list[i].contains('باقات') || list[i].contains('تسديد')
                  ? 'topup'
                  : (list[i].contains('واي') || list[i].contains('كروت')
                      ? 'wifi'
                      : 'none')),
          active: true,
        ),
    ];
  }

  AppSettings copyWith({
    String? appName,
    String? marquee,
    String? supportPhone,
    String? whatsapp,
    String? managerName,
    String? managerPhone,
    String? rechargeManagerName,
    String? rechargeWhatsapp,
    String? whatsappManagerName,
    String? supportManagerName,
    double? usdRate,
    double? transferFee,
    double? minTransfer,
    List<String>? banners,
    List<AdBanner>? ads,
    bool? maintenance,
    String? defaultAccountRegion,
  }) =>
      AppSettings(
        appName: appName ?? this.appName,
        marquee: marquee ?? this.marquee,
        supportPhone: supportPhone ?? this.supportPhone,
        whatsapp: whatsapp ?? this.whatsapp,
        managerName: managerName ?? this.managerName,
        managerPhone: managerPhone ?? this.managerPhone,
        rechargeManagerName: rechargeManagerName ?? this.rechargeManagerName,
        rechargeWhatsapp: rechargeWhatsapp ?? this.rechargeWhatsapp,
        whatsappManagerName: whatsappManagerName ?? this.whatsappManagerName,
        supportManagerName: supportManagerName ?? this.supportManagerName,
        usdRate: usdRate ?? this.usdRate,
        transferFee: transferFee ?? this.transferFee,
        minTransfer: minTransfer ?? this.minTransfer,
        banners: banners ?? this.banners,
        ads: ads ?? this.ads,
        maintenance: maintenance ?? this.maintenance,
        defaultAccountRegion: defaultAccountRegion ?? this.defaultAccountRegion,
      );

  factory AppSettings.fromMap(Json? m) {
    m ??= {};
    final fallbackBanners = List<String>.from(m['banners'] ??
        const [
          'تعليمات تغذيه عبر كريمي جوال',
          'تسديد فوري وتلقائي لجميع باقات الإنترنت والاتصالات اليمنية',
        ]);
    final adsList = (m['ads'] is List)
        ? (m['ads'] as List)
            .whereType<Map>()
            .map((e) => AdBanner.fromMap(Map<String, dynamic>.from(e)))
            .toList()
        : _adsFromLegacyBanners(fallbackBanners);
    final wa = '${m['whatsapp'] ?? '715332877'}';
    final sp = '${m['supportPhone'] ?? wa}';

    return AppSettings(
      appName: m['appName'] ?? 'اليوسفي نت',
      marquee: m['marquee'] ??
          'كروت شبكات الواي فاي متوفرة في التطبيق لأكثر من 1300 شبكة من مختلف محافظات اليمن. للبحث عن شبكات منطقتك، ادخل كبينة WIFI',
      supportPhone: sp,
      whatsapp: wa,
      managerName: '${m['managerName'] ?? 'المدير العام'}',
      managerPhone: '${m['managerPhone'] ?? wa}',
      rechargeManagerName: '${m['rechargeManagerName'] ?? 'مسؤول الشحن والتغذية'}',
      rechargeWhatsapp: '${m['rechargeWhatsapp'] ?? wa}',
      whatsappManagerName: '${m['whatsappManagerName'] ?? 'مسؤول الواتس والتوثيق'}',
      supportManagerName: '${m['supportManagerName'] ?? 'مسؤول الدعم الفني'}',
      usdRate: toD(m['usdRate'] ?? 534),
      transferFee: toD(m['transferFee'] ?? 0),
      minTransfer: toD(m['minTransfer'] ?? 100),
      banners: fallbackBanners,
      ads: adsList,
      maintenance: m['maintenance'] ?? false,
      defaultAccountRegion:
          '${m['defaultAccountRegion'] ?? 'north'}' == 'south'
              ? 'south'
              : 'north',
    );
  }

  Json toMap() {
    final syncedBanners = ads.isEmpty && banners.isNotEmpty
        ? banners
        : ads.where((a) => a.active).map((a) => a.title).toList();
    return {
      'appName': appName,
      'marquee': marquee,
      'supportPhone': supportPhone,
      'whatsapp': whatsapp,
      'managerName': managerName,
      'managerPhone': managerPhone,
      'rechargeManagerName': rechargeManagerName,
      'rechargeWhatsapp': rechargeWhatsapp,
      'whatsappManagerName': whatsappManagerName,
      'supportManagerName': supportManagerName,
      'usdRate': usdRate,
      'transferFee': transferFee,
      'minTransfer': minTransfer,
      'banners': syncedBanners,
      'ads': ads.map((e) => e.toMap()).toList(),
      'maintenance': maintenance,
      'defaultAccountRegion': defaultAccountRegion,
    };
  }
}

/// سجل عملية في بوابة صنعاء كاش (SanaaCash API)
class SanaaCashTxn {
  final String transId;
  final String? txnId;
  final String userId;
  final String service;
  final String action;
  final String mobile;
  final double amount;
  final double charged;
  final String operatorCode;
  final String gatewayProfile;
  final String status;
  final String resultCode;
  final String resultDesc;
  final int isDone;
  final int isBan;
  final String externalSeq;
  final String cardNumber;
  final String cardPassword;
  final bool refunded;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  SanaaCashTxn({
    required this.transId,
    this.txnId,
    required this.userId,
    required this.service,
    this.action = 'bill',
    required this.mobile,
    required this.amount,
    required this.charged,
    this.operatorCode = '',
    this.gatewayProfile = 'default',
    required this.status,
    this.resultCode = '',
    this.resultDesc = '',
    this.isDone = 0,
    this.isBan = 0,
    this.externalSeq = '',
    this.cardNumber = '',
    this.cardPassword = '',
    this.refunded = false,
    this.createdAt,
    this.updatedAt,
  });

  factory SanaaCashTxn.fromMap(Json m) => SanaaCashTxn(
        transId: '${m['trans_id'] ?? m['transId'] ?? ''}',
        txnId: (m['txn_id'] ?? m['txnId'])?.toString(),
        userId: '${m['user_id'] ?? m['userId'] ?? ''}',
        service: '${m['service'] ?? ''}',
        action: '${m['action'] ?? 'bill'}',
        mobile: '${m['mobile'] ?? ''}',
        amount: toD(m['amount']),
        charged: toD(m['charged']),
        operatorCode: '${m['operator_code'] ?? m['operatorCode'] ?? ''}',
        gatewayProfile: '${m['gateway_profile'] ?? m['gatewayProfile'] ?? 'default'}',
        status: '${m['status'] ?? TxnStatus.pending}',
        resultCode: '${m['result_code'] ?? m['resultCode'] ?? ''}',
        resultDesc: '${m['result_desc'] ?? m['resultDesc'] ?? ''}',
        isDone: toI(m['is_done'] ?? m['isDone']),
        isBan: toI(m['is_ban'] ?? m['isBan']),
        externalSeq: '${m['external_seq'] ?? m['externalSeq'] ?? ''}',
        cardNumber: '${m['card_number'] ?? m['cardNumber'] ?? ''}',
        cardPassword: '${m['card_password'] ?? m['cardPassword'] ?? ''}',
        refunded: m['refunded'] == true,
        createdAt: parseDate(m['created_at'] ?? m['createdAt']),
        updatedAt: parseDate(m['updated_at'] ?? m['updatedAt']),
      );
}

/// إعدادات طرق التغذية اليدوية (حوالة مالية / إيداع بنكي)
class DepositMethodSetting {
  final String id; // 'transfer' | 'bank_deposit'
  final String name;
  final String description;
  final bool active;
  final bool requiresReceipt;
  final int sortOrder;

  DepositMethodSetting({
    required this.id,
    required this.name,
    this.description = '',
    this.active = true,
    this.requiresReceipt = true,
    this.sortOrder = 0,
  });

  factory DepositMethodSetting.fromMap(Json m) => DepositMethodSetting(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        description: '${m['description'] ?? ''}',
        active: m['active'] != false,
        requiresReceipt: m['requires_receipt'] != false &&
            m['requiresReceipt'] != false,
        sortOrder: toI(m['sort_order'] ?? m['sortOrder']),
      );

  Json toMap() => {
        'id': id,
        'name': name,
        'description': description,
        'active': active,
        'requires_receipt': requiresReceipt,
        'sort_order': sortOrder,
      };
}

/// بنك معتمد للإيداع البنكي
class DepositBank {
  final String id;
  final String name;
  final String shortCode;
  final String specialNumber;
  final String note;
  final bool active;
  final int sortOrder;

  DepositBank({
    required this.id,
    required this.name,
    this.shortCode = '',
    this.specialNumber = '',
    this.note = '',
    this.active = true,
    this.sortOrder = 0,
  });

  factory DepositBank.fromMap(Json m) => DepositBank(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        shortCode: '${m['short_code'] ?? m['shortCode'] ?? ''}',
        specialNumber: '${m['special_number'] ?? m['specialNumber'] ?? ''}',
        note: '${m['note'] ?? ''}',
        active: m['active'] != false,
        sortOrder: toI(m['sort_order'] ?? m['sortOrder']),
      );

  Json toMap() => {
        if (id.isNotEmpty) 'id': id,
        'name': name,
        'short_code': shortCode,
        'special_number': specialNumber,
        'note': note,
        'active': active,
        'sort_order': sortOrder,
      };
}

/// حساب بنكي تابع لبنك معتمد (يدعم تعدد العملات YER / SAR / USD)
class DepositBankAccount {
  final String id;
  final String bankId;
  final String accountNumber;
  final String accountName;
  final String currency; // 'YER' | 'SAR' | 'USD'
  final String currencyLabel;
  final String accountRegion; // 'all' | 'south' | 'north'
  final String branch;
  final bool active;
  final int sortOrder;

  DepositBankAccount({
    required this.id,
    required this.bankId,
    required this.accountNumber,
    required this.accountName,
    this.currency = 'YER',
    this.currencyLabel = 'ريال يمني (YER)',
    this.accountRegion = 'all',
    this.branch = '',
    this.active = true,
    this.sortOrder = 0,
  });

  factory DepositBankAccount.fromMap(Json m) => DepositBankAccount(
        id: '${m['id'] ?? ''}',
        bankId: '${m['bank_id'] ?? m['bankId'] ?? ''}',
        accountNumber: '${m['account_number'] ?? m['accountNumber'] ?? ''}',
        accountName: '${m['account_name'] ?? m['accountName'] ?? ''}',
        currency: '${m['currency'] ?? 'YER'}',
        currencyLabel: '${m['currency_label'] ?? m['currencyLabel'] ?? m['currency'] ?? 'YER'}',
        accountRegion: '${m['account_region'] ?? m['accountRegion'] ?? 'all'}',
        branch: '${m['branch'] ?? ''}',
        active: m['active'] != false,
        sortOrder: toI(m['sort_order'] ?? m['sortOrder']),
      );

  Json toMap() => {
        if (id.isNotEmpty) 'id': id,
        'bank_id': bankId,
        'account_number': accountNumber,
        'account_name': accountName,
        'currency': currency,
        'currency_label': currencyLabel,
        'account_region': accountRegion,
        'branch': branch,
        'active': active,
        'sort_order': sortOrder,
      };
}

/// شركة صرافة معتمدة للحوالات المالية
class ExchangeCompany {
  final String id;
  final String name;
  final String phone;
  final String note;
  final bool active;
  final int sortOrder;

  ExchangeCompany({
    required this.id,
    required this.name,
    this.phone = '',
    this.note = '',
    this.active = true,
    this.sortOrder = 0,
  });

  factory ExchangeCompany.fromMap(Json m) => ExchangeCompany(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        phone: '${m['phone'] ?? ''}',
        note: '${m['note'] ?? ''}',
        active: m['active'] != false,
        sortOrder: toI(m['sort_order'] ?? m['sortOrder']),
      );

  Json toMap() => {
        if (id.isNotEmpty) 'id': id,
        'name': name,
        'phone': phone,
        'note': note,
        'active': active,
        'sort_order': sortOrder,
      };
}

/// مستلم حوالات مالية
class TransferReceiver {
  final String id;
  final String fullName;
  final String phone;
  final String phoneAlt;
  final String city;
  final String note;
  final bool isDefault;
  final bool active;
  final int sortOrder;

  TransferReceiver({
    required this.id,
    required this.fullName,
    required this.phone,
    this.phoneAlt = '',
    this.city = '',
    this.note = '',
    this.isDefault = false,
    this.active = true,
    this.sortOrder = 0,
  });

  List<String> get phones => [
        if (phone.trim().isNotEmpty) phone.trim(),
        if (phoneAlt.trim().isNotEmpty && phoneAlt.trim() != phone.trim())
          phoneAlt.trim(),
      ];

  factory TransferReceiver.fromMap(Json m) => TransferReceiver(
        id: '${m['id'] ?? ''}',
        fullName: '${m['full_name'] ?? m['fullName'] ?? ''}',
        phone: '${m['phone'] ?? ''}',
        phoneAlt: '${m['phone_alt'] ?? m['phoneAlt'] ?? ''}',
        city: '${m['city'] ?? ''}',
        note: '${m['note'] ?? ''}',
        isDefault: m['is_default'] == true || m['isDefault'] == true,
        active: m['active'] != false,
        sortOrder: toI(m['sort_order'] ?? m['sortOrder']),
      );

  Json toMap() => {
        if (id.isNotEmpty) 'id': id,
        'full_name': fullName,
        'phone': phone,
        'phone_alt': phoneAlt,
        'city': city,
        'note': note,
        'is_default': isDefault,
        'active': active,
        'sort_order': sortOrder,
      };
}

/// سجل تدقيق العمليات الإدارية والحساسة
class AdminAuditLog {
  final String id;
  final String? actorId;
  final String actorName;
  final String action;
  final String entityType;
  final String entityId;
  final Json oldValue;
  final Json newValue;
  final String note;
  final DateTime? createdAt;

  AdminAuditLog({
    required this.id,
    this.actorId,
    required this.actorName,
    required this.action,
    required this.entityType,
    required this.entityId,
    this.oldValue = const {},
    this.newValue = const {},
    this.note = '',
    this.createdAt,
  });

  factory AdminAuditLog.fromMap(Json m) => AdminAuditLog(
        id: '${m['id'] ?? ''}',
        actorId: (m['actor_id'] ?? m['actorId'])?.toString(),
        actorName: '${m['actor_name'] ?? m['actorName'] ?? ''}',
        action: '${m['action'] ?? ''}',
        entityType: '${m['entity_type'] ?? m['entityType'] ?? ''}',
        entityId: '${m['entity_id'] ?? m['entityId'] ?? ''}',
        oldValue: Map<String, dynamic>.from(m['old_value'] ?? const {}),
        newValue: Map<String, dynamic>.from(m['new_value'] ?? const {}),
        note: '${m['note'] ?? ''}',
        createdAt: parseDate(m['created_at'] ?? m['createdAt']),
      );
}
