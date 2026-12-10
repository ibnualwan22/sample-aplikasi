import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qcf_quran_lite/qcf_quran_lite.dart';

import '../data/quran_pages.dart';
import '../services/quran_audio_service.dart';
import '../services/quran_reading_service.dart';
import '../theme/markaz_theme.dart';

void _showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}

/// Salin teks ayat (Arab + rujukan) ke clipboard.
Future<void> copyQuranAyah(
  BuildContext context, {
  required int surah,
  required int ayah,
}) async {
  String text;
  try {
    final arab = getVerse(surah, ayah);
    text = '$arab\n(QS. ${surahNamesLatin[surah]} $surah: Ayat $ayah)';
  } catch (_) {
    text = 'QS. ${surahNamesLatin[surah]} $surah: Ayat $ayah';
  }
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) _showSnack(context, 'Ayat disalin');
}

/// Menu ketuk/tekan-lama ayat: audio, tafsir, terakhir dibaca,
/// bookmark, tajwid, salin, dan bagikan ayat.
Future<void> showQuranAyahMenu(
  BuildContext context, {
  required int surah,
  required int ayah,
  required int page,
  required String mode,
  bool showTafsir = true,
  required bool isDark,
  VoidCallback? onOpenTafsir,
  VoidCallback? onPlayAudio,
  VoidCallback? onShareAyah,
  VoidCallback? onAfterChange,
}) async {
  final outerContext = context;
  final alreadyBookmarked = await QuranReadingService.isBookmarked(
    surah: surah,
    ayah: ayah,
    page: page,
  );
  if (!outerContext.mounted) return;
  await showModalBottomSheet<void>(
    context: outerContext,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  'QS. ${surahNamesLatin[surah]} $surah: Ayat $ayah',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              if (onPlayAudio != null)
                ListTile(
                  leading: _menuIcon(Icons.play_circle_outline, MarkazColors.tint),
                  title: const Text('Putar audio ayat'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onPlayAudio();
                  },
                ),
              if (showTafsir && onOpenTafsir != null)
                ListTile(
                  leading: _menuIcon(Icons.menu_book, MarkazColors.tint),
                  title: const Text('Lihat tafsir'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onOpenTafsir();
                  },
                ),
              ListTile(
                leading: _menuIcon(Icons.bookmark, MarkazColors.tint),
                title: const Text('Tandai terakhir dibaca'),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await QuranReadingService.saveLastRead(
                    surah: surah,
                    ayah: ayah,
                    page: page,
                    mode: mode,
                  );
                  if (outerContext.mounted) {
                    _showSnack(
                      outerContext,
                      'Ditandai sebagai terakhir dibaca',
                    );
                  }
                  onAfterChange?.call();
                },
              ),
              ListTile(
                leading: _menuIcon(
                  alreadyBookmarked ? Icons.bookmark_remove : Icons.bookmarks,
                  MarkazColors.tint,
                ),
                title: Text(
                  alreadyBookmarked ? 'Hapus bookmark' : 'Tambah bookmark',
                ),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  if (alreadyBookmarked) {
                    await QuranReadingService.removeBookmark(
                      QuranReadingService.bookmarkId(
                        surah: surah,
                        ayah: ayah,
                        page: page,
                      ),
                    );
                    if (outerContext.mounted) {
                      _showSnack(outerContext, 'Bookmark dihapus');
                    }
                  } else {
                    await QuranReadingService.addBookmark(
                      surah: surah,
                      ayah: ayah,
                      page: page,
                      mode: mode,
                    );
                    if (outerContext.mounted) {
                      _showSnack(outerContext, 'Bookmark ditambahkan');
                    }
                  }
                  onAfterChange?.call();
                },
              ),
              ListTile(
                leading: _menuIcon(Icons.palette, MarkazColors.tint),
                title: const Text('Lihat tajwid ayat ini'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  showQuranAyahTajwidSheet(
                    outerContext,
                    surah: surah,
                    ayah: ayah,
                    isDark: isDark,
                  );
                },
              ),
              ListTile(
                leading: _menuIcon(Icons.copy, MarkazColors.tint),
                title: const Text('Salin ayat'),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await copyQuranAyah(
                    outerContext,
                    surah: surah,
                    ayah: ayah,
                  );
                },
              ),
              ListTile(
                leading: _menuIcon(Icons.share_outlined, MarkazColors.tint),
                title: const Text('Bagikan ayat'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  if (onShareAyah != null) {
                    onShareAyah();
                  } else {
                    copyQuranAyah(outerContext, surah: surah, ayah: ayah);
                  }
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
}

Widget _menuIcon(IconData icon, Color background) {
  return Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, size: 20, color: MarkazColors.ink),
  );
}

/// Sheet hukum tajwid satu ayat: teks ayat yang huruf-hurufnya diwarnai
/// per hukum + daftar hukum yang terkandung di dalamnya.
Future<void> showQuranAyahTajwidSheet(
  BuildContext context, {
  required int surah,
  required int ayah,
  required bool isDark,
}) async {
  List<List<TajweedLetterRule>> ayahRules = const [];
  String ayahText = '';
  try {
    ayahRules = getAyahTajweedRules(
      surah,
      ayah,
      includeNaturalMadd: false,
      includeTafkhim: true,
    );
    ayahText = getVerse(surah, ayah);
  } catch (_) {
    ayahRules = const [];
  }

  // Kelompokkan huruf per hukum (untuk daftar di bawah teks).
  final Map<TajweedRule, List<String>> byRule = {};
  for (final wordRules in ayahRules) {
    for (final entry in wordRules) {
      byRule.putIfAbsent(entry.rule, () => []);
      if (!byRule[entry.rule]!.contains(entry.letter)) {
        byRule[entry.rule]!.add(entry.letter);
      }
    }
  }

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final ink = isDark ? Colors.white : MarkazColors.ink;
      final muted = isDark ? Colors.white70 : MarkazColors.muted;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tajwid — QS. ${surahNamesLatin[surah]} $surah: Ayat $ayah',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: ink,
                ),
              ),
              const SizedBox(height: 12),
              if (ayahText.isEmpty)
                Text(
                  'Tidak dapat memuat hukum tajwid ayat ini.',
                  style: TextStyle(color: muted),
                )
              else ...[
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text.rich(
                    TextSpan(
                      children: _coloredAyahSpans(ayahText, ayahRules, isDark),
                      style: QuranTextStyles.tajweedHafsStyle(
                        fontSize: 24,
                        color: ink,
                      ),
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
                const SizedBox(height: 12),
                if (byRule.isEmpty)
                  Text(
                    'Ayat ini tidak mengandung hukum tajwid khusus di luar mad tabii.',
                    style: TextStyle(color: muted),
                  )
                else
                  ...byRule.entries.map((entry) {
                    final rule = entry.key;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            margin: const EdgeInsets.only(top: 2),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? MushafColors.dark.tajweedColor(rule)
                                  : rule.color,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  rule.englishName,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: ink,
                                  ),
                                ),
                                Text(
                                  '${rule.label} — huruf: ${entry.value.join(' ')}',
                                  style: TextStyle(color: muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// Pecah teks ayat per kata (seperti yang dipakai API tajwid) lalu warnai
/// huruf per hukum. Token nomor ayat di akhir dibuang.
List<InlineSpan> _coloredAyahSpans(
  String ayahText,
  List<List<TajweedLetterRule>> ayahRules,
  bool isDark,
) {
  final words = ayahText
      .replaceAll('\n', ' ')
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isNotEmpty &&
      RegExp(r'^[\u0660-\u0669\u06F0-\u06F90-9\u06DD]+$')
          .hasMatch(words.last)) {
    words.removeLast();
  }
  final spans = <InlineSpan>[];
  for (var wi = 0; wi < words.length; wi++) {
    final word = words[wi];
    final rules = wi < ayahRules.length
        ? ayahRules[wi]
        : const <TajweedLetterRule>[];
    final sorted = [...rules]
      ..sort((a, b) => a.start.compareTo(b.start));
    var cursor = 0;
    for (final r in sorted) {
      if (r.start < cursor || r.end > word.length || r.end <= r.start) {
        continue;
      }
      if (r.start > cursor) {
        spans.add(TextSpan(text: word.substring(cursor, r.start)));
      }
      spans.add(
        TextSpan(
          text: word.substring(r.start, r.end),
          style: TextStyle(
            color: isDark
                ? MushafColors.dark.tajweedColor(r.rule)
                : r.rule.color,
          ),
        ),
      );
      cursor = r.end;
    }
    if (cursor < word.length) {
      spans.add(TextSpan(text: word.substring(cursor)));
    }
    if (wi < words.length - 1) spans.add(const TextSpan(text: ' '));
  }
  return spans;
}

/// Sheet lompat: daftar 114 surah (dengan cari) + nomor halaman.
Future<void> showQuranJumpSheet(
  BuildContext context, {
  required int currentPage,
  required void Function(int surah) onJumpToSurah,
  required void Function(int page) onJumpToPage,
}) async {
  final pageController = TextEditingController(
    text: currentPage.toString(),
  );
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      String query = '';
      return StatefulBuilder(
        builder: (context, setSheetState) {
          final filtered = List.generate(114, (i) => i + 1).where((n) {
            if (query.trim().isEmpty) return true;
            final q = query.trim().toLowerCase();
            final latin = surahNamesLatin[n].toLowerCase();
            if (latin.contains(q)) return true;
            if ('$n' == q) return true;
            try {
              return getSurahNameArabic(n).contains(query.trim());
            } catch (_) {
              return false;
            }
          }).toList();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.85,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: Text(
                      'Lompat',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: pageController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Nomor halaman (1–604)',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () {
                            final page =
                                int.tryParse(pageController.text.trim());
                            if (page != null && page >= 1 && page <= 604) {
                              Navigator.pop(sheetContext);
                              onJumpToPage(page);
                            } else {
                              _showSnack(
                                sheetContext,
                                'Nomor halaman harus 1–604',
                              );
                            }
                          },
                          child: const Text('Pergi'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextField(
                      decoration: const InputDecoration(
                        labelText: 'Cari surah',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (v) => setSheetState(() => query = v),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final n = filtered[index];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: MarkazColors.tint,
                            foregroundColor: MarkazColors.ink,
                            child: Text('$n'),
                          ),
                          title: Text(surahNamesLatin[n]),
                          trailing: Builder(
                            builder: (context) {
                              try {
                                return Text(
                                  getSurahNameArabic(n),
                                  style: const TextStyle(
                                    fontFamily: 'Amiri',
                                    fontSize: 18,
                                  ),
                                );
                              } catch (_) {
                                return const SizedBox.shrink();
                              }
                            },
                          ),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            onJumpToSurah(n);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Sheet pengaturan reader: tema kertas, tajwid, terjemahan, transliterasi,
/// ukuran huruf Arab & terjemahan, audio (qari, auto-next, repeat), dan Panduan Tajwid.
Future<void> showQuranReaderSettings(
  BuildContext context, {
  required bool tajwidOn,
  required String paperTheme,
  required double ayahFontSize,
  required double translationFontSize,
  required bool showTranslation,
  required bool showTransliteration,
  required String qariCode,
  required bool audioAutoNext,
  required bool audioRepeat,
  bool isPageMode = false,
  required ValueChanged<bool> onTajwidChanged,
  required ValueChanged<String> onPaperThemeChanged,
  required ValueChanged<double> onFontSizeChanged,
  required ValueChanged<double> onTranslationFontSizeChanged,
  required ValueChanged<bool> onShowTranslationChanged,
  required ValueChanged<bool> onShowTransliterationChanged,
  required ValueChanged<String> onQariChanged,
  required ValueChanged<bool> onAudioAutoNextChanged,
  required ValueChanged<bool> onAudioRepeatChanged,
  required VoidCallback onOpenGuide,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      bool tajwid = tajwidOn;
      String paper = paperTheme;
      double fontSize = ayahFontSize;
      double trSize = translationFontSize;
      bool translation = showTranslation;
      bool transliteration = showTransliteration;
      String qari = qariCode;
      bool autoNext = audioAutoNext;
      bool repeat = audioRepeat;
      return StatefulBuilder(
        builder: (context, setSheetState) {
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: Text(
                      'Pengaturan Al-Qur’an',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 6),
                    child: Text('Warna latar halaman',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final (id, label) in [
                          (QuranReadingService.paperWhite, 'Putih'),
                          (QuranReadingService.paperCream, 'Krem'),
                          (QuranReadingService.paperDark, 'Gelap'),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: paper == id,
                            onSelected: (_) {
                              setSheetState(() => paper = id);
                              onPaperThemeChanged(id);
                            },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile(
                    title: const Text('Warna tajwid'),
                    subtitle: const Text('Tampilkan warna hukum tajwid'),
                    value: tajwid,
                    onChanged: (v) {
                      setSheetState(() => tajwid = v);
                      onTajwidChanged(v);
                    },
                  ),
                  if (!isPageMode) ...[
                    SwitchListTile(
                      title: const Text('Terjemahan Indonesia'),
                      subtitle:
                          const Text('Tampilkan terjemahan pada mode Per Ayat'),
                      value: translation,
                      onChanged: (v) {
                        setSheetState(() => translation = v);
                        onShowTranslationChanged(v);
                      },
                    ),
                    SwitchListTile(
                      title: const Text('Transliterasi (Latin)'),
                      subtitle:
                          const Text('Tampilkan bacaan Latin pada mode Per Ayat'),
                      value: transliteration,
                      onChanged: (v) {
                        setSheetState(() => transliteration = v);
                        onShowTransliterationChanged(v);
                      },
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Ukuran huruf Arab'),
                        Text(
                          fontSize.toInt().toString(),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Wrap(
                      spacing: 8,
                      children: [22.0, 26.0, 30.0, 34.0].map((size) {
                        return ChoiceChip(
                          label: Text(size.toInt().toString()),
                          selected: fontSize == size,
                          onSelected: (_) {
                            setSheetState(() => fontSize = size);
                            onFontSizeChanged(size);
                          },
                        );
                      }).toList(),
                    ),
                  ),
                  if (!isPageMode) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Ukuran huruf terjemahan'),
                          Text(
                            trSize.toInt().toString(),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Wrap(
                        spacing: 8,
                        children: [12.0, 14.0, 16.0, 18.0].map((size) {
                          return ChoiceChip(
                            label: Text(size.toInt().toString()),
                            selected: trSize == size,
                            onSelected: (_) {
                              setSheetState(() => trSize = size);
                              onTranslationFontSizeChanged(size);
                            },
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                  const Divider(height: 24),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: Text('Audio Al-Qur’an',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: DropdownButtonFormField<String>(
                      initialValue: kQuranQaris.any((e) => e.code == qari)
                          ? qari
                          : '05',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Pilih Qari',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final item in kQuranQaris)
                          DropdownMenuItem(
                            value: item.code,
                            child: Text(item.name,
                                overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setSheetState(() => qari = v);
                        onQariChanged(v);
                      },
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Lanjut ayat otomatis'),
                    subtitle: const Text('Putar ayat berikutnya setelah selesai'),
                    value: autoNext,
                    onChanged: (v) {
                      setSheetState(() => autoNext = v);
                      onAudioAutoNextChanged(v);
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Ulangi ayat (hafalan)'),
                    subtitle: const Text('Putar berulang pada ayat yang sama'),
                    value: repeat,
                    onChanged: (v) {
                      setSheetState(() => repeat = v);
                      onAudioRepeatChanged(v);
                    },
                  ),
                  const Divider(height: 16),
                  ListTile(
                    leading: _menuIcon(Icons.school, MarkazColors.tint),
                    title: const Text('Panduan Tajwid'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      onOpenGuide();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Sheet ukuran huruf Arab (22/26/30/34).
Future<void> showQuranFontSizeSheet(
  BuildContext context, {
  required double currentSize,
  required ValueChanged<double> onSelected,
  bool noteMushaf = false,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Ukuran huruf Arab',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ),
            ),
            if (noteMushaf)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Pilih ukuran huruf untuk kenyamanan membaca halaman mushaf.',
                  style: TextStyle(color: MarkazColors.muted),
                ),
              ),
            ...[22.0, 26.0, 30.0, 34.0].map((size) {
              return ListTile(
                title: Text(
                  size.toInt().toString(),
                  style: TextStyle(
                    fontSize: size * 0.55,
                    fontFamily: 'Amiri',
                  ),
                ),
                trailing: currentSize == size
                    ? const Icon(Icons.check, color: MarkazColors.ink)
                    : null,
                onTap: () {
                  Navigator.pop(sheetContext);
                  onSelected(size);
                },
              );
            }),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// Sheet info surah: nama, tempat turun, jumlah ayat, juz, halaman awal.
Future<void> showQuranSurahInfoSheet(
  BuildContext context, {
  required int surah,
}) async {
  String place = '-';
  try {
    final raw = getPlaceOfRevelation(surah);
    place = raw == 'Makkah'
        ? 'Makkiyah'
        : raw == 'Madinah'
            ? 'Madaniyah'
            : raw;
  } catch (_) {}
  int verses = 0;
  try {
    verses = getVerseCount(surah);
  } catch (_) {}
  final startPage = getSurahStartPage(surah);
  final juz = getJuzForPage(startPage);
  String arabName = '';
  try {
    arabName = getSurahNameArabic(surah);
  } catch (_) {}

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: MarkazColors.tint,
                    foregroundColor: MarkazColors.ink,
                    child: Text('$surah'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      surahNamesLatin[surah],
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  if (arabName.isNotEmpty)
                    Text(
                      arabName,
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 22,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              _infoRow('Tempat turun', place),
              _infoRow('Jumlah ayat', verses > 0 ? '$verses' : '-'),
              _infoRow('Juz', '$juz'),
              _infoRow('Halaman awal', '$startPage'),
            ],
          ),
        ),
      );
    },
  );
}

Widget _infoRow(String label, String value) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: MarkazColors.muted),
          ),
        ),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}
