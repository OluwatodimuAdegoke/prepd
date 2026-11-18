import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small choices kept on the phone across restarts: settings, palette and
/// the term being viewed. main() loads them before the first frame and
/// overrides this; tests get an in-memory store.
final prefsProvider = Provider<Prefs>((ref) => Prefs.memory());

class Prefs {
  Prefs(this._p) : _mem = null;
  Prefs.memory() : _p = null, _mem = {};

  final SharedPreferences? _p;
  final Map<String, Object>? _mem;

  static Future<Prefs> load() async =>
      Prefs(await SharedPreferences.getInstance());

  bool? getBool(String k) => _p != null ? _p.getBool(k) : _mem![k] as bool?;
  String? getString(String k) =>
      _p != null ? _p.getString(k) : _mem![k] as String?;

  void setBool(String k, bool v) =>
      _p != null ? _p.setBool(k, v) : _mem![k] = v;

  void setString(String k, String? v) {
    if (_p != null) {
      v == null ? _p.remove(k) : _p.setString(k, v);
    } else {
      v == null ? _mem!.remove(k) : _mem![k] = v;
    }
  }
}
