import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Penyimpanan penanda baca, riwayat otomatis, bookmark, dan preferensi
/// Al-Qur'an (SharedPreferences, JSON).
class QuranReadingService {
  static const String _lastReadKey = 'quran_reading_last_read';
  static const String _historyKey = 'quran_reading_history';
  static const String _bookmarksKey = 'quran_reading_bookmarks';
  static const String _prefsKey = 'quran_reading_prefs';

  /// Mode baca: 'page' (per halaman qcf), 'ayah' (per ayat),
  /// 'mushaf' (mushaf asli JPG).
  static const String modePage = 'page';
  static const String modeAyah = 'ayah';
  static const String modeMushaf = 'mushaf';

  /// Tema kertas reader: 'white' (putih bersih, tajwid paling jelas),
  /// 'cream' (krem nyaman), 'dark' (malam).
  static const String paperWhite = 'white';
  static const String paperCream = 'cream';
  static const String paperDark = 'dark';

  // ── Penanda terakhir dibaca (SATU posisi global) ───────────────────

  static Future<Map<String, dynamic>?> getLastRead() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastReadKey);
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveLastRead({
    int? surah,
    int? ayah,
    required int page,
    required String mode,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final item = {
      'surah': surah,
      'ayah': ayah,
      'page': page,
      'mode': mode,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
    await prefs.setString(_lastReadKey, jsonEncode(item));
    await recordHistory(surah: surah, ayah: ayah, page: page, mode: mode);
  }

  static Future<void> clearLastRead() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastReadKey);
  }

  // ── Riwayat bacaan otomatis (hingga 10 entri terakhir) ──────────────

  static Future<List<Map<String, dynamic>>> getHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> recordHistory({
    int? surah,
    int? ayah,
    required int page,
    required String mode,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await getHistory();
    final key = '${mode}_${surah ?? 0}_$page';
    list.removeWhere((e) => '${e['mode']}_${e['surah'] ?? 0}_${e['page']}' == key);
    list.insert(0, {
      'surah': surah,
      'ayah': ayah,
      'page': page,
      'mode': mode,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
    if (list.length > 10) list.removeRange(10, list.length);
    await prefs.setString(_historyKey, jsonEncode(list));
  }

  static Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  // ── Bookmark (tanpa batas) ─────────────────────────────────────────

  static String bookmarkId({int? surah, int? ayah, required int page}) =>
      surah != null ? 's$surah-a$ayah' : 'p$page';

  static Future<List<Map<String, dynamic>>> getBookmarks() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_bookmarksKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Tambah bookmark; mengembalikan false bila posisi itu sudah ada.
  static Future<bool> addBookmark({
    int? surah,
    int? ayah,
    required int page,
    required String mode,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await getBookmarks();
    final id = bookmarkId(surah: surah, ayah: ayah, page: page);
    if (list.any((b) => b['id'] == id)) return false;
    list.insert(0, {
      'id': id,
      'surah': surah,
      'ayah': ayah,
      'page': page,
      'mode': mode,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    });
    await prefs.setString(_bookmarksKey, jsonEncode(list));
    return true;
  }

  static Future<void> removeBookmark(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await getBookmarks();
    list.removeWhere((b) => b['id'] == id);
    await prefs.setString(_bookmarksKey, jsonEncode(list));
  }

  static Future<bool> isBookmarked({
    int? surah,
    int? ayah,
    required int page,
  }) async {
    final list = await getBookmarks();
    final id = bookmarkId(surah: surah, ayah: ayah, page: page);
    return list.any((b) => b['id'] == id);
  }

  // ── Preferensi baca ────────────────────────────────────────────────

  static Map<String, dynamic> defaultPrefs() => {
        'lastMode': modePage,
        'paperTheme': paperWhite,
        'readerDark': false,
        'ayahFontSize': 26.0,
        'translationFontSize': 14.0,
        'tajwidOn': true,
        'showTranslation': true,
        'showTransliteration': true,
        'qariCode': '05',
        'audioAutoNext': true,
        'audioRepeat': false,
      };

  static Future<Map<String, dynamic>> getPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    final out = defaultPrefs();
    if (raw == null) return out;
    try {
      final saved = Map<String, dynamic>.from(jsonDecode(raw));
      out.addAll(saved);
      if (!saved.containsKey('paperTheme') && saved['readerDark'] == true) {
        out['paperTheme'] = paperDark;
      }
    } catch (_) {}
    return out;
  }

  static Future<void> savePrefs(Map<String, dynamic> prefs) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_prefsKey, jsonEncode(prefs));
  }

  static Future<void> updatePref(String key, dynamic value) async {
    final prefs = await getPrefs();
    prefs[key] = value;
    if (key == 'paperTheme') {
      prefs['readerDark'] = value == paperDark;
    } else if (key == 'readerDark') {
      prefs['paperTheme'] = value == true ? paperDark : paperWhite;
    }
    await savePrefs(prefs);
  }
}
