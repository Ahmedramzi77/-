import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إعدادات محلية على الجهاز (المفضلة، إخفاء الرصيد، آخر إشعار مقروء).
class Prefs extends ChangeNotifier {
  SharedPreferences? _p;

  bool hideBalance = false;
  Set<String> favWifi = {};
  List<String> favPhones = [];
  int lastSeenNotif = 0;

  Prefs() {
    _load();
  }

  Future<void> _load() async {
    _p = await SharedPreferences.getInstance();
    hideBalance = _p!.getBool('hideBalance') ?? false;
    favWifi = (_p!.getStringList('favWifi') ?? []).toSet();
    favPhones = _p!.getStringList('favPhones') ?? [];
    lastSeenNotif = _p!.getInt('lastSeenNotif') ?? 0;
    notifyListeners();
  }

  void toggleBalance() {
    hideBalance = !hideBalance;
    _p?.setBool('hideBalance', hideBalance);
    notifyListeners();
  }

  bool isFavWifi(String id) => favWifi.contains(id);

  void toggleFavWifi(String id) {
    favWifi.contains(id) ? favWifi.remove(id) : favWifi.add(id);
    _p?.setStringList('favWifi', favWifi.toList());
    notifyListeners();
  }

  void toggleFavPhone(String phone) {
    favPhones.contains(phone) ? favPhones.remove(phone) : favPhones.insert(0, phone);
    _p?.setStringList('favPhones', favPhones);
    notifyListeners();
  }

  void markNotificationsSeen() {
    lastSeenNotif = DateTime.now().millisecondsSinceEpoch;
    _p?.setInt('lastSeenNotif', lastSeenNotif);
    notifyListeners();
  }
}
