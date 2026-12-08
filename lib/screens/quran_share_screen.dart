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

class ShareAyatTemplate {
  const ShareAyatTemplate({
    required this.id,
    required this.nama,
    this.backgroundUrl,
    this.fallbackColors = const [Color(0xFF0A3D3E), Color(0xFF041C1C)],
    this.fontArab = 'Amiri',
    this.fontTerjemah = 'PlusJakartaSans',
    this.warnaTeks = const Color(0xFFFFFFFF),
    this.warnaTerjemah = const Color(0xFFE5E7EB),
    this.overlayGelap = 0.35,
    this.posisiDefault = 'center',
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
  final String posisiDefault;

  factory ShareAyatTemplate.fromJson(Map<String, dynamic> json) {
    return ShareAyatTemplate(
      id: (json['id'] ?? '').toString(),
      nama: (json['nama'] ?? 'Desain SIAKAD').toString(),
      backgroundUrl: json['backgroundUrl'] as String?,
      fontArab: (json['fontArab'] ?? 'Amiri').toString(),
      fontTerjemah: (json['fontTerjemah'] ?? 'PlusJakartaSans').toString(),
      warnaTeks: _parseHexColor(json['warnaTeks'] as String?, Colors.white),
      warnaTerjemah: _parseHexColor(
        json['warnaTerjemah'] as String?,
        const Color(0xFFE5E7EB),
      ),
      overlayGelap: ((json['overlayGelap'] as num?)?.toDouble() ?? 0.35)
          .clamp(0.0, 0.85),
      posisiDefault: (json['posisiDefault'] ?? 'center').toString(),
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

/// Layar desain & bagikan ayat berbentuk potrait (9:16) dengan template
/// yang dapat dikelola melalui SIAKAD (Cloudinary + font/warna).
class QuranShareScreen extends StatefulWidget {
  const QuranShareScreen({
    super.key,
    required this.surah,
    required this.ayah,
    this.arabicText,
    this.translationText,
    this.initialTemplates,
  });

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

  late String _arabic;
  String _translation = '';
  bool _showTranslation = true;
  double _arabicFontSize = 26;
  double _translationFontSize = 14;
  String _position = 'center'; // top | center | bottom
  TextAlign _textAlign = TextAlign.center;

  ShareAyatTemplate get _activeTemplate =>
      _templates[_selectedIndex.clamp(0, _templates.length - 1)];

  @override
  void initState() {
    super.initState();
    _arabic = widget.arabicText?.trim().isNotEmpty == true
        ? widget.arabicText!.trim()
        : _safeGetVerse(widget.surah, widget.ayah);
    _translation = widget.translationText?.trim() ?? '';

    if (widget.initialTemplates != null &&
        widget.initialTemplates!.isNotEmpty) {
      _templates = [...widget.initialTemplates!, ..._kBuiltinTemplates];
      _position = _templates.first.posisiDefault;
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
            _position = _templates.first.posisiDefault;
          });
        }
      }
    } catch (_) {
      // Tetap gunakan template bawaan bila offline / server belum tersedia.
    } finally {
      if (mounted) setState(() => _loadingTemplates = false);
    }
  }

  TextStyle _resolveArabicStyle(ShareAyatTemplate tpl) {
    final base = TextStyle(
      fontSize: _arabicFontSize,
      height: 1.75,
      color: tpl.warnaTeks,
      fontWeight: FontWeight.w600,
    );
    switch (tpl.fontArab) {
      case 'ScheherazadeNew':
        return GoogleFonts.scheherazadeNew(textStyle: base);
      case 'NotoNaskhArabic':
        return GoogleFonts.notoNaskhArabic(textStyle: base);
      case 'Lateef':
        return GoogleFonts.lateef(textStyle: base);
      case 'Amiri':
      default:
        return base.copyWith(fontFamily: 'Amiri');
    }
  }

  TextStyle _resolveLatinStyle(
    ShareAyatTemplate tpl, {
    required double fontSize,
    FontWeight weight = FontWeight.normal,
    double height = 1.45,
  }) {
    final base = TextStyle(
      fontSize: fontSize,
      height: height,
      color: tpl.warnaTerjemah,
      fontWeight: weight,
    );
    switch (tpl.fontTerjemah) {
      case 'Merriweather':
        return GoogleFonts.merriweather(textStyle: base);
      case 'Lora':
        return GoogleFonts.lora(textStyle: base);
      case 'PlusJakartaSans':
        return GoogleFonts.plusJakartaSans(textStyle: base);
      case 'Roboto':
      default:
        return base.copyWith(fontFamily: 'Roboto');
    }
  }

  Future<Uint8List?> _renderPngBytes() async {
    final boundary = _captureKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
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

  MainAxisAlignment get _mainAxis => switch (_position) {
        'top' => MainAxisAlignment.start,
        'bottom' => MainAxisAlignment.end,
        _ => MainAxisAlignment.center,
      };

  CrossAxisAlignment get _crossAxis => switch (_textAlign) {
        TextAlign.left => CrossAxisAlignment.start,
        TextAlign.right => CrossAxisAlignment.end,
        _ => CrossAxisAlignment.center,
      };

  @override
  Widget build(BuildContext context) {
    final tpl = _activeTemplate;
    final refLabel = 'QS. ${surahNamesLatin[widget.surah]}:${widget.ayah}';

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
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Center(
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: RepaintBoundary(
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
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 30, 22, 26),
                            child: LayoutBuilder(
                              builder: (context, constraints) =>
                                  SingleChildScrollView(
                                physics: const ClampingScrollPhysics(),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: constraints.maxHeight,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: _mainAxis,
                                    crossAxisAlignment: _crossAxis,
                                    children: [
                                      Text(
                                        _arabic,
                                        textDirection: TextDirection.rtl,
                                        textAlign: _textAlign,
                                        softWrap: true,
                                        style: _resolveArabicStyle(tpl),
                                      ),
                                      if (_showTranslation &&
                                          _translation.isNotEmpty) ...[
                                        const SizedBox(height: 14),
                                        Text(
                                          '"$_translation"',
                                          textAlign: _textAlign,
                                          softWrap: true,
                                          style: _resolveLatinStyle(
                                            tpl,
                                            fontSize: _translationFontSize,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 14),
                                      Text(
                                        refLabel,
                                        textAlign: _textAlign,
                                        style: _resolveLatinStyle(
                                          tpl,
                                          fontSize: 12,
                                          weight: FontWeight.w700,
                                          height: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                const Text(
                  'Desain Background (Potrait)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _templates.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, index) {
                      final item = _templates[index];
                      final selected = index == _selectedIndex;
                      return GestureDetector(
                        onTap: () => setState(() {
                          _selectedIndex = index;
                          _position = item.posisiDefault;
                        }),
                        child: Column(
                          children: [
                            Container(
                              width: 46,
                              height: 54,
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
                            const SizedBox(height: 4),
                            SizedBox(
                              width: 62,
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
                Row(
                  children: [
                    const Text('Ukuran Ayat',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600)),
                    Expanded(
                      child: Slider(
                        min: 18,
                        max: 44,
                        value: _arabicFontSize,
                        onChanged: (v) => setState(() => _arabicFontSize = v),
                      ),
                    ),
                    Text('${_arabicFontSize.round()}'),
                  ],
                ),
                Row(
                  children: [
                    const Text('Terjemahan ',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600)),
                    Expanded(
                      child: Slider(
                        min: 11,
                        max: 24,
                        value: _translationFontSize,
                        onChanged: (v) =>
                            setState(() => _translationFontSize = v),
                      ),
                    ),
                    Text('${_translationFontSize.round()}'),
                  ],
                ),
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
                      selected: {_position},
                      onSelectionChanged: (v) =>
                          setState(() => _position = v.first),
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
                      selected: {_textAlign},
                      onSelectionChanged: (v) =>
                          setState(() => _textAlign = v.first),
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
