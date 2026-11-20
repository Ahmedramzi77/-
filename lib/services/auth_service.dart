import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase_config.dart';
import '../core/utils.dart';
import '../models/models.dart';
import 'db.dart';
import 'local_store.dart';

/// يدير تسجيل الدخول وبيانات المستخدم الحالي والإعدادات العامة
/// (يعمل عبر Supabase السحابي عند ربطه، أو عبر المحرك المحلي الفوري تلقائياً).
class AuthService extends ChangeNotifier {
  StreamSubscription? _authSub;
  StreamSubscription? _userSub;
  StreamSubscription? _settingsSub;
  StreamSubscription? _localSub;
  StreamSubscription? _dbUserSub;
  StreamSubscription? _dbSettingsSub;
  bool _disposed = false;

  bool loading = true;
  User? authUser;
  AppUser? user;
  AppSettings settings = AppSettings.fromMap(null);
  String? error;

  SupabaseClient get _c => SupabaseConfig.client!;
  bool get _isCloud => SupabaseConfig.isConnected;

  AuthService() {
    if (_isCloud) {
      _authSub =
          _c.auth.onAuthStateChange.listen((e) => _onSession(e.session?.user));
      _dbUserSub = Db.instance
          .refreshStream('users')
          .listen((_) => refreshProfile(silent: true));
      _dbSettingsSub = Db.instance
          .refreshStream('app_settings')
          .listen((_) => refreshSettings());
      _onSession(_c.auth.currentSession?.user);
    } else {
      _initLocal();
    }
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _initLocal() async {
    await LocalStore.instance.ensureInitialized();
    user = LocalStore.instance.currentUser;
    settings = LocalStore.instance.settings;
    loading = false;
    notifyListeners();
    _localSub = LocalStore.instance.watch(() => 0).listen((_) {
      user = LocalStore.instance.currentUser;
      settings = LocalStore.instance.settings;
      notifyListeners();
    });
  }

  static String emailOf(String phone) =>
      '${normalizePhone(phone)}@alyousifi.app';

  void _onSession(User? u) {
    if (u?.id == authUser?.id && user != null) return;
    authUser = u;
    _userSub?.cancel();
    _settingsSub?.cancel();
    if (u == null) {
      user = null;
      error = null;
      loading = false;
      _safeNotify();
      return;
    }
    loading = true;
    error = null;
    _safeNotify();

    // 1) جلب فوري عبر HTTP لتفادي تعلّق الشاشة إذا فشل WebSocket / Realtime
    Future.wait([
      refreshProfile(),
      refreshSettings(),
    ]);

    // 2) بث Realtime اختياري بالخلفية: لا يهدم الواجهة ولا يعرض خطأ عند انقطاعه
    _userSub = _c
        .from('users')
        .stream(primaryKey: ['id'])
        .eq('id', u.id)
        .listen((rows) {
      if (rows.isNotEmpty) {
        user = AppUser.fromMap(Map<String, dynamic>.from(rows.first));
        error = null;
        loading = false;
        _safeNotify();
      }
    }, onError: (_) {
      // تجاهل أخطاء Realtime المؤقتة (RealtimeSubscribeException timedOut)
    });

    _settingsSub = _c.from('app_settings').stream(primaryKey: ['id']).listen(
        (rows) {
      for (final r in rows) {
        if (r['id'] == 'app') {
          settings =
              AppSettings.fromMap(Map<String, dynamic>.from(r['data'] ?? {}));
          _safeNotify();
        }
      }
    }, onError: (_) {});
  }

  Future<void> refreshProfile({bool silent = false}) async {
    if (!_isCloud) {
      await LocalStore.instance.ensureInitialized();
      user = LocalStore.instance.currentUser;
      settings = LocalStore.instance.settings;
      loading = false;
      _safeNotify();
      return;
    }
    final u = authUser ?? _c.auth.currentUser;
    if (u == null) {
      user = null;
      loading = false;
      _safeNotify();
      return;
    }
    try {
      final row = await _c.from('users').select().eq('id', u.id).maybeSingle();
      if (row != null) {
        user = AppUser.fromMap(Map<String, dynamic>.from(row));
        error = null;
      } else {
        final r = await _c.rpc('ensure_my_profile');
        if (r is Map) {
          user = AppUser.fromMap(Map<String, dynamic>.from(r));
          error = null;
        } else if (!silent && user == null) {
          error = 'جاري تجهيز بيانات الحساب، اسحب للتحديث أو أعد الدخول';
        }
      }
    } catch (e) {
      if (!silent && user == null) {
        error = 'تعذر تحميل بيانات الحساب: ${friendlyError(e)}';
      }
    } finally {
      loading = false;
      _safeNotify();
    }
  }

  Future<void> refreshSettings() async {
    if (!_isCloud) {
      settings = LocalStore.instance.settings;
      _safeNotify();
      return;
    }
    try {
      final row =
          await _c.from('app_settings').select().eq('id', 'app').maybeSingle();
      if (row != null && row['data'] is Map) {
        settings = AppSettings.fromMap(
            Map<String, dynamic>.from(row['data'] as Map));
        _safeNotify();
      }
    } catch (_) {}
  }

  bool get isLoggedIn => _isCloud ? authUser != null : user != null;

  Future<void> signIn(String phone, String password) async {
    final clean = normalizePhone(phone);
    final cleanPass = toEnDigits(password).trim();
    if (_isCloud) {
      try {
        await _c.auth.signInWithPassword(
            email: emailOf(clean), password: password);
      } on AuthException {
        if (cleanPass != password && cleanPass.isNotEmpty) {
          await _c.auth.signInWithPassword(
              email: emailOf(clean), password: cleanPass);
          return;
        }
        rethrow;
      }
    } else {
      await LocalStore.instance.signIn(phone, cleanPass.isNotEmpty ? cleanPass : password);
      user = LocalStore.instance.currentUser;
      notifyListeners();
    }
  }

  /// إنشاء حساب عميل جديد: بيانات + صورة الهوية، ثم ينتظر موافقة الإدارة.
  Future<void> register({
    required String name,
    required String phone,
    required String password,
    required String address,
    required String activity,
    required String docType,
    required String docNumber,
    required Uint8List docBytes,
    required String docExt,
  }) async {
    if (_isCloud) {
      final res = await _c.auth.signUp(
        email: emailOf(phone),
        password: password,
        data: {
          'name': name,
          'address': address,
          'activity': activity,
          'doc_type': docType,
          'doc_number': docNumber,
        },
      );
      if (res.session == null || res.user == null) {
        throw AppException(
            'تم إنشاء الحساب لكن Supabase يطلب تأكيد البريد. أوقف "Confirm email" من إعدادات Authentication.');
      }
      final path =
          await Db.instance.uploadDoc(_c, res.user!.id, docBytes, docExt);
      await _c.rpc('set_my_doc', params: {
        'p_type': docType,
        'p_number': docNumber,
        'p_image': path,
      });
    } else {
      final b64 = 'data:image/$docExt;base64,${base64Encode(docBytes)}';
      await LocalStore.instance.registerUser(
        name: name,
        phone: phone,
        password: password,
        address: address,
        activity: activity,
        docType: docType,
        docNumber: docNumber,
        docImageBase64: b64,
        setSession: true,
      );
      user = LocalStore.instance.currentUser;
      notifyListeners();
    }
  }

  /// إعادة رفع الوثيقة بعد الرفض.
  Future<void> resubmitDoc({
    required String docType,
    required String docNumber,
    Uint8List? bytes,
    String ext = 'jpg',
  }) async {
    if (_isCloud) {
      String path = '';
      if (bytes != null) {
        path =
            await Db.instance.uploadDoc(_c, _c.auth.currentUser!.id, bytes, ext);
      }
      await _c.rpc('set_my_doc',
          params: {'p_type': docType, 'p_number': docNumber, 'p_image': path});
    } else {
      final b64 =
          bytes != null ? 'data:image/$ext;base64,${base64Encode(bytes)}' : '';
      await LocalStore.instance.resubmitDoc(
        docType: docType,
        docNumber: docNumber,
        docImage: b64,
      );
    }
  }

  /// إنشاء حساب لعميل جديد من قبل وكيل أو الإدارة دون تسجيل خروج المستخدم الحالي.
  Future<String> createAccountFor({
    required String name,
    required String phone,
    required String password,
    required String address,
    required String activity,
    required String docType,
    required String docNumber,
    Uint8List? docBytes,
    String docExt = 'jpg',
    String? parentId,
  }) async {
    if (_isCloud) {
      final tmp = SupabaseClient(
        SupabaseConfig.url,
        SupabaseConfig.anonKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      try {
        final res = await tmp.auth.signUp(
          email: emailOf(phone),
          password: password,
          data: {
            'name': name,
            'address': address,
            'activity': activity,
            'doc_type': docType,
            'doc_number': docNumber,
            if (parentId != null) 'parent_id': parentId,
          },
        );
        if (res.session == null || res.user == null) {
          throw AppException(
              'Supabase يطلب تأكيد البريد. أوقف "Confirm email".');
        }
        if (docBytes != null) {
          final path =
              await Db.instance.uploadDoc(tmp, res.user!.id, docBytes, docExt);
          await tmp.rpc('set_my_doc', params: {
            'p_type': docType,
            'p_number': docNumber,
            'p_image': path,
          });
        }
        final id = res.user!.id;
        await tmp.auth.signOut();
        return id;
      } finally {
        await tmp.dispose();
      }
    } else {
      final b64 = docBytes != null
          ? 'data:image/$docExt;base64,${base64Encode(docBytes)}'
          : '';
      return LocalStore.instance.registerUser(
        name: name,
        phone: phone,
        password: password,
        address: address,
        activity: activity,
        docType: docType,
        docNumber: docNumber,
        docImageBase64: b64,
        parentId: parentId,
        parentName: user?.name,
        setSession: false,
      );
    }
  }

  Future<void> signOut() async {
    if (_isCloud) {
      await _c.auth.signOut();
    } else {
      await LocalStore.instance.signOut();
      user = null;
      notifyListeners();
    }
  }

  Future<void> changePassword(String current, String newPass) async {
    if (_isCloud) {
      final email = _c.auth.currentUser?.email;
      if (email == null) throw AppException('غير مسجل الدخول');
      await _c.auth.signInWithPassword(email: email, password: current);
      await _c.auth.updateUser(UserAttributes(password: newPass));
    } else {
      await LocalStore.instance.changePassword(current, newPass);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _authSub?.cancel();
    _userSub?.cancel();
    _settingsSub?.cancel();
    _localSub?.cancel();
    _dbUserSub?.cancel();
    _dbSettingsSub?.cancel();
    super.dispose();
  }
}
