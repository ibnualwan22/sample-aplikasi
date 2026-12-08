import 'package:flutter/material.dart';
import 'package:qcf_quran_lite/qcf_quran_lite.dart';

import '../data/quran_pages.dart';
import '../services/quran_reading_service.dart';
import '../theme/markaz_theme.dart';
import '../widgets/quran_reader_header.dart';
import '../widgets/quran_reader_sheets.dart';
import 'quran_tajwid_guide_screen.dart';

/// MODE 1 — baca Al-Qur'an per halaman (mushaf Madani, 604 halaman)
/// dengan font QCF Hafs + warna tajwid, ala NU Online.
///
/// Palet aplikasi: latar ink di header, pil emas, halaman terang ivory
/// / gelap hitam. TIDAK ada hijau/teal di fitur ini.
class QuranReaderScreen extends StatefulWidget {
  const QuranReaderScreen({
    super.key,
    required this.initialPage,
    this.initialSurah,
    this.initialAyah,
  });

  /// Halaman awal, 1–604.
  final int initialPage;

  /// Ayat yang disorot saat dibuka (dari panduan tajwid / penanda).
  final int? initialSurah;
  final int? initialAyah;

  @override
  State<QuranReaderScreen> createState() => _QuranReaderScreenState();
}

class _QuranReaderScreenState extends State<QuranReaderScreen> {
  late final PageController _controller;
  late int _currentPage;
  bool _dark = false;
  bool _tajwidOn = true;
  double _fontSize = 26;
  List<HighlightVerse> _highlights = const [];

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, 604);
    _controller = PageController(initialPage: _currentPage - 1);
    _loadPrefs();
    _loadHighlights();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
    if (widget.initialSurah != null && widget.initialAyah != null) {
      highlights.add(
        HighlightVerse(
          surah: widget.initialSurah!,
          verseNumber: widget.initialAyah!,
          page: _currentPage,
          color: MarkazColors.gold.withValues(alpha: 0.35),
        ),
      );
    } else {
      final last = await QuranReadingService.getLastRead();
      if (last != null &&
          last['surah'] is int &&
          last['ayah'] is int &&
          last['page'] is int) {
        highlights.add(
          HighlightVerse(
            surah: last['surah'] as int,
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

  int _surahOfPage(int page) {
    try {
      final data = getPageData(page);
      if (data.isNotEmpty) return data.first['surah'] as int;
    } catch (_) {}
    return getSurahForPage(page);
  }

  Future<void> _toggleDark() async {
    setState(() => _dark = !_dark);
    await QuranReadingService.updatePref('readerDark', _dark);
  }

  void _openJump() {
    showQuranJumpSheet(
      context,
      currentPage: _currentPage,
      onJumpToSurah: (surah) {
        _controller.jumpToPage(getSurahStartPage(surah) - 1);
      },
      onJumpToPage: (page) {
        _controller.jumpToPage(page - 1);
      },
    );
  }

  void _openFontSize() {
    showQuranFontSizeSheet(
      context,
      currentSize: _fontSize,
      noteMushaf: true,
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

  void _onLongPressAyah(int surah, int verse) {
    int page = _currentPage;
    try {
      page = getPageNumber(surah, verse);
    } catch (_) {}
    showQuranAyahMenu(
      context,
      surah: surah,
      ayah: verse,
      page: page,
      mode: QuranReadingService.modePage,
      isDark: _dark,
      onAfterChange: _loadHighlights,
    );
  }

  @override
  Widget build(BuildContext context) {
    final surah = _surahOfPage(_currentPage);
    final juz = getJuzForPage(_currentPage);
    return Scaffold(
      backgroundColor: _dark ? Colors.black : MarkazColors.ivory,
      appBar: QuranReaderHeader(
        line1: 'Halaman $_currentPage, Juz $juz',
        line2: surahNamesLatin[surah],
        isDark: _dark,
        onBack: () => Navigator.of(context).pop(),
        onPillTap: _openJump,
        onFontSize: _openFontSize,
        onInfo: () => showQuranSurahInfoSheet(context, surah: surah),
        onJump: _openJump,
        onToggleDark: _toggleDark,
        onSettings: _openSettings,
      ),
      body: SafeArea(
        top: false,
        child: QuranPageView(
          pageController: _controller,
          isTajweed: _tajwidOn,
          isDarkMode: _dark,
          highlights: _highlights,
          onPageChanged: (page) => setState(() => _currentPage = page),
          onLongPress: _onLongPressAyah,
        ),
      ),
    );
  }
}
