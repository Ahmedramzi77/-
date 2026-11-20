import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// إعدادات الاتصال بـ Supabase.
/// يمكنك وضع رابط المشروع والـ Anon Key هنا مباشرة،
/// أو إدخالهما من داخل التطبيق (من شاشة تسجيل الدخول أو إعدادات الإدارة).
class SupabaseConfig {
  static const defaultUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://fgfnqkxxeywwjgtsstia.supabase.co',
  );
  static const defaultAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZnZm5xa3h4ZXl3d2pndHNzdGlhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTQ3NjMzMjAsImV4cCI6MjExMDMzOTMyMH0.NfF0Zgd6zExHbyAR7IG9GLTuTG-gHtUtd4MltqyepWY',
  );

  static String _url = defaultUrl;
  static String _anonKey = defaultAnonKey;
  static bool _connected = false;

  static String get url => _url;
  static String get anonKey => _anonKey;
  static bool get isConnected => _connected;

  static SupabaseClient? get client =>
      _connected ? Supabase.instance.client : null;

  static Future<int> getServerSlot() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('server_slot') ?? 1;
  }

  static Future<void> saveServerSlot(int slot) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('server_slot', slot == 2 ? 2 : 1);
    if (!_connected &&
        defaultUrl.isNotEmpty &&
        defaultAnonKey.isNotEmpty &&
        defaultUrl.startsWith('http')) {
      try {
        // ignore: deprecated_member_use
        await Supabase.initialize(url: defaultUrl, anonKey: defaultAnonKey);
        _connected = true;
      } catch (_) {}
    }
  }

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _url = prefs.getString('supabase_url') ?? defaultUrl;
    _anonKey = prefs.getString('supabase_anon_key') ?? defaultAnonKey;
    if (_url.isNotEmpty && _anonKey.isNotEmpty && _url.startsWith('http')) {
      try {
        // ignore: deprecated_member_use
        await Supabase.initialize(url: _url, anonKey: _anonKey);
        _connected = true;
      } catch (_) {
        _connected = false;
      }
    }
  }

  static Future<void> saveCredentials({
    required String url,
    required String anonKey,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    _url = url.trim();
    _anonKey = anonKey.trim();
    await prefs.setString('supabase_url', _url);
    await prefs.setString('supabase_anon_key', _anonKey);
    if (!_connected &&
        _url.isNotEmpty &&
        _anonKey.isNotEmpty &&
        _url.startsWith('http')) {
      try {
        // ignore: deprecated_member_use
        await Supabase.initialize(url: _url, anonKey: _anonKey);
        _connected = true;
      } catch (_) {}
    }
  }
}
