import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocaleService extends ChangeNotifier {
  LocaleService._();
  static final LocaleService instance = LocaleService._();

  static const _prefKey = 'app_locale';

  Locale _locale = const Locale('en');

  Locale get locale => _locale;
  String get localeCode => _locale.languageCode;
  bool get isChinese => _locale.languageCode == 'zh';

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_prefKey);
    if (code != null && ['zh', 'en', 'es', 'ja'].contains(code)) {
      _locale = Locale(code);
    } else {
      _locale = const Locale('en');
    }
  }

  Future<void> setLocale(Locale locale) async {
    if (_locale == locale) return;
    _locale = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, locale.languageCode);
    notifyListeners();

  }

  Future<void> setEnglish() => setLocale(const Locale('en'));
  Future<void> setChinese() => setLocale(const Locale('zh'));
}
