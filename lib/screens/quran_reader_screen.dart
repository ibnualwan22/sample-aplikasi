import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qcf_quran_lite/qcf_quran_lite.dart';

import '../data/quran_pages.dart';
import '../services/quran_audio_service.dart';
import '../services/quran_reading_service.dart';
import '../theme/markaz_theme.dart';
import '../widgets/quran_audio_bar.dart';
import '../widgets/quran_reader_header.dart';
import '../widgets/quran_reader_sheets.dart';
import 'quran_share_screen.dart';
import 'quran_tajwid_guide_screen.dart';
import 'tafsir_screen.dart';

/// MODE 1 — baca Al-Qur'an per halaman (mushaf Madani, 604 halaman)
/// dengan font QCF Hafs + warna tajwid.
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
  String _paperTheme = QuranReadingService.paperWhite;
  bool _tajwidOn = true;
  bool _showTranslation = true;
  bool _showTransliteration = true;
  double _fontSize = 26;
  double _translationFontSize = 14;
  String _qariCode = '05';
  bool _audioAutoNext = true;
  bool _audioRepeat = false;
  List<HighlightVerse> _highlights = const [];
  final QuranAudioService _audio = QuranAudioService.instance;
  bool _isFullscreen = false;

  bool get _dark => _paperTheme == QuranReadingService.paperDark;

  Color get _paperColor {
    switch (_paperTheme) {
      case QuranReadingService.paperCream:
        return MarkazColors.ivory;
      case QuranReadingService.paperDark:
        return Colors.black;
      case QuranReadingService.paperWhite:
      default:
        return Colors.white;
    }
  }

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, 604);
    _controller = PageController(initialPage: _currentPage - 1);
    _audio.addListener(_onAudioChanged);
    _loadPrefs();
    _loadHighlights();
    _recordPageHistory(_currentPage);
  }

  @override
  void dispose() {
    if (_isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _audio.removeListener(_onAudioChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onAudioChanged() {
    if (!mounted) return;
    final s = _audio.currentSurah;
    final a = _audio.currentAyah;
    if (s != null && a != null) {
      try {
        final audioPage = getPageNumber(s, a);
        if (audioPage != _currentPage && _controller.hasClients) {
          _controller.animateToPage(
            audioPage - 1,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      } catch (_) {}
    }
    _loadHighlights();
  }

  Future<void> _recordPageHistory(int page) async {
    final surah = _surahOfPage(page);
    int ayah = 1;
    try {
      final data = getPageData(page);
      if (data.isNotEmpty) ayah = data.first['start'] as int;
    } catch (_) {}
    await QuranReadingService.recordHistory(
      surah: surah,
      ayah: ayah,
      page: page,
      mode: QuranReadingService.modePage,
    );
  }

  Future<void> _loadPrefs() async {
    final prefs = await QuranReadingService.getPrefs();
    if (!mounted) return;
    setState(() {
      _paperTheme =
          (prefs['paperTheme'] as String?) ?? QuranReadingService.paperWhite;
      _tajwidOn = prefs['tajwidOn'] != false;
      _showTranslation = prefs['showTranslation'] != false;
      _showTransliteration = prefs['showTransliteration'] != false;
      final size = prefs['ayahFontSize'];
      if (size is num) _fontSize = size.toDouble();
      final trSize = prefs['translationFontSize'];
      if (trSize is num) _translationFontSize = trSize.toDouble();
      _qariCode = (prefs['qariCode'] as String?) ?? '05';
      _audioAutoNext = prefs['audioAutoNext'] != false;
      _audioRepeat = prefs['audioRepeat'] == true;
    });
  }

  Future<void> _loadHighlights() async {
    final highlights = <HighlightVerse>[];
    if (_audio.isActive) {
      final s = _audio.currentSurah!;
      final a = _audio.currentAyah!;
      int p = _currentPage;
      try {
        p = getPageNumber(s, a);
      } catch (_) {}
      highlights.add(
        HighlightVerse(
          surah: s,
          verseNumber: a,
          page: p,
          color: MarkazColors.gold.withValues(alpha: 0.38),
        ),
      );
    } else if (widget.initialSurah != null && widget.initialAyah != null) {
      highlights.add(
        HighlightVerse(
          surah: widget.initialSurah!,
          verseNumber: widget.initialAyah!,
          page: _currentPage,
          color: MarkazColors.gold.withValues(alpha: 0.32),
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
            color: MarkazColors.gold.withValues(alpha: 0.28),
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

  Future<void> _cyclePaperTheme() async {
    final next = _dark
        ? QuranReadingService.paperWhite
        : QuranReadingService.paperDark;
    setState(() => _paperTheme = next);
    await QuranReadingService.updatePref('paperTheme', next);
  }

  void _toggleFullscreen() {
    setState(() => _isFullscreen = !_isFullscreen);
    SystemChrome.setEnabledSystemUIMode(
      _isFullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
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

  void _openSettings() {
    showQuranReaderSettings(
      context,
      tajwidOn: _tajwidOn,
      paperTheme: _paperTheme,
      ayahFontSize: _fontSize,
      translationFontSize: _translationFontSize,
      showTranslation: _showTranslation,
      showTransliteration: _showTransliteration,
      qariCode: _qariCode,
      audioAutoNext: _audioAutoNext,
      audioRepeat: _audioRepeat,
      isPageMode: true,
      onTajwidChanged: (v) async {
        setState(() => _tajwidOn = v);
        await QuranReadingService.updatePref('tajwidOn', v);
      },
      onPaperThemeChanged: (v) async {
        setState(() => _paperTheme = v);
        await QuranReadingService.updatePref('paperTheme', v);
      },
      onFontSizeChanged: (size) async {
        setState(() => _fontSize = size);
        await QuranReadingService.updatePref('ayahFontSize', size);
      },
      onTranslationFontSizeChanged: (size) async {
        setState(() => _translationFontSize = size);
        await QuranReadingService.updatePref('translationFontSize', size);
      },
      onShowTranslationChanged: (v) async {
        setState(() => _showTranslation = v);
        await QuranReadingService.updatePref('showTranslation', v);
      },
      onShowTransliterationChanged: (v) async {
        setState(() => _showTransliteration = v);
        await QuranReadingService.updatePref('showTransliteration', v);
      },
      onQariChanged: (code) async {
        setState(() => _qariCode = code);
        await QuranReadingService.updatePref('qariCode', code);
        unawaited(_audio.syncPrefs());
      },
      onAudioAutoNextChanged: (v) async {
        setState(() => _audioAutoNext = v);
        await QuranReadingService.updatePref('audioAutoNext', v);
        unawaited(_audio.syncPrefs());
      },
      onAudioRepeatChanged: (v) async {
        setState(() => _audioRepeat = v);
        await QuranReadingService.updatePref('audioRepeat', v);
        unawaited(_audio.syncPrefs());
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

  void _openAyahMenu(int surah, int verse) {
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
      showTafsir: true,
      isDark: _dark,
      onOpenTafsir: () => _openTafsir(surah, verse),
      onPlayAudio: () => _audio.playAyah(surah, verse),
      onShareAyah: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => QuranShareScreen(surah: surah, ayah: verse),
          ),
        );
      },
      onAfterChange: _loadHighlights,
    );
  }

  @override
  Widget build(BuildContext context) {
    final surah = _surahOfPage(_currentPage);
    final juz = getJuzForPage(_currentPage);
    final screenW = MediaQuery.sizeOf(context).width;
    final scale = (_fontSize / 26.0).clamp(0.84, 1.38);
    final baseH = _isFullscreen
        ? (screenW * 0.08).clamp(26.0, 48.0)
        : (screenW * 0.072).clamp(24.0, 44.0);
    final baseTop = _isFullscreen ? 22.0 : 20.0;
    final baseBottom = _isFullscreen ? 14.0 : 12.0;
    final hPad = scale <= 1.0
        ? baseH + (1.0 - scale) * 90.0
        : (baseH - (scale - 1.0) * 28.0).clamp(14.0, baseH);
    final extraV = scale <= 1.0 ? (1.0 - scale) * 150.0 : 0.0;
    final pagePadding = EdgeInsets.fromLTRB(
      hPad,
      baseTop + extraV,
      hPad,
      baseBottom + extraV,
    );

    return PopScope(
      canPop: !_isFullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isFullscreen) _toggleFullscreen();
      },
      child: Scaffold(
        backgroundColor: _paperColor,
        appBar: _isFullscreen
            ? null
            : QuranReaderHeader(
                line1: 'Hal. $_currentPage • Juz $juz',
                line2: surahNamesLatin[surah],
                isDark: _dark,
                onBack: () => Navigator.of(context).pop(),
                onPillTap: _openJump,
                onFontSize: _openFontSize,
                onInfo: () => showQuranSurahInfoSheet(context, surah: surah),
                onFullscreen: _toggleFullscreen,
                onToggleDark: _cyclePaperTheme,
                onSettings: _openSettings,
              ),
        bottomNavigationBar:
            _isFullscreen ? null : QuranAudioBar(isDark: _dark),
        body: SafeArea(
          top: _isFullscreen,
          bottom: true,
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final pageView = QuranPageView(
                    pageController: _controller,
                    isTajweed: _tajwidOn,
                    isDarkMode: _dark,
                    pageBackgroundColor: _paperColor,
                    pagePadding: pagePadding,
                    twoPagePadding:
                        const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
                    highlights: _highlights,
                    bottomBarBuilder: (_, pageNum) => Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 2),
                      child: Text(
                        '$pageNum',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: _dark ? Colors.white54 : MarkazColors.muted,
                        ),
                      ),
                    ),
                    onPageChanged: (page) {
                      setState(() => _currentPage = page);
                      unawaited(_recordPageHistory(page));
                    },
                    onWordTap: (surah, verse, _, __) =>
                        _openAyahMenu(surah, verse),
                    onAyahNumberTap: _openAyahMenu,
                    onLongPress: _openAyahMenu,
                  );
                  if (scale > 1.0 && constraints.maxHeight.isFinite) {
                    return SingleChildScrollView(
                      child: SizedBox(
                        height: constraints.maxHeight * scale,
                        child: pageView,
                      ),
                    );
                  }
                  return pageView;
                },
              ),
              if (_isFullscreen)
                Positioned(
                  top: 8,
                  right: 12,
                  child: Tooltip(
                    message: 'Keluar layar penuh',
                    child: Material(
                      color: (_dark ? Colors.white : MarkazColors.ink)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _toggleFullscreen,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.fullscreen_exit_rounded,
                                size: 18,
                                color: _dark ? Colors.white : MarkazColors.ink,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Hal. $_currentPage',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      _dark ? Colors.white : MarkazColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
