import 'package:flutter/material.dart';
import 'package:qcf_quran_lite/qcf_quran_lite.dart';

import '../data/quran_tajwid_guide.dart';
import '../theme/markaz_theme.dart';
import 'quran_reader_screen.dart';

/// Panduan Tajwid: daftar 26 hukum dari [TajweedRule] paket.
///
/// Warna swatch mengikuti warna tajwid paket (sama dengan warna yang
/// tampil di mushaf) — chrome layar tetap memakai palet aplikasi.
/// Nama Indonesia + definisi singkat ditulis sendiri; definisi Arab,
/// kadar, huruf, sumber, dan dalil dikutip dari paket.
class QuranTajwidGuideScreen extends StatelessWidget {
  const QuranTajwidGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Panduan Tajwid')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const Text(
            'Warna di bawah sama dengan warna hukum tajwid di mushaf. '
            'Ketuk kartu untuk melihat definisi lengkap dan contohnya '
            'di mushaf.',
            style: TextStyle(color: MarkazColors.muted),
          ),
          const SizedBox(height: 12),
          for (final family in kTajwidFamilyOrder) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tajwidFamilyIndonesia(family),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Text(
                    family.label,
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 16,
                      color: MarkazColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            ...kTajwidGuide
                .where((e) => e.rule.family == family)
                .map((e) => _ruleCard(context, e)),
          ],
        ],
      ),
    );
  }

  Widget _ruleCard(BuildContext context, TajwidGuideEntry entry) {
    final rule = entry.rule;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showRuleDetail(context, entry),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: rule.color,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.namaIndonesia,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Text(
                          rule.label,
                          style: const TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 17,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.definisiSingkat,
                      style: const TextStyle(color: MarkazColors.muted),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: MarkazColors.tint,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            rule.amount,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Huruf: ${rule.letters}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: MarkazColors.muted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRuleDetail(BuildContext context, TajwidGuideEntry entry) {
    final rule = entry.rule;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    _colorChip(rule.color, 'Terang'),
                    const SizedBox(width: 8),
                    _colorChip(
                      MushafColors.dark.tajweedColor(rule),
                      'Gelap',
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        entry.namaIndonesia,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    rule.label,
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 22,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(entry.definisiSingkat),
                const SizedBox(height: 12),
                const Text(
                  'Definisi (Arab)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    rule.definition,
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 18,
                      height: 1.8,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _detailRow('Kadar', rule.amount, rtlValue: true),
                _detailRow('Huruf', rule.letters, rtlValue: true),
                _detailRow('Sumber', rule.source),
                const SizedBox(height: 4),
                const Text(
                  'Dalil',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    rule.evidence,
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 17,
                      height: 1.8,
                      color: MarkazColors.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _findExample(context, rule);
                    },
                    icon: const Icon(Icons.auto_stories),
                    label: const Text('Lihat contoh di mushaf'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _colorChip(Color color, String label) {
    return Column(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }

  Widget _detailRow(String label, String value, {bool rtlValue = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: MarkazColors.muted,
              ),
            ),
          ),
          Expanded(
            child: rtlValue
                ? Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      value,
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 17,
                      ),
                    ),
                  )
                : Text(value),
          ),
        ],
      ),
    );
  }

  /// Pindai ayat contoh; ayat pertama yang mengandung hukum dibuka di
  /// mode Per Halaman pada halamannya.
  Future<void> _findExample(BuildContext context, TajweedRule rule) async {
    const candidates = <(int, List<int>)>[
      (1, [1, 2, 3, 4, 5, 6, 7]),
      (2, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]),
      (112, [1, 2, 3, 4]),
      (114, [1, 2, 3, 4, 5, 6]),
    ];
    for (final (surah, ayahs) in candidates) {
      for (final ayah in ayahs) {
        try {
          final rules = getAyahTajweedRules(
            surah,
            ayah,
            includeNaturalMadd: true,
            includeTafkhim: true,
          );
          final found =
              rules.expand((w) => w).any((e) => e.rule == rule);
          if (!found) continue;
          final page = getPageNumber(surah, ayah);
          if (!context.mounted) return;
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => QuranReaderScreen(
                initialPage: page,
                initialSurah: surah,
                initialAyah: ayah,
              ),
            ),
          );
          return;
        } catch (_) {
          continue;
        }
      }
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Contoh tidak ditemukan di ayat yang dipindai'),
        ),
      );
    }
  }
}
