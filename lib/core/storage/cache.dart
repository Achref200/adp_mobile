import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps what was last read so that it still opens without a network, and small
/// preferences. Sign-in tokens never go here.
class Cache {
  static Future<void> write(String key, Object? value) async {
    final prefs = await SharedPreferences.getInstance();
    value == null ? await prefs.remove(key) : await prefs.setString(key, jsonEncode(value));
  }

  static Future<dynamic> read(String key) async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }

  /// Everything that belongs to the signed-in person.
  static const personal = ['user', 'membership', 'pass', 'membership_draft', 'pending_payment'];
  static Future<void> forgetPerson() async {
    for (final key in personal) {
      await write(key, null);
    }
  }
}
