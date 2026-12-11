import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/scoped_prefs.dart';
import '../services/user_account_service.dart';

/// Choices the Athenaeum screens first kept for the whole phone and now keep
/// for the signed-in account. Until an account saves its own, it reads the
/// old phone-wide one, so nothing saved before is lost. Clearing saves an
/// empty value instead of removing the key, or the old one would come back.
///
/// An account's own copy has its own name, apart from the copy that
/// [ScopedPrefs.migrateToScope] made of every phone-wide setting at first
/// sign-in: that copy went stale while these were still saved phone-wide.
class AccountPrefs {
  AccountPrefs._();

  @visibleForTesting
  static String Function() scopeSource = () => UserAccountService().activeScopeKey;

  static String _own(String key) {
    final scope = scopeSource();
    return scope.isEmpty ? key : ScopedPrefs.keyForScope(scope, 'own_$key');
  }

  static Future<String?> getString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final own = prefs.getString(_own(key));
    if (own != null) return own.isEmpty ? null : own;
    return prefs.getString(key);
  }

  static Future<void> setString(String key, String? value) async =>
      (await SharedPreferences.getInstance()).setString(_own(key), value ?? '');

  static Future<bool?> getBool(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_own(key)) ?? prefs.getBool(key);
  }

  static Future<void> setBool(String key, bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_own(key), value);
}
