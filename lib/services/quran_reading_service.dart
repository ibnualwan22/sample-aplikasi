import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Penyimpanan penanda baca + bookmark Al-Qur'an (SharedPreferences, JSON).
///
/// Mengikuti gaya [QuranCacheService]: static, key ber-prefix
/// `quran_reading_`. Data HANYA hilang bila aplikasi di-uninstall /
/// hapus data — tahan restart dan hapus cache.
///
/// Penanda terakhir dibaca bersifat SATU posisi global untuk semua mode
/// baca, dan HANYA disimpan secara eksplisit (long-press / tombol menu),
/// tidak otomatis tiap ganti halaman.
class QuranReadingService {
  static const String _lastReadKey = 'quran_reading_last_read';
  static const String _bookmarksKey = 'quran_reading_bookmarks';
  static const String _prefsKey = 'quran_reading_prefs';

  /// Mode baca: 'page' (per halaman qcf), 'ayah' (per ayat),
  /// 'mushaf' (mushaf asli JPG).
  static const String modePage = 'page';
  static const String modeAyah = 'ayah';
  static const String modeMushaf = 'mushaf';

  // ── Penanda terakhir dibaca (SATU posisi global) ───────────────────
  // {surah: int?, ayah: int?, page: int, mode: String, updatedAt: int}
  // surah/ayah null = penanda halaman saja (mis. hal. 605–608 mushaf JPG
  // yang tidak punya ayat).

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
    await prefs.setString(
      _lastReadKey,
      jsonEncode({
        'surah': surah,
        'ayah': ayah,
        'page': page,
        'mode': mode,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }

  static Future<void> clearLastRead() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastReadKey);
  }

  // ── Bookmark (tanpa batas) ─────────────────────────────────────────
  // [{id, surah: int?, ayah: int?, page: int, mode: String, createdAt: int}]
  // id deterministik dari posisi, jadi ayat/halaman yang sama tidak
  // tersimpan ganda.

  static String bookmarkId({int? surah, int? ayah, required int page}) =>
      surah != null ? 's$surah-a$ayah' : 'p$page';

  static Future<List<Map<String, dynamic>>> getBookmarks() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_bookmarksKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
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
  // {lastMode: String, readerDark: bool, ayahFontSize: double,
  //  tajwidOn: bool}

  static Map<String, dynamic> defaultPrefs() => {
        'lastMode': modePage,
        'readerDark': false,
        'ayahFontSize': 26.0,
        'tajwidOn': true,
      };

  static Future<Map<String, dynamic>> getPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    final out = defaultPrefs();
    if (raw == null) return out;
    try {
      final saved = Map<String, dynamic>.from(jsonDecode(raw));
      out.addAll(saved);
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
    await savePrefs(prefs);
  }
}
