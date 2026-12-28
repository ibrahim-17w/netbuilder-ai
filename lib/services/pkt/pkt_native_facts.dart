import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'pkt_native_transcript.dart';

/// Keeps numeric facts only. Keys come from the revision+direction resolver.
class NativeFacts {
  static const _storage = 'pkt_native_facts_v1';
  static Future<Map<String, dynamic>> read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storage);
    if (raw == null) return {};
    final rows = jsonDecode(raw) as Map;
    return Map<String, dynamic>.from(rows[key] as Map? ?? {});
  }

  static Future<void> save(String key, NativeTranscript result) async {
    final prefs = await SharedPreferences.getInstance();
    final rows = jsonDecode(prefs.getString(_storage) ?? '{}') as Map;
    final facts = Map<String, dynamic>.from(rows.remove(key) as Map? ?? {});
    if (result.sent != null) {
      facts['sent'] = result.sent;
      facts['received'] = result.received;
    } else {
      facts['hops'] = result.hops;
    }
    rows[key] = facts;
    while (rows.length > 200) {
      rows.remove(rows.keys.first);
    }
    if (!await prefs.setString(_storage, jsonEncode(rows))) {
      throw StateError('Could not save observation');
    }
  }
}
