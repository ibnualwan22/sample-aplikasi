import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:qcf_quran_lite/qcf_quran_lite.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_config.dart';
import '../data/quran_pages.dart';
import '../services/api_service.dart';
import '../theme/markaz_theme.dart';

enum _ShareFieldKey { arab, terjemah, referensi }

class _ShareFieldConfig {
  const _ShareFieldConfig({
    required this.x,
    required this.y,
    required this.maxWidth,
    required this.fontSize,
    this.align = TextAlign.center,
  });

  final double x; // % dari lebar kanvas (0..100)
  final double y; // % dari tinggi kanvas (0..100)
  final double maxWidth; // % dari lebar kanvas (25..96)
  final double fontSize;
  final TextAlign align;

  _ShareFieldConfig copyWith({
    double? x,
    double? y,
    double? maxWidth,
    double? fontSize,
    TextAlign? align,
  }) =>
      _ShareFieldConfig(
        x: x ?? this.x,
        y: y ?? this.y,
        maxWidth: maxWidth ?? this.maxWidth,
        fontSize: fontSize ?? this.fontSize,
        align: align ?? this.align,
      );
}

class ShareAyatTemplate {
  const ShareAyatTemplate({
    required this.id,
    required this.nama,
    this.backgroundUrl,
    this.fallbackColors = const [Color(0xFF0A3D3E), Color(0xFF041C1C)],
    this.fontArab = 'Amiri',
    this.fontTerjemah = 'Plus Jakarta Sans',
    this.warnaTeks = const Color(0xFFFFFFFF),
    this.warnaTerjemah = const Color(0xFFE5E7EB),
    this.overlayGelap = 0.35,
  });

  final String id;
  final String nama;
  final String? backgroundUrl;
  final List<Color> fallbackColors;
  final String fontArab;
  final String fontTerjemah;
  final Color warnaTeks;
  final Color warnaTerjemah;
  final double overlayGelap;

  factory ShareAyatTemplate.fromJson(Map<String, dynamic> json) {
    final fontArabRaw =
        (json['fontArabFamily'] ?? json['fontArab'] ?? 'Amiri').toString();
    final fontTerjemahRaw =
        (json['fontTerjemahFamily'] ?? json['fontTerjemah'] ?? 'Plus Jakarta Sans')
            .toString();
    return ShareAyatTemplate(
      id: (json['id'] ?? '').toString(),
      nama: (json['nama'] ?? 'Desain SIAKAD').toString(),
      backgroundUrl: json['backgroundUrl'] as String?,
      fontArab: fontArabRaw,
      fontTerjemah: fontTerjemahRaw,
      warnaTeks: _parseHexColor(json['warnaTeks'] as String?, Colors.white),
      warnaTerjemah: _parseHexColor(
        json['warnaTerjemah'] as String?,
        const Color(0xFFE5E7EB),
      ),
      overlayGelap: ((json['overlayGelap'] as num?)?.toDouble() ?? 0.35)
          .clamp(0.0, 0.85),
    );
  }

  static Color _parseHexColor(String? raw, Color fallback) {
    if (raw == null || raw.isEmpty) return fallback;
    final clean = raw.replaceFirst('#', '').trim();
    if (clean.length == 6) {
      final val = int.tryParse('FF$clean', radix: 16);
      if (val != null) return Color(val);
    } else if (clean.length == 8) {
      final val = int.tryParse(clean, radix: 16);
      if (val != null) return Color(val);
    }
    return fallback;
  }
}

const List<ShareAyatTemplate> _kBuiltinTemplates = [
  ShareAyatTemplate(
    id: 'builtin-markaz',
    nama: 'Markaz Klasik',
    fallbackColors: [Color(0xFF004D4D), Color(0xFF002424)],
    warnaTeks: Colors.white,
    warnaTerjemah: Color(0xFFE2F1F1),
    overlayGelap: 0.15,
  ),
  ShareAyatTemplate(
    id: 'builtin-midnight',
    nama: 'Malam Emas',
    fallbackColors: [Color(0xFF1E293B), Color(0xFF0F172A)],
    warnaTeks: Color(0xFFFDE68A),
    warnaTerjemah: Color(0xFFF1F5F9),
    overlayGelap: 0.2,
  ),
  ShareAyatTemplate(
    id: 'builtin-ivory',
    nama: 'Kertas Mushaf',
    fallbackColors: [Color(0xFFF8F4EC), Color(0xFFEAE1CF)],
    warnaTeks: Color(0xFF1F2937),
    warnaTerjemah: Color(0xFF4B5563),
    overlayGelap: 0.0,
  ),
];

/// Layar desain & bagikan ayat potrait (9:16).
/// Jenis font, warna, dan background dikelola dari SIAKAD; ukuran font,
/// lebar maksimal, dan geser posisi komponen diatur langsung oleh pengguna.
class QuranShareScreen extends StatefulWidget {
  const QuranShareScreen({
    super.key,
    required this.surah,
    required this.ayah,
    this.arabicText,
    this.translationText,
    this.initialTemplates,
  });

  /// Bersihkan teks ayat dari pemisah baris mushaf (`\n`, `\u00a0`) serta
  /// nomor/ornamen akhir ayat agar mengalir rapi untuk desain tipografi.
  static String cleanArabicForTypography(String raw) {
    final singleLine = raw
        .replaceAll(RegExp(r'[\r\n\t\u00a0]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return singleLine
        .replaceFirst(
          RegExp(r'[\s\u06DD\u0660-\u0669\u06F0-\u06F90-9﴿﴾()\[\]]+$'),
          '',
        )
        .trim();
  }

  final int surah;
  final int ayah;
  final String? arabicText;
  final String? translationText;
  final List<ShareAyatTemplate>? initialTemplates;

  @override
  State<QuranShareScreen> createState() => _QuranShareScreenState();
}

class _QuranShareScreenState extends State<QuranShareScreen> {
  final GlobalKey _captureKey = GlobalKey();

  List<ShareAyatTemplate> _templates = List.of(_kBuiltinTemplates);
  int _selectedIndex = 0;
  bool _loadingTemplates = false;
  bool _exporting = false;
  bool _capturing = false;

  late String _arabic;
  String _translation = '';
  bool _showTranslation = true;
  String _preset = 'center';
  _ShareFieldKey _selectedField = _ShareFieldKey.arab;
  late Map<_ShareFieldKey, _ShareFieldConfig> _fields;

  ShareAyatTemplate get _activeTemplate =>
      _templates[_selectedIndex.clamp(0, _templates.length - 1)];

  static Map<_ShareFieldKey, _ShareFieldConfig> _defaultFields(String preset) {
    final dy = switch (preset) {
      'top' => -22.0,
      'bottom' => 22.0,
      _ => 0.0,
    };
    return {
      _ShareFieldKey.arab: _ShareFieldConfig(
        x: 50,
        y: 38 + dy,
        maxWidth: 90,
        fontSize: 25,
      ),
      _ShareFieldKey.terjemah: _ShareFieldConfig(
        x: 50,
        y: 56 + dy,
        maxWidth: 84,
        fontSize: 13.5,
      ),
      _ShareFieldKey.referensi: _ShareFieldConfig(
        x: 50,
        y: 67 + dy,
        maxWidth: 74,
        fontSize: 11.5,
      ),
    };
  }

  @override
  void initState() {
    super.initState();
    final rawArabic = widget.arabicText?.trim().isNotEmpty == true
        ? widget.arabicText!.trim()
        : _safeGetVerse(widget.surah, widget.ayah);
    _arabic = QuranShareScreen.cleanArabicForTypography(rawArabic);
    _translation = widget.translationText?.trim() ?? '';
    _fields = _defaultFields('center');

    if (widget.initialTemplates != null &&
        widget.initialTemplates!.isNotEmpty) {
      _templates = [...widget.initialTemplates!, ..._kBuiltinTemplates];
    } else {
      _loadRemoteTemplates();
    }

    if (_translation.isEmpty) {
      _loadTranslation();
    }
  }

  String _safeGetVerse(int surah, int ayah) {
    try {
      return getVerse(surah, ayah);
    } catch (_) {
      return '';
    }
  }

  Future<void> _loadTranslation() async {
    try {
      final detail = await ApiService.getSurahDetail(widget.surah);
      final ayahs = detail?['ayahs'] as List<dynamic>? ?? const [];
      for (final raw in ayahs) {
        final item = raw as Map<String, dynamic>;
        if (item['ayah_number'] == widget.ayah) {
          final tr = item['translation'] as String?;
          if (mounted && tr != null && tr.isNotEmpty) {
            setState(() => _translation = tr);
          }
          break;
        }
      }
    } catch (_) {}
  }

  Future<void> _loadRemoteTemplates() async {
    setState(() => _loadingTemplates = true);
    try {
      final base = AppConfig.siakadApiBaseUrl.replaceAll(RegExp(r'/+$'), '');
      final res = await http
          .get(Uri.parse('$base/mobile/share-ayat'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final rows = body['data'] as List<dynamic>? ?? const [];
        final remote = rows
            .whereType<Map<String, dynamic>>()
            .map(ShareAyatTemplate.fromJson)
            .where((t) => (t.backgroundUrl ?? '').isNotEmpty)
            .toList();
        if (mounted && remote.isNotEmpty) {
          setState(() {
            _templates = [...remote, ..._kBuiltinTemplates];
            _selectedIndex = 0;
          });
        }
      }
    } catch (_) {
      // Tetap gunakan preset bawaan bila offline.
    } finally {
      if (mounted) setState(() => _loadingTemplates = false);
    }
  }

  static final Map<String, String> _legacyAliases = {
    'ScheherazadeNew': 'Scheherazade New',
    'NotoNaskhArabic': 'Noto Naskh Arabic',
    'NotoKufiArabic': 'Noto Kufi Arabic',
    'PlusJakartaSans': 'Plus Jakarta Sans',
    'AmiriQuran': 'Amiri Quran',
    'ArefRuqaa': 'Aref Ruqaa',
    'ReemKufi': 'Reem Kufi',
    'ElMessiri': 'El Messiri',
    'PlayfairDisplay': 'Playfair Display',
    'CrimsonPro': 'Crimson Pro',
    'DMSans': 'DM Sans',
    'IBMPlexSansArabic': 'IBM Plex Sans Arabic',
  };

  TextStyle _resolveFont(
    String rawFamily,
    TextStyle base, {
    required String localFallback,
  }) {
    final trimmed = rawFamily.trim();
    final family = _legacyAliases[trimmed] ?? (trimmed.isEmpty ? localFallback : trimmed);
    if (family == 'Amiri' && localFallback == 'Amiri') {
      return base.copyWith(fontFamily: 'Amiri');
    }
    if (family == 'Roboto' && localFallback == 'Roboto') {
      return base.copyWith(fontFamily: 'Roboto');
    }
    try {
      return GoogleFonts.getFont(family, textStyle: base);
    } catch (_) {
      return base.copyWith(fontFamily: localFallback);
    }
  }

  TextStyle _fieldTextStyle(
    _ShareFieldKey key,
    ShareAyatTemplate tpl,
    double scale,
  ) {
    final cfg = _fields[key]!;
    final scaledSize = (cfg.fontSize * scale).clamp(7.0, 72.0);
    if (key == _ShareFieldKey.arab) {
      return _resolveFont(
        tpl.fontArab,
        TextStyle(
          fontSize: scaledSize,
          height: 1.65,
          color: tpl.warnaTeks,
          fontWeight: FontWeight.normal,
        ),
        localFallback: 'Amiri',
      );
    }
    return _resolveFont(
      tpl.fontTerjemah,
      TextStyle(
        fontSize: scaledSize,
        height: key == _ShareFieldKey.referensi ? 1.25 : 1.45,
        color: tpl.warnaTerjemah,
        fontWeight:
            key == _ShareFieldKey.referensi ? FontWeight.w700 : FontWeight.normal,
      ),
      localFallback: 'Roboto',
    );
  }

  void _updateField(_ShareFieldKey key, _ShareFieldConfig Function(_ShareFieldConfig) fn) {
    setState(() => _fields[key] = fn(_fields[key]!));
  }

  void _nudge(_ShareFieldKey key, double dx, double dy) {
    _updateField(
      key,
      (c) => c.copyWith(
        x: (c.x + dx).clamp(5.0, 95.0),
        y: (c.y + dy).clamp(5.0, 95.0),
      ),
    );
  }

  void _applyPreset(String preset) {
    setState(() {
      _preset = preset;
      final fresh = _defaultFields(preset);
      for (final k in _ShareFieldKey.values) {
        _fields[k] = _fields[k]!.copyWith(
          x: fresh[k]!.x,
          y: fresh[k]!.y,
        );
      }
    });
  }

  Future<Uint8List?> _renderPngBytes() async {
    setState(() => _capturing = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary = _captureKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _shareImage() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final png = await _renderPngBytes();
      if (png == null) throw Exception('Gagal merender gambar');
      final dir = await getTemporaryDirectory();
      final name = 'ayat_${widget.surah}_${widget.ayah}.png';
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(png);
      final caption =
          '$_arabic\n\n${_showTranslation && _translation.isNotEmpty ? '"$_translation"\n' : ''}(QS. ${surahNamesLatin[widget.surah]}:${widget.ayah})';
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: caption,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal membagikan gambar ayat')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _saveImage() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final png = await _renderPngBytes();
      if (png == null) throw Exception('Gagal merender gambar');
      final filename = 'QS_${surahNamesLatin[widget.surah]}_${widget.ayah}.png'
          .replaceAll(' ', '_');
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final saved = await const MethodChannel('markaz/documents')
            .invokeMethod<bool>('save', {
          'name': filename,
          'mime': 'image/png',
          'bytes': png,
        });
        if (mounted && saved == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Gambar ayat berhasil disimpan.')),
          );
        }
      } else {
        await _shareImage();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyimpan gambar ayat')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  (double, double) _fontRange(_ShareFieldKey key) => switch (key) {
        _ShareFieldKey.arab => (14.0, 54.0),
        _ShareFieldKey.terjemah => (9.0, 30.0),
        _ShareFieldKey.referensi => (8.0, 24.0),
      };

  String _fieldLabel(_ShareFieldKey key) => switch (key) {
        _ShareFieldKey.arab => 'Ayat Arab',
        _ShareFieldKey.terjemah => 'Terjemahan',
        _ShareFieldKey.referensi => 'Referensi',
      };

  @override
  Widget build(BuildContext context) {
    final tpl = _activeTemplate;
    final refLabel = 'QS. ${surahNamesLatin[widget.surah]}:${widget.ayah}';
    final selCfg = _fields[_selectedField]!;
    final (minFont, maxFont) = _fontRange(_selectedField);

    final visibleFields = <_ShareFieldKey>[
      _ShareFieldKey.arab,
      if (_showTranslation && _translation.isNotEmpty) _ShareFieldKey.terjemah,
      _ShareFieldKey.referensi,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text('Bagikan $refLabel'),
        actions: [
          if (_loadingTemplates)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Muat ulang desain SIAKAD',
              onPressed: _loadRemoteTemplates,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 6,
            child: Container(
              width: double.infinity,
              color: const Color(0xFFF1F3F5),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Center(
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final canvasW = constraints.maxWidth;
                        final canvasH = constraints.maxHeight;
                        final scale = (canvasW / 320.0).clamp(0.45, 1.5);
                        return RepaintBoundary(
                          key: _captureKey,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if ((tpl.backgroundUrl ?? '').isNotEmpty)
                                CachedNetworkImage(
                                  imageUrl: tpl.backgroundUrl!,
                                  fit: BoxFit.cover,
                                  placeholder: (_, __) => Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: tpl.fallbackColors,
                                      ),
                                    ),
                                  ),
                                  errorWidget: (_, __, ___) => Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: tpl.fallbackColors,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: tpl.fallbackColors,
                                    ),
                                  ),
                                ),
                              if (tpl.overlayGelap > 0)
                                Container(
                                  color: Colors.black
                                      .withValues(alpha: tpl.overlayGelap),
                                ),
                              for (final key in visibleFields)
                                Builder(builder: (_) {
                                  final cfg = _fields[key]!;
                                  final boxW = (canvasW * cfg.maxWidth / 100)
                                      .clamp(40.0, canvasW);
                                  final isSelected =
                                      !_capturing && _selectedField == key;
                                  final text = switch (key) {
                                    _ShareFieldKey.arab => _arabic,
                                    _ShareFieldKey.terjemah =>
                                      '"$_translation"',
                                    _ShareFieldKey.referensi => refLabel,
                                  };
                                  return Positioned(
                                    left: (canvasW * cfg.x / 100) - (boxW / 2),
                                    top: (canvasH * cfg.y / 100) - 40,
                                    width: boxW,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.translucent,
                                      onTap: () =>
                                          setState(() => _selectedField = key),
                                      onPanUpdate: (d) {
                                        setState(() {
                                          _selectedField = key;
                                          final cur = _fields[key]!;
                                          _fields[key] = cur.copyWith(
                                            x: (cur.x +
                                                    (d.delta.dx / canvasW) *
                                                        100)
                                                .clamp(5.0, 95.0),
                                            y: (cur.y +
                                                    (d.delta.dy / canvasH) *
                                                        100)
                                                .clamp(5.0, 95.0),
                                          );
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 3),
                                        decoration: isSelected
                                            ? BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: MarkazColors.gold,
                                                  width: 1.5,
                                                ),
                                                color: Colors.black
                                                    .withValues(alpha: 0.14),
                                              )
                                            : null,
                                        child: Text(
                                          text,
                                          textDirection:
                                              key == _ShareFieldKey.arab
                                                  ? TextDirection.rtl
                                                  : TextDirection.ltr,
                                          textAlign: cfg.align,
                                          softWrap: true,
                                          style: _fieldTextStyle(
                                              key, tpl, scale),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              children: [
                const Text(
                  'Desain Background, Font & Warna (SIAKAD)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 70,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _templates.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, index) {
                      final item = _templates[index];
                      final selected = index == _selectedIndex;
                      return GestureDetector(
                        onTap: () => setState(() => _selectedIndex = index),
                        child: Column(
                          children: [
                            Container(
                              width: 44,
                              height: 50,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? MarkazColors.tint
                                      : MarkazColors.line,
                                  width: selected ? 2.5 : 1,
                                ),
                                gradient: LinearGradient(
                                  colors: item.fallbackColors,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: (item.backgroundUrl ?? '').isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: item.backgroundUrl!,
                                      fit: BoxFit.cover,
                                    )
                                  : Center(
                                      child: Icon(
                                        Icons.palette_outlined,
                                        size: 18,
                                        color: item.warnaTeks,
                                      ),
                                    ),
                            ),
                            const SizedBox(height: 3),
                            SizedBox(
                              width: 60,
                              child: Text(
                                item.nama,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<_ShareFieldKey>(
                  segments: const [
                    ButtonSegment(
                      value: _ShareFieldKey.arab,
                      label: Text('Ayat Arab'),
                    ),
                    ButtonSegment(
                      value: _ShareFieldKey.terjemah,
                      label: Text('Terjemahan'),
                    ),
                    ButtonSegment(
                      value: _ShareFieldKey.referensi,
                      label: Text('Referensi'),
                    ),
                  ],
                  selected: {_selectedField},
                  onSelectionChanged: (v) =>
                      setState(() => _selectedField = v.first),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      'Ukuran ${_fieldLabel(_selectedField)}',
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    Expanded(
                      child: Slider(
                        min: minFont,
                        max: maxFont,
                        value: selCfg.fontSize.clamp(minFont, maxFont),
                        onChanged: (v) => _updateField(
                          _selectedField,
                          (c) => c.copyWith(fontSize: v),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 30,
                      child: Text(
                        '${selCfg.fontSize.round()}',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Text(
                      'Lebar Maksimal',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    Expanded(
                      child: Slider(
                        min: 25,
                        max: 96,
                        value: selCfg.maxWidth.clamp(25, 96),
                        onChanged: (v) => _updateField(
                          _selectedField,
                          (c) => c.copyWith(maxWidth: v),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      child: Text(
                        '${selCfg.maxWidth.round()}%',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Text(
                      'Geser Posisi',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Geser kiri',
                      onPressed: () => _nudge(_selectedField, -3, 0),
                      icon: const Icon(Icons.arrow_back, size: 18),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Geser atas',
                      onPressed: () => _nudge(_selectedField, 0, -3),
                      icon: const Icon(Icons.arrow_upward, size: 18),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Geser bawah',
                      onPressed: () => _nudge(_selectedField, 0, 3),
                      icon: const Icon(Icons.arrow_downward, size: 18),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Geser kanan',
                      onPressed: () => _nudge(_selectedField, 3, 0),
                      icon: const Icon(Icons.arrow_forward, size: 18),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _fields = _defaultFields('center')),
                      child: const Text('Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'top', label: Text('Atas')),
                        ButtonSegment(value: 'center', label: Text('Tengah')),
                        ButtonSegment(value: 'bottom', label: Text('Bawah')),
                      ],
                      selected: {_preset},
                      onSelectionChanged: (v) => _applyPreset(v.first),
                    ),
                    SegmentedButton<TextAlign>(
                      segments: const [
                        ButtonSegment(
                          value: TextAlign.left,
                          icon: Icon(Icons.format_align_left, size: 16),
                        ),
                        ButtonSegment(
                          value: TextAlign.center,
                          icon: Icon(Icons.format_align_center, size: 16),
                        ),
                        ButtonSegment(
                          value: TextAlign.right,
                          icon: Icon(Icons.format_align_right, size: 16),
                        ),
                      ],
                      selected: {selCfg.align},
                      onSelectionChanged: (v) => _updateField(
                        _selectedField,
                        (c) => c.copyWith(align: v.first),
                      ),
                    ),
                    FilterChip(
                      label: const Text('Terjemah'),
                      selected: _showTranslation,
                      onSelected: (v) => setState(() => _showTranslation = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _exporting ? null : _shareImage,
                  icon: const Icon(Icons.share),
                  label: Text(_exporting ? 'Memproses...' : 'Bagikan Gambar'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: _exporting ? null : _saveImage,
                icon: const Icon(Icons.download_outlined),
                label: const Text('Simpan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
