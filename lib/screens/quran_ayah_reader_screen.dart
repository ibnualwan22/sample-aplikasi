import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qcf_quran_lite/qcf_quran_lite.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../data/quran_pages.dart';
import '../services/api_service.dart';
import '../services/quran_audio_service.dart';
import '../services/quran_reading_service.dart';
import '../theme/markaz_theme.dart';
import '../widgets/quran_audio_bar.dart';
import '../widgets/quran_reader_header.dart';
import '../widgets/quran_reader_sheets.dart';
import 'quran_share_screen.dart';
import 'quran_tajwid_guide_screen.dart';
import 'tafsir_screen.dart';

/// MODE 2 — baca Al-Qur'an per ayat dengan terjemahan Indonesia & audio.
/// Teks Arab memakai font QCF Hafs + warna tajwid.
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
  final QuranAudioService _audio = QuranAudioService.instance;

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
  Map<int, String> _translations = const {};
  Map<int, String> _transliterations = const {};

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
    _surah = widget.initialSurah.clamp(1, 114);
    _targetAyah = (widget.initialAyah ?? 1).clamp(1, 286);
    _audio.addListener(_onAudioChanged);
    _loadPrefs();
    _loadHighlights();
    _loadTranslation(_surah);
    _recordSurahHistory(_surah, _targetAyah);
  }

  @override
  void dispose() {
    _audio.removeListener(_onAudioChanged);
    super.dispose();
  }

  void _onAudioChanged() {
    if (!mounted) return;
    final s = _audio.currentSurah;
    final a = _audio.currentAyah;
    if (s != null && a != null) {
      if (s != _surah) {
        _goToSurahAyah(s, a);
        return;
      }
      if (_itemScrollController.isAttached) {
        try {
          _itemScrollController.scrollTo(
            index: a,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
          );
        } catch (_) {}
      }
    }
    _loadHighlights();
  }

  Future<void> _recordSurahHistory(int surah, int ayah) async {
    int page = getSurahStartPage(surah);
    try {
      page = getPageNumber(surah, ayah);
    } catch (_) {}
    await QuranReadingService.recordHistory(
      surah: surah,
      ayah: ayah,
      page: page,
      mode: QuranReadingService.modeAyah,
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
    if (_audio.isActive && _audio.currentSurah == _surah) {
      highlights.add(
        HighlightVerse(
          surah: _surah,
          verseNumber: _audio.currentAyah!,
          page: getSurahStartPage(_surah),
          color: MarkazColors.gold.withValues(alpha: 0.38),
        ),
      );
    } else if (widget.initialSurah == _surah && widget.initialAyah != null) {
      highlights.add(
        HighlightVerse(
          surah: _surah,
          verseNumber: widget.initialAyah!,
          page: getSurahStartPage(_surah),
          color: MarkazColors.gold.withValues(alpha: 0.32),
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
            color: MarkazColors.gold.withValues(alpha: 0.28),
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
      if (_itemScrollController.isAttached) {
        _itemScrollController.scrollTo(
          index: target,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut,
        );
      }
      return;
    }
    setState(() {
      _surah = surah.clamp(1, 114);
      _targetAyah = target;
    });
    _loadTranslation(_surah);
    _loadHighlights();
    unawaited(_recordSurahHistory(_surah, _targetAyah));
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

  Future<void> _cyclePaperTheme() async {
    final next = _dark
        ? QuranReadingService.paperWhite
        : QuranReadingService.paperDark;
    setState(() => _paperTheme = next);
    await QuranReadingService.updatePref('paperTheme', next);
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
      paperTheme: _paperTheme,
      ayahFontSize: _fontSize,
      translationFontSize: _translationFontSize,
      showTranslation: _showTranslation,
      showTransliteration: _showTransliteration,
      qariCode: _qariCode,
      audioAutoNext: _audioAutoNext,
      audioRepeat: _audioRepeat,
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

  void _openAyahMenu(int surah, int verse) {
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
      onPlayAudio: () => _audio.playAyah(surah, verse),
      onShareAyah: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => QuranShareScreen(
              surah: surah,
              ayah: verse,
              translationText: _translations[verse],
            ),
          ),
        );
      },
      onAfterChange: _loadHighlights,
    );
  }

  @override
  Widget build(BuildContext context) {
    final juz = getJuzForPage(getSurahStartPage(_surah));
    return Scaffold(
      backgroundColor: _paperColor,
      appBar: QuranReaderHeader(
        line1: 'Surah $_surah • Juz $juz',
        line2: surahNamesLatin[_surah],
        isDark: _dark,
        onBack: () => Navigator.of(context).pop(),
        onPillTap: _openJump,
        onFontSize: _openFontSize,
        onInfo: () => showQuranSurahInfoSheet(context, surah: _surah),
        onToggleDark: _cyclePaperTheme,
        onSettings: _openSettings,
      ),
      bottomNavigationBar: QuranAudioBar(isDark: _dark),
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
          onWordTap: (surah, verse, _, __) => _openAyahMenu(surah, verse),
          onAyahNumberTap: _openAyahMenu,
          onLongPress: (surah, verse, _) => _openAyahMenu(surah, verse),
          ayahBuilder: (context, surah, verse, page, ayahWidget,
              isHighlighted, highlightColor) {
            Widget arab = ayahWidget;
            if (isHighlighted) {
              arab = Container(
                decoration: BoxDecoration(
                  color: highlightColor.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                child: arab,
              );
            }
            final translation = _translations[verse];
            final transliteration = _transliterations[verse];
            final hasTr =
                _showTranslation && translation != null && translation.isNotEmpty;
            final hasTl = _showTransliteration &&
                transliteration != null &&
                transliteration.isNotEmpty;
            return InkWell(
              onTap: () => _openAyahMenu(surah, verse),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    arab,
                    if (hasTr || hasTl) ...[
                      const SizedBox(height: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: _dark
                              ? const Color(0xFF1E1B16)
                              : _paperTheme == QuranReadingService.paperWhite
                                  ? MarkazColors.ivory
                                  : MarkazColors.tint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (hasTl)
                              Padding(
                                padding: EdgeInsets.only(bottom: hasTr ? 4 : 0),
                                child: Text(
                                  transliteration,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                    fontSize:
                                        (_translationFontSize - 1).clamp(11, 17),
                                    fontStyle: FontStyle.italic,
                                    color: _dark
                                        ? Colors.white60
                                        : MarkazColors.muted,
                                  ),
                                ),
                              ),
                            if (hasTr)
                              Text(
                                translation,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                  fontSize: _translationFontSize,
                                  height: 1.6,
                                  color: _dark ? Colors.white : MarkazColors.ink,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
