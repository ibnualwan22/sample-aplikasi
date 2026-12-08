import 'package:flutter/material.dart';
import 'package:qcf_quran_lite/qcf_quran_lite.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../data/quran_pages.dart';
import '../services/api_service.dart';
import '../services/quran_reading_service.dart';
import '../theme/markaz_theme.dart';
import '../widgets/quran_reader_header.dart';
import '../widgets/quran_reader_sheets.dart';
import 'quran_tajwid_guide_screen.dart';
import 'tafsir_screen.dart';

/// MODE 2 — baca Al-Qur'an per ayat dengan terjemahan Indonesia di
/// bawah tiap ayat. Teks Arab memakai font QCF Hafs + warna tajwid.
///
/// Terjemahan diambil dari [ApiService.getSurahDetail] (cache
/// [QuranCacheService] + API equran, sama seperti [SurahDetailScreen]).
class QuranAyahReaderScreen extends StatefulWidget {
  const QuranAyahReaderScreen({
    super.key,
    required this.initialSurah,
    this.initialAyah,
  });

  final int initialSurah;
  final int? initialAyah;

  @override
  State<QuranAyahReaderScreen> createState() => _QuranAyahReaderScreenState();
}

class _QuranAyahReaderScreenState extends State<QuranAyahReaderScreen> {
  late int _surah;
  late int _targetAyah;
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener =
      ItemPositionsListener.create();

  bool _dark = false;
  bool _tajwidOn = true;
  double _fontSize = 26;
  List<HighlightVerse> _highlights = const [];
  Map<int, String> _translations = const {};
  Map<int, String> _transliterations = const {};

  @override
  void initState() {
    super.initState();
    _surah = widget.initialSurah.clamp(1, 114);
    _targetAyah = (widget.initialAyah ?? 1).clamp(1, 286);
    _loadPrefs();
    _loadHighlights();
    _loadTranslation(_surah);
  }

  Future<void> _loadPrefs() async {
    final prefs = await QuranReadingService.getPrefs();
    if (!mounted) return;
    setState(() {
      _dark = prefs['readerDark'] == true;
      _tajwidOn = prefs['tajwidOn'] != false;
      final size = prefs['ayahFontSize'];
      if (size is num) _fontSize = size.toDouble();
    });
  }

  Future<void> _loadHighlights() async {
    final highlights = <HighlightVerse>[];
    if (widget.initialSurah == _surah && widget.initialAyah != null) {
      highlights.add(
        HighlightVerse(
          surah: _surah,
          verseNumber: widget.initialAyah!,
          page: getSurahStartPage(_surah),
          color: MarkazColors.gold.withValues(alpha: 0.35),
        ),
      );
    } else {
      final last = await QuranReadingService.getLastRead();
      if (last != null &&
          last['surah'] == _surah &&
          last['ayah'] is int &&
          last['page'] is int) {
        highlights.add(
          HighlightVerse(
            surah: _surah,
            verseNumber: last['ayah'] as int,
            page: last['page'] as int,
            color: MarkazColors.gold.withValues(alpha: 0.35),
          ),
        );
      }
    }
    if (!mounted) return;
    setState(() => _highlights = highlights);
  }

  Future<void> _loadTranslation(int surah) async {
    try {
      final data = await ApiService.getSurahDetail(surah);
      final translations = <int, String>{};
      final transliterations = <int, String>{};
      final ayahs = data?['ayahs'] as List<dynamic>? ?? const [];
      for (final item in ayahs) {
        final map = item as Map<String, dynamic>;
        final num = map['ayah_number'];
        if (num is int) {
          final tr = map['translation'];
          if (tr is String && tr.isNotEmpty) translations[num] = tr;
          final tl = map['transliteration'];
          if (tl is String && tl.isNotEmpty) transliterations[num] = tl;
        }
      }
      if (!mounted || surah != _surah) return;
      setState(() {
        _translations = translations;
        _transliterations = transliterations;
      });
    } catch (_) {
      // Terjemahan gagal dimuat — ayat tetap tampil tanpa terjemahan.
    }
  }

  void _goToSurahAyah(int surah, int ayah) {
    final target = ayah.clamp(1, 286);
    if (surah == _surah) {
      _itemScrollController.scrollTo(
        index: target,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
      return;
    }
    setState(() {
      _surah = surah.clamp(1, 114);
      _targetAyah = target;
    });
    _loadTranslation(_surah);
    _loadHighlights();
  }

  void _goToPage(int page) {
    try {
      final data = getPageData(page);
      if (data.isEmpty) return;
      final first = data.first;
      _goToSurahAyah(first['surah'] as int, first['start'] as int);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Halaman tidak ditemukan')),
      );
    }
  }

  Future<void> _toggleDark() async {
    setState(() => _dark = !_dark);
    await QuranReadingService.updatePref('readerDark', _dark);
  }

  void _openJump() {
    showQuranJumpSheet(
      context,
      currentPage: getSurahStartPage(_surah),
      onJumpToSurah: (surah) => _goToSurahAyah(surah, 1),
      onJumpToPage: _goToPage,
    );
  }

  void _openFontSize() {
    showQuranFontSizeSheet(
      context,
      currentSize: _fontSize,
      onSelected: (size) async {
        setState(() => _fontSize = size);
        await QuranReadingService.updatePref('ayahFontSize', size);
      },
    );
  }

  void _openSettings() {
    showQuranReaderSettings(
      context,
      tajwidOn: _tajwidOn,
      isDark: _dark,
      ayahFontSize: _fontSize,
      onTajwidChanged: (v) async {
        setState(() => _tajwidOn = v);
        await QuranReadingService.updatePref('tajwidOn', v);
      },
      onDarkChanged: (v) async {
        setState(() => _dark = v);
        await QuranReadingService.updatePref('readerDark', v);
      },
      onFontSizeChanged: (size) async {
        setState(() => _fontSize = size);
        await QuranReadingService.updatePref('ayahFontSize', size);
      },
      onOpenGuide: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const QuranTajwidGuideScreen(),
          ),
        );
      },
    );
  }

  void _openTafsir(int surah, int ayah) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.94,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: TafsirScreen(initialSurah: surah, initialAyah: ayah),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final juz = getJuzForPage(getSurahStartPage(_surah));
    return Scaffold(
      backgroundColor: _dark ? Colors.black : MarkazColors.ivory,
      appBar: QuranReaderHeader(
        line1: 'Surah $_surah • Juz $juz',
        line2: surahNamesLatin[_surah],
        isDark: _dark,
        onBack: () => Navigator.of(context).pop(),
        onPillTap: _openJump,
        onFontSize: _openFontSize,
        onInfo: () => showQuranSurahInfoSheet(context, surah: _surah),
        onJump: _openJump,
        onToggleDark: _toggleDark,
        onSettings: _openSettings,
      ),
      body: SafeArea(
        top: false,
        child: QuranSurahListView(
          // Kunci per surah: ganti surah membangun ulang daftar dengan
          // initialScrollIndex yang baru.
          key: ValueKey('ayah_reader_$_surah'),
          surahNumber: _surah,
          itemScrollController: _itemScrollController,
          itemPositionsListener: _itemPositionsListener,
          initialScrollIndex: _targetAyah,
          isTajweed: _tajwidOn,
          isDarkMode: _dark,
          fontSize: _fontSize,
          highlights: _highlights,
          onLongPress: (surah, verse, details) {
            int page = getSurahStartPage(surah);
            try {
              page = getPageNumber(surah, verse);
            } catch (_) {}
            showQuranAyahMenu(
              context,
              surah: surah,
              ayah: verse,
              page: page,
              mode: QuranReadingService.modeAyah,
              showTafsir: true,
              isDark: _dark,
              onOpenTafsir: () => _openTafsir(surah, verse),
              onAfterChange: _loadHighlights,
            );
          },
          ayahBuilder:
              (context, surah, verse, page, ayahWidget, isHighlighted, highlightColor) {
            Widget arab = ayahWidget;
            if (isHighlighted) {
              arab = Container(
                decoration: BoxDecoration(
                  color: highlightColor.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 2,
                ),
                child: arab,
              );
            }
            final translation = _translations[verse];
            final transliteration = _transliterations[verse];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                arab,
                if (translation != null && translation.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      color: _dark
                          ? const Color(0xFF1E1B16)
                          : MarkazColors.tint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (transliteration != null &&
                            transliteration.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              transliteration,
                              style: TextStyle(
                                fontSize: 13,
                                fontStyle: FontStyle.italic,
                                color: _dark
                                    ? Colors.white60
                                    : MarkazColors.muted,
                              ),
                            ),
                          ),
                        Text(
                          translation,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.6,
                            color: _dark ? Colors.white : MarkazColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],
            );
          },
        ),
      ),
    );
  }
}
