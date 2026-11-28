import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Language kept on this device. It survives app restarts and sign-out,
/// because it does not depend on any account.
abstract class LanguageStore {
  Future<String?> read();
  Future<void> write(String code);
}

class SharedPrefsLanguageStore implements LanguageStore {
  static const String key = 'egymt_language';

  const SharedPrefsLanguageStore();

  @override
  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  @override
  Future<void> write(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, code);
  }
}

/// Used by tests and as a safe fallback.
class InMemoryLanguageStore implements LanguageStore {
  String? value;
  bool failWrites;

  InMemoryLanguageStore({this.value, this.failWrites = false});

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String code) async {
    if (failWrites) throw StateError('write failed');
    value = code;
  }
}

/// Language kept on the account (`users/{uid}.language`). The live rules already
/// allow the owner to update their own user document.
abstract class AccountLanguageStore {
  Future<String?> read(String uid);
  Future<void> write(String uid, String code);
}

class FirestoreAccountLanguageStore implements AccountLanguageStore {
  final FirebaseFirestore? _injected;

  const FirestoreAccountLanguageStore([this._injected]);

  FirebaseFirestore get _db => _injected ?? FirebaseFirestore.instance;

  @override
  Future<String?> read(String uid) async {
    final snapshot = await _db.collection('users').doc(uid).get();
    final value = snapshot.data()?['language'];
    return value is String ? value : null;
  }

  @override
  Future<void> write(String uid, String code) async {
    await _db.collection('users').doc(uid).update({'language': code});
  }
}

class InMemoryAccountLanguageStore implements AccountLanguageStore {
  final Map<String, String> values = {};
  bool fail;

  InMemoryAccountLanguageStore({this.fail = false});

  @override
  Future<String?> read(String uid) async {
    if (fail) throw StateError('read failed');
    return values[uid];
  }

  @override
  Future<void> write(String uid, String code) async {
    if (fail) throw StateError('write failed');
    values[uid] = code;
  }
}
