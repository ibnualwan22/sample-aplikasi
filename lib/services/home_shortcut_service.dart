import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../siakad/api.dart';
import '../siakad/catalog.dart';

class HomeShortcutItem {
  const HomeShortcutItem({
    required this.id,
    required this.label,
    required this.icon,
    this.siakadTitle,
    this.role,
  });

  final String id;
  final String label;
  final IconData icon;
  final String? siakadTitle;
  final String? role;

  bool get isSiakad => siakadTitle != null;
}

class HomeShortcutService {
  HomeShortcutService._();

  static const String storageKey = 'home_custom_shortcuts_v1';

  static const List<String> defaultCustomizableIds = <String>[
    'tafsir',
    'denah_sakan',
    'hasil_tes',
  ];

  static String idForSiakadTitle(String title) => title
      .toLowerCase()
      .replaceAll('’', '')
      .replaceAll("'", '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  static final List<HomeShortcutItem> allShortcuts = <HomeShortcutItem>[
    const HomeShortcutItem(
      id: 'tafsir',
      label: 'Tafsir',
      icon: Icons.auto_stories_rounded,
    ),
    const HomeShortcutItem(
      id: 'denah_sakan',
      label: 'Denah Sakan',
      icon: Icons.map_rounded,
    ),
    for (final f in features)
      if (f.title != 'Daftar ulang' && f.title != 'Denah Sakan')
        HomeShortcutItem(
          id: idForSiakadTitle(f.title),
          label: f.title,
          icon: f.icon,
          siakadTitle: f.title,
          role: f.role,
        ),
  ];

  static final Map<String, HomeShortcutItem> _byId = <String, HomeShortcutItem>{
    for (final item in allShortcuts) item.id: item,
  };

  static HomeShortcutItem? byId(String id) => _byId[id];

  static bool isAvailableFor(HomeShortcutItem item, Json? santriMe) {
    if (item.siakadTitle == null) return true;
    final menu = obj(santriMe?['menu']);
    final santri = obj(santriMe?['santri']);
    if (item.siakadTitle == 'QR Saya') {
      return santri['isAktif'] == true;
    }
    if (item.role == null) return true;
    if (santriMe == null) return false;
    if (item.role == 'pelapor') {
      return menu['isJasus'] == true || menu['isLajnah'] == true;
    }
    return menu[item.role] == true;
  }

  static String resolveLabel(HomeShortcutItem item, Json? santriMe) {
    if (item.siakadTitle == 'Pemilihan' &&
        obj(santriMe?['menu'])['isTurats'] == true) {
      return 'Pemilihan OSIM';
    }
    return item.label;
  }

  static List<HomeShortcutItem> availableShortcutsFor(Json? santriMe) =>
      allShortcuts.where((item) => isAvailableFor(item, santriMe)).toList();

  static List<HomeShortcutItem> resolveActiveItems(
      List<String> selectedIds, Json? santriMe) {
    final seen = <String>{};
    final result = <HomeShortcutItem>[];
    for (final id in selectedIds) {
      if (!seen.add(id)) continue;
      final item = _byId[id];
      if (item != null && isAvailableFor(item, santriMe)) {
        result.add(item);
      }
    }
    return result;
  }

  static List<String> sanitizeIds(List<String> ids) {
    final seen = <String>{};
    return <String>[
      for (final id in ids)
        if (_byId.containsKey(id) && seen.add(id)) id,
    ];
  }

  static Future<List<String>> loadSelectedIds(
      {SharedPreferences? prefs}) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final saved = store.getStringList(storageKey);
    if (saved == null) {
      return List<String>.of(defaultCustomizableIds);
    }
    return sanitizeIds(saved);
  }

  static Future<List<String>> saveSelectedIds(List<String> ids,
      {SharedPreferences? prefs}) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final clean = sanitizeIds(ids);
    await store.setStringList(storageKey, clean);
    return clean;
  }

  static Future<List<String>> resetToDefault(
      {SharedPreferences? prefs}) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final clean = List<String>.of(defaultCustomizableIds);
    await store.setStringList(storageKey, clean);
    return clean;
  }
}
