import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';

import '../../theme/markaz_theme.dart';
import '../api.dart';

/// Deteksi arah teks (RTL untuk Arab, LTR untuk Latin/Indonesia).
bool isReviewRtlText(String raw) {
  final plain = raw
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .trim();
  if (plain.isEmpty) return false;
  final first = RegExp(
    r'[A-Za-z\u00C0-\u024F\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  ).firstMatch(plain);
  if (first == null) return false;
  return RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  ).hasMatch(first[0]!);
}

/// Normalisasi teks Arab/Latin yang selaras dengan `normalizeAnswerText` di SIAKAD.
String normalizeReviewAnswerText(String text) {
  if (text.isEmpty) return '';
  return text
      .replaceAll(
          RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED\u200B-\u200F\u202A-\u202E]'),
          '')
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .toLowerCase()
      .trim();
}

String formatReviewScore(num value) {
  final d = value.toDouble();
  if ((d - d.roundToDouble()).abs() < 0.005) {
    return d.round().toString();
  }
  return d.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

Json _decodeJsonMap(dynamic raw) {
  if (raw is Map) return obj(raw);
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      final parsed = jsonDecode(raw);
      if (parsed is Map) return obj(parsed);
    } catch (_) {}
  }
  return {};
}

List<({String left, String right})> extractMenjodohkanPairs(Json dt) {
  final rawPairs = rows(dt['pairs']);
  if (rawPairs.isNotEmpty) {
    return [
      for (final p in rawPairs)
        (
          left: (p['left'] ?? '').toString(),
          right: (p['right'] ?? '').toString(),
        ),
    ];
  }
  final lefts = dt['lefts'] is List ? dt['lefts'] as List : const [];
  final rights = dt['rights'] is List ? dt['rights'] as List : const [];
  return [
    for (var i = 0; i < lefts.length; i++)
      (
        left: (lefts[i] ?? '').toString(),
        right: i < rights.length ? (rights[i] ?? '').toString() : '',
      ),
  ];
}

({List<dynamic> lefts, List<dynamic> rights}) extractJaringItems(Json dt) {
  final lefts = dt['leftItems'] is List
      ? dt['leftItems'] as List
      : (dt['lefts'] is List ? dt['lefts'] as List : const []);
  final rights = dt['rightItems'] is List
      ? dt['rightItems'] as List
      : (dt['rights'] is List ? dt['rights'] as List : const []);
  return (lefts: lefts, rights: rights);
}

int _blankLabelNumber(List<Json> blanks, Json blank, int idx) {
  final hasZero =
      blanks.any((b) => (b['index'] is num) && (b['index'] as num).toInt() == 0);
  if (blank['index'] is num) {
    final n = (blank['index'] as num).toInt();
    return hasZero ? n + 1 : n;
  }
  return idx + 1;
}

String _blankStudentAnswer(Json answers, Json blank, int idx) {
  final rawIdx = blank['index'];
  final candidates = <String>[
    if (rawIdx != null) rawIdx.toString(),
    if (rawIdx is num) '${rawIdx.toInt() + 1}',
    '${idx + 1}',
    '$idx',
  ];
  for (final k in candidates) {
    if (answers.containsKey(k) && answers[k] != null) {
      return answers[k].toString().trim();
    }
  }
  return '';
}

class ReviewQuestionScore {
  const ReviewQuestionScore({
    required this.earned,
    required this.max,
    required this.waitingWaliKelas,
    required this.isCorrect,
  });

  final double? earned;
  final double max;
  final bool waitingWaliKelas;
  final bool? isCorrect;
}

/// Hitung poin yang diperoleh per soal selaras dengan logika SIAKAD.
/// Untuk `ESSAY_PANJANG` dan `ESSAY_SINGKAT` selalu ditandai menunggu koreksi wali kelas.
ReviewQuestionScore computeReviewQuestionScore(Json q) {
  final tipe = (q['tipeSoal'] ?? '').toString().trim().toUpperCase();
  final bobot = (q['bobot'] as num?)?.toDouble() ?? 0.0;

  if (tipe == 'ESSAY_PANJANG' || tipe == 'ESSAY_SINGKAT') {
    return ReviewQuestionScore(
      earned: null,
      max: bobot,
      waitingWaliKelas: true,
      isCorrect: null,
    );
  }

  if (tipe.startsWith('ESSAY') || q['isEssay'] == true) {
    final skorEssay = q['skorEssay'];
    if (skorEssay is num) {
      final v = skorEssay.toDouble();
      return ReviewQuestionScore(
        earned: v,
        max: bobot,
        waitingWaliKelas: false,
        isCorrect: v >= bobot && bobot > 0 ? true : (v == 0 ? false : null),
      );
    }
    return ReviewQuestionScore(
      earned: null,
      max: bobot,
      waitingWaliKelas: true,
      isCorrect: null,
    );
  }

  final directScore = q['skor'] ?? q['poin'] ?? q['nilaiManual'];
  if (directScore is num) {
    final v = directScore.toDouble();
    return ReviewQuestionScore(
      earned: v,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: v >= bobot && bobot > 0 ? true : (v <= 0 ? false : null),
    );
  }

  final jaw = _decodeJsonMap(q['jawabanSantri']);
  if (jaw.isEmpty) {
    return ReviewQuestionScore(
      earned: 0,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: false,
    );
  }

  if (q['isCorrect'] is bool) {
    final ok = q['isCorrect'] as bool;
    return ReviewQuestionScore(
      earned: ok ? bobot : 0,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: ok,
    );
  }

  final dt = _decodeJsonMap(q['dataTambahan']);
  final jawData = _decodeJsonMap(jaw['jawabanData']);
  final opsiList = rows(q['opsiList']);

  if ([
    'PG',
    'BENAR_SALAH',
    'MUFRODAT',
    'ISIAN_SAMPING',
    'ISIAN_BAWAH',
  ].contains(tipe)) {
    final correctOpt = opsiList.where((o) => o['isCorrect'] == true).firstOrNull;
    final opsiBenar = correctOpt?['id'];
    var ok = false;
    if (jaw['opsiId'] != null && jaw['opsiId'] == opsiBenar) {
      ok = true;
    } else if (jaw['jawabanTeks'] != null && q['kunciJawaban'] != null) {
      ok = normalizeReviewAnswerText(jaw['jawabanTeks'].toString()) ==
          normalizeReviewAnswerText(q['kunciJawaban'].toString());
    }
    return ReviewQuestionScore(
      earned: ok ? bobot : 0,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: ok,
    );
  }

  if (tipe == 'PG_MULTI') {
    final correctIds = opsiList
        .where((o) => o['isCorrect'] == true)
        .map((o) => o['id']?.toString())
        .whereType<String>()
        .toList();
    final selectedIds = (jawData['selectedIds'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    final ok = correctIds.isNotEmpty &&
        correctIds.length == selectedIds.length &&
        selectedIds.every(correctIds.contains);
    return ReviewQuestionScore(
      earned: ok ? bobot : 0,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: ok,
    );
  }

  if (tipe == 'TABEL_TASRIF') {
    final tableRows = rows(dt['rows']);
    final cells = _decodeJsonMap(jawData['cells']);
    var totalBlank = 0;
    var benar = 0;
    for (var rIdx = 0; rIdx < tableRows.length; rIdx++) {
      final rowCells = rows(tableRows[rIdx]['cells']);
      for (var cIdx = 0; cIdx < rowCells.length; cIdx++) {
        final cell = rowCells[cIdx];
        if (cell['isBlank'] == true) {
          totalBlank++;
          final ans =
              normalizeReviewAnswerText((cells['$rIdx-$cIdx'] ?? '').toString());
          final expected = (cell['value'] ?? '')
              .toString()
              .split('|')
              .map(normalizeReviewAnswerText)
              .where((e) => e.isNotEmpty);
          if (ans.isNotEmpty && expected.contains(ans)) benar++;
        }
      }
    }
    final earned =
        totalBlank == 0 ? 0.0 : (benar / totalBlank) * bobot;
    return ReviewQuestionScore(
      earned: earned,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: totalBlank > 0 && benar == totalBlank
          ? true
          : (benar == 0 ? false : null),
    );
  }

  if (tipe == 'MENJODOHKAN') {
    final keyPairs = extractMenjodohkanPairs(dt);
    final stuPairs = rows(jawData['pairs']);
    var benar = 0;
    for (final jp in stuPairs) {
      final l = (jp['left'] ?? '').toString();
      final r = (jp['right'] ?? '').toString();
      final match = keyPairs.where((kp) => kp.left == l).firstOrNull;
      if (match != null && match.right == r) benar++;
    }
    final total = keyPairs.isEmpty ? 1 : keyPairs.length;
    final earned = keyPairs.isEmpty ? 0.0 : (benar / total) * bobot;
    return ReviewQuestionScore(
      earned: earned,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: keyPairs.isNotEmpty && benar == keyPairs.length
          ? true
          : (benar == 0 ? false : null),
    );
  }

  if (tipe == 'MENGURUTKAN') {
    final expected = (dt['items'] as List? ?? const []);
    final actual = (jawData['items'] as List? ?? const []);
    var benar = 0;
    for (var i = 0; i < expected.length && i < actual.length; i++) {
      if (actual[i] == expected[i]) benar++;
    }
    final earned = expected.isEmpty ? 0.0 : (benar / expected.length) * bobot;
    return ReviewQuestionScore(
      earned: earned,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: expected.isNotEmpty && benar == expected.length
          ? true
          : (benar == 0 ? false : null),
    );
  }

  if (tipe == 'DRAG_KATEGORI') {
    final expected = rows(dt['items']);
    final actual = rows(jawData['items']);
    var benar = 0;
    for (final item in actual) {
      final found =
          expected.where((d) => d['text'] == item['text']).firstOrNull;
      if (found != null && found['category'] == item['category']) benar++;
    }
    final earned = expected.isEmpty ? 0.0 : (benar / expected.length) * bobot;
    return ReviewQuestionScore(
      earned: earned,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: expected.isNotEmpty && benar == expected.length
          ? true
          : (benar == 0 ? false : null),
    );
  }

  if (tipe == 'DRAG_TO_BLANK' || tipe == 'PARAGRAF_RUMPANG') {
    final blanks = rows(dt['blanks']);
    final answers = _decodeJsonMap(jawData['answers']);
    var benar = 0;
    for (var i = 0; i < blanks.length; i++) {
      final b = blanks[i];
      final stu =
          normalizeReviewAnswerText(_blankStudentAnswer(answers, b, i));
      final valid = (b['jawaban'] ?? '')
          .toString()
          .split('|')
          .map(normalizeReviewAnswerText)
          .where((e) => e.isNotEmpty);
      if (stu.isNotEmpty && valid.contains(stu)) benar++;
    }
    final earned = blanks.isEmpty ? 0.0 : (benar / blanks.length) * bobot;
    return ReviewQuestionScore(
      earned: earned,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: blanks.isNotEmpty && benar == blanks.length
          ? true
          : (benar == 0 ? false : null),
    );
  }

  if (tipe == 'SUSUN_HURUF') {
    final huruf = (dt['hurufAcak'] as List? ?? const []);
    final indices = (jawData['susunanIndices'] as List? ?? const [])
        .whereType<num>()
        .map((e) => e.toInt())
        .where((i) => i >= 0 && i < huruf.length)
        .toList();
    final stu = indices.map((i) => huruf[i].toString()).join();
    final target = (q['kunciJawaban'] ?? dt['jawaban'] ?? huruf.join())
        .toString()
        .replaceAll(RegExp(r'\s+'), '');
    final ok = target.isNotEmpty &&
        normalizeReviewAnswerText(stu.replaceAll(RegExp(r'\s+'), '')) ==
            normalizeReviewAnswerText(target);
    return ReviewQuestionScore(
      earned: ok ? bobot : 0,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: ok,
    );
  }

  if (tipe == 'KITABAH') {
    final stu = (jaw['jawabanTeks'] ?? '').toString();
    final target = (q['kunciJawaban'] ?? dt['jawaban'] ?? '').toString();
    final valid = target
        .split('|')
        .map(normalizeReviewAnswerText)
        .where((e) => e.isNotEmpty);
    final ok = stu.isNotEmpty && valid.contains(normalizeReviewAnswerText(stu));
    return ReviewQuestionScore(
      earned: ok ? bobot : 0,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: ok,
    );
  }

  if (tipe == 'IDENTIFIKASI_KESALAHAN') {
    final segs = rows(dt['segments']);
    if (segs.isNotEmpty) {
      var errCount = segs.where((s) => s['isError'] == true).length;
      if (errCount == 0) errCount = 1;
      final sel = (jawData['selectedIndices'] as List? ?? const [])
          .whereType<num>()
          .map((e) => e.toInt())
          .toSet();
      var pts = 0;
      for (var i = 0; i < segs.length; i++) {
        if (sel.contains(i)) {
          pts += segs[i]['isError'] == true ? 1 : -1;
        }
      }
      if (pts < 0) pts = 0;
      final earned = (pts / errCount) * bobot;
      return ReviewQuestionScore(
        earned: earned,
        max: bobot,
        waitingWaliKelas: false,
        isCorrect: pts == errCount ? true : (pts == 0 ? false : null),
      );
    }
    if (dt['correctIndex'] is num) {
      final correctIdx = (dt['correctIndex'] as num).toInt();
      final selIdx = jawData['selectedIndex'] is num
          ? (jawData['selectedIndex'] as num).toInt()
          : ((jawData['selectedIndices'] as List?)?.firstOrNull is num
              ? ((jawData['selectedIndices'] as List).first as num).toInt()
              : -1);
      final ok = selIdx == correctIdx;
      return ReviewQuestionScore(
        earned: ok ? bobot : 0,
        max: bobot,
        waitingWaliKelas: false,
        isCorrect: ok,
      );
    }
  }

  if (tipe == 'STABILO_SYNTAX') {
    final words = (dt['words'] as List? ?? const []);
    final trueAnswers = _decodeJsonMap(dt['answers']);
    final assigns = _decodeJsonMap(jawData['assignments']);
    final targetCount = trueAnswers.isEmpty ? 1 : trueAnswers.length;
    var pts = 0;
    for (var i = 0; i < words.length; i++) {
      final assigned = assigns['$i']?.toString();
      final expected = trueAnswers['$i']?.toString();
      if (assigned != null && expected != null) {
        pts += assigned == expected ? 1 : -1;
      }
    }
    if (pts < 0) pts = 0;
    final earned = (pts / targetCount) * bobot;
    return ReviewQuestionScore(
      earned: earned,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: pts == targetCount ? true : (pts == 0 ? false : null),
    );
  }

  if (tipe == 'JARING_RELASI') {
    final trueConns = rows(dt['connections']);
    final stuConns = rows(jawData['connections']);
    final trueMap = <int, Set<int>>{};
    var targetEdges = 0;
    for (final c in trueConns) {
      final left = (c['left'] as num?)?.toInt();
      if (left == null) continue;
      final rights = (c['right'] as List? ?? const [])
          .whereType<num>()
          .map((e) => e.toInt())
          .toSet();
      trueMap[left] = rights;
      targetEdges += rights.length;
    }
    final denom = targetEdges == 0 ? 1 : targetEdges;
    var pts = 0;
    for (final c in stuConns) {
      final left = (c['left'] as num?)?.toInt();
      if (left == null) continue;
      final expected = trueMap[left] ?? const <int>{};
      for (final r in (c['right'] as List? ?? const []).whereType<num>()) {
        pts += expected.contains(r.toInt()) ? 1 : -1;
      }
    }
    if (pts < 0) pts = 0;
    final earned = (pts / denom) * bobot;
    return ReviewQuestionScore(
      earned: earned,
      max: bobot,
      waitingWaliKelas: false,
      isCorrect: targetEdges > 0 && pts == targetEdges
          ? true
          : (pts == 0 ? false : null),
    );
  }

  return ReviewQuestionScore(
    earned: 0,
    max: bobot,
    waitingWaliKelas: false,
    isCorrect: false,
  );
}

/// Halaman Review Jawaban Santri sesuai urutan mapel & soal di halaman Review
/// Jawaban Ustadz di SIAKAD.
class ExamReviewPage extends StatefulWidget {
  const ExamReviewPage({
    super.key,
    required this.data,
    required this.apiOrigin,
  });

  final Json data;
  final Uri apiOrigin;

  @override
  State<ExamReviewPage> createState() => _ExamReviewPageState();
}

class _ExamReviewPageState extends State<ExamReviewPage> {
  int _activeMapelIdx = 0;

  String _readableType(dynamic raw) {
    final code = raw?.toString().trim().toUpperCase() ?? '';
    return switch (code) {
      'PG' => 'Pilihan Ganda',
      'PG_MULTI' => 'Pilihan Ganda Kompleks',
      'BENAR_SALAH' => 'Benar / Salah',
      'MUFRODAT' => 'Mufrodat',
      'ISIAN_SAMPING' => 'Isian Samping',
      'ISIAN_BAWAH' => 'Isian Bawah',
      'MENJODOHKAN' => 'Menjodohkan',
      'DRAG_KATEGORI' => 'Klasifikasi Kategori',
      'SUSUN_HURUF' => 'Susun Huruf',
      'MENGURUTKAN' => 'Mengurutkan',
      'DRAG_TO_BLANK' => 'Lengkapi Paragraf',
      'PARAGRAF_RUMPANG' => 'Paragraf Rumpang',
      'TABEL_TASRIF' => 'Tabel Tasrif',
      'IDENTIFIKASI_KESALAHAN' => 'Identifikasi Kesalahan',
      'STABILO_SYNTAX' => 'Stabilo Sintaksis',
      'JARING_RELASI' => 'Jaring Relasi',
      'ESSAY' => 'Esai',
      'ESSAY_SINGKAT' => 'Esai Singkat',
      'ESSAY_PANJANG' => 'Esai Panjang',
      'ESSAY_ARAB' => 'Esai Arab',
      'ESSAY_GAMBAR' => 'Esai Gambar',
      'KITABAH' => 'Kitabah',
      '' => 'Soal',
      _ => code.replaceAll('_', ' '),
    };
  }

  Widget _bidiHtml(dynamic raw, {double? fontSize, FontWeight? fontWeight}) {
    final text = raw?.toString() ?? '';
    if (text.trim().isEmpty) return const SizedBox.shrink();
    final rtl = isReviewRtlText(text);
    final baseSize = fontSize ?? (rtl ? 20.0 : 14.5);
    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: SizedBox(
        width: double.infinity,
        child: Html(
          data: text,
          style: {
            'body': Style(
              color: MarkazColors.ink,
              fontFamily: rtl ? 'Amiri' : 'Roboto',
              fontSize: FontSize(baseSize),
              fontWeight: fontWeight,
              lineHeight: LineHeight(rtl ? 1.7 : 1.45),
              textAlign: rtl ? TextAlign.right : TextAlign.left,
              margin: Margins.zero,
              padding: HtmlPaddings.zero,
            ),
            'p': Style(margin: Margins.only(bottom: 4)),
          },
        ),
      ),
    );
  }

  Widget _bidiText(
    String text, {
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    bool expandWidth = true,
  }) {
    final rtl = isReviewRtlText(text);
    final child = Text(
      text,
      textAlign: rtl ? TextAlign.right : TextAlign.left,
      style: TextStyle(
        fontFamily: rtl ? 'Amiri' : 'Roboto',
        fontSize: fontSize ?? (rtl ? 19 : 14),
        fontWeight: fontWeight ?? FontWeight.w500,
        height: rtl ? 1.65 : 1.45,
        color: color ?? MarkazColors.ink,
      ),
    );
    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: expandWidth ? SizedBox(width: double.infinity, child: child) : child,
    );
  }

  Widget _remoteImage(dynamic rawUrl, {double maxHeight = 200}) {
    final s = rawUrl?.toString().trim() ?? '';
    if (s.isEmpty) return const SizedBox.shrink();
    final url = widget.apiOrigin.resolve(s).toString();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Image.network(
            url,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Text(
              'Gambar belum termuat.',
              style: TextStyle(fontSize: 12, color: MarkazColors.muted),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mapels = rows(widget.data['mapels']);
    final safeIdx = mapels.isEmpty ? 0 : _activeMapelIdx.clamp(0, mapels.length - 1);
    final activeMapel = mapels.isNotEmpty ? mapels[safeIdx] : null;
    final paketNama = val(widget.data['paketNama']);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Review Jawaban', style: TextStyle(fontSize: 17)),
            if (paketNama != '—')
              Text(
                paketNama,
                style: const TextStyle(fontSize: 12, color: MarkazColors.muted),
              ),
          ],
        ),
      ),
      body: mapels.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Belum ada data soal untuk direview.'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                if (mapels.length > 1) ...[
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: mapels.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final m = mapels[i];
                        final selected = i == safeIdx;
                        return ChoiceChip(
                          label: Text(val(m['namaMapel'] ?? m['mapelNama'])),
                          selected: selected,
                          selectedColor: MarkazColors.gold,
                          onSelected: (_) =>
                              setState(() => _activeMapelIdx = i),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (activeMapel != null) ...[
                  _buildMapelHeader(activeMapel),
                  const SizedBox(height: 12),
                  for (final grp in rows(activeMapel['groups']))
                    ..._buildTypeGroup(grp),
                ],
              ],
            ),
    );
  }

  Widget _buildMapelHeader(Json mapel) {
    final namaIndo = val(mapel['namaMapel'] ?? mapel['mapelNama']);
    final namaArab = (mapel['namaMapelArab'] ?? '').toString().trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MarkazColors.tint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: MarkazColors.gold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            namaIndo,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: MarkazColors.ink,
            ),
          ),
          if (namaArab.isNotEmpty && namaArab != 'Tanpa Nama') ...[
            const SizedBox(height: 4),
            _bidiText(
              namaArab,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: MarkazColors.warning,
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildTypeGroup(Json grp) {
    final tipe = (grp['tipeSoal'] ?? '').toString();
    final soalList = rows(grp['soalList']);
    return [
      Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: MarkazColors.ivory,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: MarkazColors.line),
              ),
              child: Text(
                '${_readableType(tipe)} · ${soalList.length} Soal',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: MarkazColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
      for (var i = 0; i < soalList.length; i++)
        _buildQuestionCard(soalList[i], i + 1),
      const SizedBox(height: 8),
    ];
  }

  Widget _buildQuestionCard(Json q, int numberInType) {
    final score = computeReviewQuestionScore(q);
    final grupInduk = _decodeJsonMap(q['grupInduk']);
    final perintah = q['perintah']?.toString().trim() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MarkazColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: MarkazColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Nomor (selaras Review Jawaban Ustadz) + Poin yang diperoleh
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: MarkazColors.gold,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'No $numberInType',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: MarkazColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _buildPointBadge(score),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 1. SOAL
          if (grupInduk.isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: MarkazColors.ivory,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: MarkazColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    "Bacaan Qira'ah",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: MarkazColors.muted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _remoteImage(grupInduk['gambarUrl'], maxHeight: 180),
                  _bidiHtml(grupInduk['pertanyaan']),
                ],
              ),
            ),
          ],
          if (perintah.isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: const BoxDecoration(
                color: MarkazColors.ivory,
                border: Border(
                  left: BorderSide(color: MarkazColors.gold, width: 3),
                ),
              ),
              child: _bidiHtml(perintah, fontSize: 13),
            ),
          ],
          _remoteImage(q['gambarUrl']),
          _bidiHtml(q['pertanyaan']),
          const SizedBox(height: 14),

          // 2. JAWABAN SANTRI
          _sectionBox(
            label: 'Jawaban Santri',
            accent: MarkazColors.ink,
            background: MarkazColors.ivory,
            child: _buildStudentAnswer(q, score),
          ),
          const SizedBox(height: 10),

          // 3. JAWABAN BENAR / KUNCI JAWABAN
          _sectionBox(
            label: 'Jawaban Benar',
            accent: MarkazColors.success,
            background: MarkazColors.success.withValues(alpha: .06),
            child: _buildCorrectAnswer(q),
          ),
        ],
      ),
    );
  }

  Widget _buildPointBadge(ReviewQuestionScore score) {
    if (score.waitingWaliKelas) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: MarkazColors.tint,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: MarkazColors.gold),
        ),
        child: const Text(
          'Menunggu dikoreksi wali kelas',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: MarkazColors.warning,
          ),
        ),
      );
    }

    final earned = score.earned ?? 0;
    final Color fg = score.isCorrect == true
        ? MarkazColors.success
        : score.isCorrect == false
            ? MarkazColors.danger
            : MarkazColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fg.withValues(alpha: .4)),
      ),
      child: Text(
        'Poin: ${formatReviewScore(earned)} / ${formatReviewScore(score.max)}',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }

  Widget _sectionBox({
    required String label,
    required Color accent,
    required Color background,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: MarkazColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: .28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            color: background,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: accent,
                letterSpacing: 0.3,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _emptyAnswerText([String msg = 'Tidak menjawab']) => Text(
        msg,
        style: const TextStyle(
          fontSize: 13,
          fontStyle: FontStyle.italic,
          color: MarkazColors.muted,
        ),
      );

  Widget _statusPill(bool ok) => Icon(
        ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
        size: 17,
        color: ok ? MarkazColors.success : MarkazColors.danger,
      );

  // ── JAWABAN SANTRI ──────────────────────────────────────────────────────────
  Widget _buildStudentAnswer(Json q, ReviewQuestionScore score) {
    final jaw = _decodeJsonMap(q['jawabanSantri']);
    if (jaw.isEmpty) return _emptyAnswerText();

    final tipe = (q['tipeSoal'] ?? '').toString().trim().toUpperCase();
    final dt = _decodeJsonMap(q['dataTambahan']);
    final jawData = _decodeJsonMap(jaw['jawabanData']);
    final opsiList = rows(q['opsiList']);

    // Essay
    if (tipe.startsWith('ESSAY') || q['isEssay'] == true) {
      final text = (jaw['jawabanTeks'] ?? '').toString().trim();
      if (text.isEmpty) return _emptyAnswerText();
      return _bidiText(text);
    }

    // Pilihan Ganda / Benar-Salah / Mufrodat / Isian
    if ([
      'PG',
      'BENAR_SALAH',
      'MUFRODAT',
      'ISIAN_SAMPING',
      'ISIAN_BAWAH',
    ].contains(tipe)) {
      final selected =
          opsiList.where((o) => o['id'] == jaw['opsiId']).firstOrNull;
      final teks = (selected?['teks'] ?? jaw['jawabanTeks'] ?? '').toString();
      if (teks.trim().isEmpty && selected?['gambarUrl'] == null) {
        return _emptyAnswerText();
      }
      final ok = score.isCorrect == true;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (teks.trim().isNotEmpty) _bidiHtml(teks),
                if (selected?['gambarUrl'] != null)
                  _remoteImage(selected!['gambarUrl'], maxHeight: 120),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _statusPill(ok),
        ],
      );
    }

    // PG Multi
    if (tipe == 'PG_MULTI') {
      final selectedIds = (jawData['selectedIds'] as List? ?? const [])
          .map((e) => e.toString())
          .toSet();
      if (selectedIds.isEmpty) return _emptyAnswerText('Tidak memilih opsi');
      // Pertahankan urutan sesuai opsiList saat mengerjakan
      final orderedSelected = <Json>[
        for (final o in opsiList)
          if (selectedIds.contains(o['id']?.toString())) o,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final o in orderedSelected)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (o['isCorrect'] == true
                        ? MarkazColors.success
                        : MarkazColors.danger)
                    .withValues(alpha: .08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (o['isCorrect'] == true
                          ? MarkazColors.success
                          : MarkazColors.danger)
                      .withValues(alpha: .4),
                ),
              ),
              child: Row(
                children: [
                  Expanded(child: _bidiHtml(o['teks'])),
                  const SizedBox(width: 8),
                  _statusPill(o['isCorrect'] == true),
                ],
              ),
            ),
          if (orderedSelected.isEmpty)
            for (final id in selectedIds) _bidiText(id),
        ],
      );
    }

    // TABEL_TASRIF — kolom kanan ke kiri (RTL) persis saat mengerjakan
    if (tipe == 'TABEL_TASRIF') {
      return _buildTasrifTable(
        dt: dt,
        studentCells: _decodeJsonMap(jawData['cells']),
        isKeyMode: false,
      );
    }

    // MENJODOHKAN — urutan item mengikuti lefts (Kolom A 1..N) seperti saat mengerjakan
    if (tipe == 'MENJODOHKAN') {
      final keyPairs = extractMenjodohkanPairs(dt);
      final stuPairs = rows(jawData['pairs']);
      if (stuPairs.isEmpty && keyPairs.isEmpty) return _emptyAnswerText();

      final orderedLefts = keyPairs.isNotEmpty
          ? keyPairs.map((e) => e.left).toList()
          : stuPairs.map((e) => (e['left'] ?? '').toString()).toList();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < orderedLefts.length; i++)
            Builder(builder: (_) {
              final left = orderedLefts[i];
              final stu = stuPairs
                  .where((p) => (p['left'] ?? '').toString() == left)
                  .firstOrNull;
              final stuRight = (stu?['right'] ?? '').toString();
              final expected =
                  keyPairs.where((kp) => kp.left == left).firstOrNull;
              final ok =
                  stuRight.isNotEmpty && expected?.right == stuRight;
              return _matchingCard(
                index: i + 1,
                leftHtml: left,
                rightHtml: stuRight,
                emptyRightLabel: 'Belum dijodohkan',
                isCorrect: stuRight.isEmpty ? null : ok,
              );
            }),
        ],
      );
    }

    // MENGURUTKAN — kartu bernomor 1..N seperti saat mengerjakan
    if (tipe == 'MENGURUTKAN') {
      final expected = (dt['items'] as List? ?? const []);
      final actual = (jawData['items'] as List? ?? const []);
      if (actual.isEmpty) return _emptyAnswerText();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < actual.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (i < expected.length && actual[i] == expected[i]
                        ? MarkazColors.success
                        : MarkazColors.danger)
                    .withValues(alpha: .08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (i < expected.length && actual[i] == expected[i]
                          ? MarkazColors.success
                          : MarkazColors.danger)
                      .withValues(alpha: .35),
                ),
              ),
              child: Row(
                children: [
                  _numberChip('${i + 1}'),
                  const SizedBox(width: 10),
                  Expanded(child: _bidiHtml(actual[i])),
                  const SizedBox(width: 8),
                  _statusPill(i < expected.length && actual[i] == expected[i]),
                ],
              ),
            ),
        ],
      );
    }

    // DRAG_KATEGORI — urut sesuai dt['items'] seperti saat mengerjakan
    if (tipe == 'DRAG_KATEGORI') {
      final expected = rows(dt['items']);
      final actual = rows(jawData['items']);
      if (actual.isEmpty && expected.isEmpty) return _emptyAnswerText();
      final source = expected.isNotEmpty ? expected : actual;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in source)
            Builder(builder: (_) {
              final text = (item['text'] ?? '').toString();
              final stu = actual
                  .where((a) => (a['text'] ?? '').toString() == text)
                  .firstOrNull;
              final cat = (stu?['category'] ?? '').toString();
              final ok = cat.isNotEmpty && item['category'] == cat;
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (ok ? MarkazColors.success : MarkazColors.danger)
                      .withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (ok ? MarkazColors.success : MarkazColors.danger)
                        .withValues(alpha: .35),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _bidiHtml(text),
                          const SizedBox(height: 4),
                          _bidiText(
                            cat.isEmpty ? 'Kategori: —' : 'Kategori: $cat',
                            fontSize: 12.5,
                            color: MarkazColors.muted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _statusPill(ok),
                  ],
                ),
              );
            }),
        ],
      );
    }

    // DRAG_TO_BLANK / PARAGRAF_RUMPANG — paragraf utuh RTL/LTR sesuai urutan saat mengerjakan
    if (tipe == 'DRAG_TO_BLANK' || tipe == 'PARAGRAF_RUMPANG') {
      final answers = _decodeJsonMap(jawData['answers']);
      if (answers.isEmpty) return _emptyAnswerText();
      return _buildParagraphReview(
        dt: dt,
        kunciFallback: q['kunciJawaban']?.toString(),
        studentAnswers: answers,
        isKeyMode: false,
      );
    }

    // SUSUN_HURUF — arah RTL untuk Arab
    if (tipe == 'SUSUN_HURUF') {
      final huruf = (dt['hurufAcak'] as List? ?? const []);
      final indices = (jawData['susunanIndices'] as List? ?? const [])
          .whereType<num>()
          .map((e) => e.toInt())
          .where((i) => i >= 0 && i < huruf.length)
          .toList();
      if (indices.isEmpty) return _emptyAnswerText();
      final assembled = indices.map((i) => huruf[i].toString()).join(' ');
      final ok = score.isCorrect == true;
      return Row(
        children: [
          Expanded(
              child: _bidiText(assembled,
                  fontSize: isReviewRtlText(assembled) ? 21 : 15,
                  fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          _statusPill(ok),
        ],
      );
    }

    // KITABAH
    if (tipe == 'KITABAH') {
      final teks = (jaw['jawabanTeks'] ?? '').toString().trim();
      if (teks.isEmpty) return _emptyAnswerText();
      return Row(
        children: [
          Expanded(
              child: _bidiText(teks,
                  fontSize: isReviewRtlText(teks) ? 21 : 15,
                  fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          _statusPill(score.isCorrect == true),
        ],
      );
    }

    // IDENTIFIKASI_KESALAHAN — urutan kata/segmen sesuai saat mengerjakan
    if (tipe == 'IDENTIFIKASI_KESALAHAN') {
      return _buildErrorIdentification(
        dt: dt,
        jawData: jawData,
        isKeyMode: false,
      );
    }

    // STABILO_SYNTAX — wacana utuh RTL/LTR sesuai urutan kata saat mengerjakan
    if (tipe == 'STABILO_SYNTAX') {
      return _buildStabiloView(dt: dt, jawData: jawData, isKeyMode: false);
    }

    // JARING_RELASI — urutan item kiri 1..N sesuai saat mengerjakan
    if (tipe == 'JARING_RELASI') {
      return _buildJaringRelasi(dt: dt, jawData: jawData, isKeyMode: false);
    }

    final fallbackText = (jaw['jawabanTeks'] ?? '').toString().trim();
    if (fallbackText.isNotEmpty) return _bidiText(fallbackText);
    return _emptyAnswerText();
  }

  // ── JAWABAN BENAR / KUNCI JAWABAN ──────────────────────────────────────────
  Widget _buildCorrectAnswer(Json q) {
    final tipe = (q['tipeSoal'] ?? '').toString().trim().toUpperCase();
    final dt = _decodeJsonMap(q['dataTambahan']);
    final opsiList = rows(q['opsiList']);

    // Essay (tampilkan kunciJawaban jika tersedia dari server)
    if (tipe.startsWith('ESSAY') || q['isEssay'] == true) {
      final kunci = (q['kunciJawaban'] ?? '').toString().trim();
      if (kunci.isEmpty) {
        return const Text(
          'Kunci jawaban belum tersedia dari server.',
          style: TextStyle(
            fontSize: 13,
            fontStyle: FontStyle.italic,
            color: MarkazColors.muted,
          ),
        );
      }
      return _bidiHtml(kunci);
    }

    if ([
      'PG',
      'BENAR_SALAH',
      'MUFRODAT',
      'ISIAN_SAMPING',
      'ISIAN_BAWAH',
    ].contains(tipe)) {
      final benar = opsiList.where((o) => o['isCorrect'] == true).toList();
      if (benar.isNotEmpty) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final o in benar) ...[
              _bidiHtml(o['teks']),
              if (o['gambarUrl'] != null)
                _remoteImage(o['gambarUrl'], maxHeight: 120),
            ],
          ],
        );
      }
      final kunci = (q['kunciJawaban'] ?? '').toString().trim();
      if (kunci.isNotEmpty) return _bidiText(kunci);
      return _emptyAnswerText('Tidak ditandai kunci');
    }

    if (tipe == 'PG_MULTI') {
      final benar = opsiList.where((o) => o['isCorrect'] == true).toList();
      if (benar.isEmpty) return _emptyAnswerText('Tidak ditandai kunci');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final o in benar)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: MarkazColors.success.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: MarkazColors.success.withValues(alpha: .35),
                ),
              ),
              child: _bidiHtml(o['teks']),
            ),
        ],
      );
    }

    if (tipe == 'TABEL_TASRIF') {
      return _buildTasrifTable(dt: dt, isKeyMode: true);
    }

    if (tipe == 'MENJODOHKAN') {
      final pairs = extractMenjodohkanPairs(dt);
      if (pairs.isEmpty) return _emptyAnswerText('Tidak ada referensi kunci');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < pairs.length; i++)
            _matchingCard(
              index: i + 1,
              leftHtml: pairs[i].left,
              rightHtml: pairs[i].right,
              emptyRightLabel: '—',
              isCorrect: true,
            ),
        ],
      );
    }

    if (tipe == 'MENGURUTKAN') {
      final items = (dt['items'] as List? ?? const []);
      if (items.isEmpty) return _emptyAnswerText('Tidak ada referensi kunci');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: MarkazColors.success.withValues(alpha: .07),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: MarkazColors.success.withValues(alpha: .35)),
              ),
              child: Row(
                children: [
                  _numberChip('${i + 1}'),
                  const SizedBox(width: 10),
                  Expanded(child: _bidiHtml(items[i])),
                ],
              ),
            ),
        ],
      );
    }

    if (tipe == 'DRAG_KATEGORI') {
      final items = rows(dt['items']);
      if (items.isEmpty) return _emptyAnswerText('Tidak ada referensi kunci');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in items)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: MarkazColors.success.withValues(alpha: .07),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: MarkazColors.success.withValues(alpha: .35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _bidiHtml(item['text']),
                  const SizedBox(height: 4),
                  _bidiText(
                    'Kategori: ${val(item['category'])}',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: MarkazColors.success,
                  ),
                ],
              ),
            ),
        ],
      );
    }

    if (tipe == 'DRAG_TO_BLANK' || tipe == 'PARAGRAF_RUMPANG') {
      return _buildParagraphReview(
        dt: dt,
        kunciFallback: q['kunciJawaban']?.toString(),
        isKeyMode: true,
      );
    }

    if (tipe == 'SUSUN_HURUF') {
      final huruf = (dt['hurufAcak'] as List? ?? const []);
      final target = (q['kunciJawaban'] ?? dt['jawaban'] ?? huruf.join(' '))
          .toString()
          .trim();
      if (target.isEmpty) return _emptyAnswerText('Tidak ada referensi kunci');
      return _bidiText(target,
          fontSize: isReviewRtlText(target) ? 21 : 15,
          fontWeight: FontWeight.w700);
    }

    if (tipe == 'KITABAH') {
      final target =
          (q['kunciJawaban'] ?? dt['jawaban'] ?? '').toString().trim();
      if (target.isEmpty) return _emptyAnswerText('Tidak ada referensi kunci');
      return _bidiText(target,
          fontSize: isReviewRtlText(target) ? 21 : 15,
          fontWeight: FontWeight.w700);
    }

    if (tipe == 'IDENTIFIKASI_KESALAHAN') {
      return _buildErrorIdentification(dt: dt, isKeyMode: true);
    }

    if (tipe == 'STABILO_SYNTAX') {
      return _buildStabiloView(dt: dt, isKeyMode: true);
    }

    if (tipe == 'JARING_RELASI') {
      return _buildJaringRelasi(dt: dt, isKeyMode: true);
    }

    final kunci = (q['kunciJawaban'] ?? '').toString().trim();
    if (kunci.isNotEmpty) return _bidiText(kunci);
    return _emptyAnswerText('Tidak ada referensi kunci');
  }

  // ── WIDGET KHUSUS PER TIPE KOMPLEKS ────────────────────────────────────────
  Widget _numberChip(String text) => Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: MarkazColors.gold,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: MarkazColors.ink,
          ),
        ),
      );

  Widget _matchingCard({
    required int index,
    required String leftHtml,
    required String rightHtml,
    required String emptyRightLabel,
    required bool? isCorrect,
  }) {
    final Color borderColor = isCorrect == true
        ? MarkazColors.success.withValues(alpha: .45)
        : isCorrect == false
            ? MarkazColors.danger.withValues(alpha: .45)
            : MarkazColors.line;
    final Color bgColor = isCorrect == true
        ? MarkazColors.success.withValues(alpha: .06)
        : isCorrect == false
            ? MarkazColors.danger.withValues(alpha: .06)
            : MarkazColors.ivory;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _numberChip('$index'),
              const SizedBox(width: 8),
              Expanded(child: _bidiHtml(leftHtml)),
              if (isCorrect != null) ...[
                const SizedBox(width: 6),
                _statusPill(isCorrect),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: MarkazColors.surface,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                const Icon(Icons.link_rounded,
                    size: 15, color: MarkazColors.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: rightHtml.trim().isEmpty
                      ? _emptyAnswerText(emptyRightLabel)
                      : _bidiHtml(rightHtml),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tabel Tasrif: arah kolom kanan ke kiri (RTL) persis saat mengerjakan.
  Widget _buildTasrifTable({
    required Json dt,
    Json studentCells = const {},
    required bool isKeyMode,
  }) {
    final headers = (dt['headers'] as List? ?? const []);
    final tableRows = rows(dt['rows']);
    if (tableRows.isEmpty) {
      return _emptyAnswerText('Data tabel kosong');
    }
    final colCount = headers.isNotEmpty
        ? headers.length
        : rows(tableRows.first['cells']).length;
    if (colCount == 0) {
      return _emptyAnswerText('Data tabel kosong');
    }
    final hasRowLabels = tableRows
        .any((r) => (r['label'] ?? '').toString().trim().isNotEmpty);

    return Container(
      decoration: BoxDecoration(
        color: MarkazColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MarkazColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Table(
            defaultColumnWidth: const FixedColumnWidth(118),
            columnWidths:
                hasRowLabels ? const {0: FixedColumnWidth(84)} : null,
            border: TableBorder.all(color: MarkazColors.line),
            children: [
              if (headers.isNotEmpty)
                TableRow(
                  decoration: const BoxDecoration(color: MarkazColors.tint),
                  children: [
                    if (hasRowLabels)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          'الصيغة',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    for (final h in headers)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          val(h),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              for (var rIdx = 0; rIdx < tableRows.length; rIdx++)
                TableRow(
                  decoration: BoxDecoration(
                    color: rIdx.isEven
                        ? MarkazColors.surface
                        : MarkazColors.ivory.withValues(alpha: .7),
                  ),
                  children: [
                    if (hasRowLabels)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: _bidiHtml(tableRows[rIdx]['label']),
                      ),
                    for (var cIdx = 0; cIdx < colCount; cIdx++)
                      Builder(builder: (_) {
                        final cell = rows(tableRows[rIdx]['cells'])
                                .elementAtOrNull(cIdx) ??
                            {};
                        final isBlank = cell['isBlank'] == true;
                        final rawValue = (cell['value'] ?? '').toString();
                        final displayPrompt =
                            rawValue.split('|').first.trim();

                        if (!isBlank) {
                          return Padding(
                            padding: const EdgeInsets.all(8),
                            child: Center(child: _bidiHtml(displayPrompt)),
                          );
                        }

                        if (isKeyMode) {
                          return Container(
                            color: MarkazColors.success.withValues(alpha: .1),
                            padding: const EdgeInsets.all(8),
                            child: Center(
                              child: _bidiText(
                                displayPrompt.isEmpty ? '—' : displayPrompt,
                                fontWeight: FontWeight.w700,
                                color: MarkazColors.success,
                                expandWidth: false,
                              ),
                            ),
                          );
                        }

                        final rawStudent =
                            (studentCells['$rIdx-$cIdx'] ?? '').toString().trim();
                        final normStudent =
                            normalizeReviewAnswerText(rawStudent);
                        final possible = rawValue
                            .split('|')
                            .map(normalizeReviewAnswerText)
                            .where((e) => e.isNotEmpty);
                        final ok =
                            normStudent.isNotEmpty && possible.contains(normStudent);

                        return Container(
                          color: (ok ? MarkazColors.success : MarkazColors.danger)
                              .withValues(alpha: .1),
                          padding: const EdgeInsets.all(8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: _bidiText(
                                  rawStudent.isEmpty ? '—' : rawStudent,
                                  fontWeight: FontWeight.w700,
                                  color: ok
                                      ? MarkazColors.success
                                      : MarkazColors.danger,
                                  expandWidth: false,
                                ),
                              ),
                              if (rawStudent.isNotEmpty) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  ok
                                      ? Icons.check_circle_rounded
                                      : Icons.cancel_rounded,
                                  size: 14,
                                  color: ok
                                      ? MarkazColors.success
                                      : MarkazColors.danger,
                                ),
                              ],
                            ],
                          ),
                        );
                      }),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildParagraphReview({
    required Json dt,
    String? kunciFallback,
    Json studentAnswers = const {},
    required bool isKeyMode,
  }) {
    final blanks = rows(dt['blanks']).isNotEmpty
        ? rows(dt['blanks'])
        : (kunciFallback != null && kunciFallback.trim().isNotEmpty
            ? [
                for (final (i, part) in kunciFallback.split('|').indexed)
                  {'index': i + 1, 'jawaban': part.trim()}
              ]
            : <Json>[]);
    final paragraph = (dt['paragraf'] ?? '')
        .toString()
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .trim();
    final isRtl = isReviewRtlText(paragraph);

    Widget chipForIndex(String idxStr, int fallbackOrder) {
      final b = blanks
              .where((e) => e['index']?.toString() == idxStr)
              .firstOrNull ??
          blanks.elementAtOrNull(fallbackOrder) ??
          {'index': idxStr, 'jawaban': ''};
      final expectedRaw = (b['jawaban'] ?? '').toString().trim();
      final displayExpected = expectedRaw.split('|').first.trim();

      if (isKeyMode) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: MarkazColors.success.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(8),
            border:
                Border.all(color: MarkazColors.success.withValues(alpha: .45)),
          ),
          child: Text(
            displayExpected.isEmpty ? 'Isian $idxStr' : displayExpected,
            style: TextStyle(
              fontFamily: isRtl ? 'Amiri' : 'Roboto',
              fontSize: isRtl ? 18 : 13.5,
              fontWeight: FontWeight.w700,
              color: MarkazColors.success,
            ),
          ),
        );
      }

      final rawStu = _blankStudentAnswer(studentAnswers, b, fallbackOrder);
      final normStu = normalizeReviewAnswerText(rawStu);
      final valid = expectedRaw
          .split('|')
          .map(normalizeReviewAnswerText)
          .where((e) => e.isNotEmpty);
      final ok = normStu.isNotEmpty && valid.contains(normStu);
      final color = ok ? MarkazColors.success : MarkazColors.danger;

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: .45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              rawStu.isEmpty ? 'kosong' : rawStu,
              style: TextStyle(
                fontFamily: isRtl ? 'Amiri' : 'Roboto',
                fontSize: isRtl ? 18 : 13.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
              size: 14,
              color: color,
            ),
          ],
        ),
      );
    }

    final matches = RegExp(r'\{\{(\d+)\}\}').allMatches(paragraph).toList();
    if (paragraph.isNotEmpty && matches.isNotEmpty) {
      final spans = <InlineSpan>[];
      var cursor = 0;
      for (var i = 0; i < matches.length; i++) {
        final m = matches[i];
        spans.add(TextSpan(text: paragraph.substring(cursor, m.start)));
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: chipForIndex(m[1]!, i),
          ),
        ));
        cursor = m.end;
      }
      spans.add(TextSpan(text: paragraph.substring(cursor)));
      return Directionality(
        textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: SizedBox(
          width: double.infinity,
          child: Text.rich(
            TextSpan(children: spans),
            textAlign: isRtl ? TextAlign.right : TextAlign.left,
            style: TextStyle(
              fontFamily: isRtl ? 'Amiri' : 'Roboto',
              fontSize: isRtl ? 20 : 14.5,
              height: 1.9,
              color: MarkazColors.ink,
            ),
          ),
        ),
      );
    }

    if (blanks.isEmpty) {
      return _emptyAnswerText(
          isKeyMode ? 'Tidak ada referensi kunci' : 'Tidak menjawab');
    }
    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < blanks.length; i++)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Isian ${_blankLabelNumber(blanks, blanks[i], i)}: ',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: MarkazColors.muted,
                  ),
                ),
                chipForIndex(
                    '${_blankLabelNumber(blanks, blanks[i], i)}', i),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildErrorIdentification({
    required Json dt,
    Json jawData = const {},
    required bool isKeyMode,
  }) {
    final segs = rows(dt['segments']);
    final words = segs.isNotEmpty
        ? segs.map((s) => (s['text'] ?? '').toString()).toList()
        : (dt['words'] as List? ?? const [])
            .map((w) => (w ?? '').toString())
            .toList();
    if (words.isEmpty) {
      return _emptyAnswerText(
          isKeyMode ? 'Tidak ada referensi kunci' : 'Tidak menjawab');
    }

    final isRtl = words.any(isReviewRtlText);
    final selectedSet = <int>{
      if (jawData['selectedIndex'] is num)
        (jawData['selectedIndex'] as num).toInt(),
      ...(jawData['selectedIndices'] as List? ?? const [])
          .whereType<num>()
          .map((e) => e.toInt()),
    };
    final correctSet = <int>{
      if (segs.isNotEmpty)
        for (var i = 0; i < segs.length; i++)
          if (segs[i]['isError'] == true) i,
      if (segs.isEmpty && dt['correctIndex'] is num)
        (dt['correctIndex'] as num).toInt(),
    };

    if (!isKeyMode && selectedSet.isEmpty) {
      return _emptyAnswerText('Tidak memilih kata');
    }

    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < words.length; i++)
            Builder(builder: (_) {
              final active =
                  isKeyMode ? correctSet.contains(i) : selectedSet.contains(i);
              final ok = correctSet.contains(i);
              final Color? highlight = !active
                  ? null
                  : (isKeyMode || ok
                      ? MarkazColors.success
                      : MarkazColors.danger);
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: highlight?.withValues(alpha: .14) ?? MarkazColors.ivory,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: highlight ?? MarkazColors.line,
                    width: active ? 1.6 : 1,
                  ),
                ),
                child: Text(
                  words[i],
                  style: TextStyle(
                    fontFamily: isRtl ? 'Amiri' : 'Roboto',
                    fontSize: isRtl ? 20 : 14.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: highlight ?? MarkazColors.ink,
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildStabiloView({
    required Json dt,
    Json jawData = const {},
    required bool isKeyMode,
  }) {
    final words = (dt['words'] as List? ?? const []);
    if (words.isEmpty) {
      return _emptyAnswerText(
          isKeyMode ? 'Tidak ada referensi kunci' : 'Tidak menjawab');
    }
    final trueAnswers = _decodeJsonMap(dt['answers']);
    final stuAssigns = _decodeJsonMap(jawData['assignments']);
    final isRtl = words
        .any((w) => isReviewRtlText((w is Map ? w['text'] : w).toString()));

    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < words.length; i++)
            Builder(builder: (_) {
              final w = words[i];
              final wordText = (w is Map ? w['text'] : w).toString();
              final trueCat = trueAnswers['$i']?.toString();
              final cat =
                  isKeyMode ? trueCat : stuAssigns['$i']?.toString();
              if (cat == null || cat.isEmpty) {
                return Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Text(
                    wordText,
                    style: TextStyle(
                      fontFamily: isRtl ? 'Amiri' : 'Roboto',
                      fontSize: isRtl ? 20 : 14.5,
                      color: MarkazColors.muted,
                    ),
                  ),
                );
              }
              final ok = isKeyMode || cat == trueCat;
              final color = ok ? MarkazColors.success : MarkazColors.danger;
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: color.withValues(alpha: .45)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      wordText,
                      style: TextStyle(
                        fontFamily: isRtl ? 'Amiri' : 'Roboto',
                        fontSize: isRtl ? 20 : 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cat,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildJaringRelasi({
    required Json dt,
    Json jawData = const {},
    required bool isKeyMode,
  }) {
    final (:lefts, :rights) = extractJaringItems(dt);
    final trueConns = rows(dt['connections']);
    final stuConns = rows(jawData['connections']);

    if (lefts.isEmpty) {
      return _emptyAnswerText(
          isKeyMode ? 'Tidak ada referensi kunci' : 'Tidak menjawab');
    }

    final trueMap = <int, List<int>>{
      for (final c in trueConns)
        if (c['left'] is num)
          (c['left'] as num).toInt(): (c['right'] as List? ?? const [])
              .whereType<num>()
              .map((e) => e.toInt())
              .toList(),
    };
    final stuMap = <int, List<int>>{
      for (final c in stuConns)
        if (c['left'] is num)
          (c['left'] as num).toInt(): (c['right'] as List? ?? const [])
              .whereType<num>()
              .map((e) => e.toInt())
              .toList(),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < lefts.length; i++)
          Builder(builder: (_) {
            final expected = trueMap[i] ?? const <int>[];
            final linked = isKeyMode ? expected : (stuMap[i] ?? const <int>[]);
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: MarkazColors.ivory,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: MarkazColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _numberChip('${i + 1}'),
                      const SizedBox(width: 8),
                      Expanded(child: _bidiHtml(lefts[i])),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (linked.isEmpty)
                    _emptyAnswerText('Belum dihubungkan')
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final rIdx in linked)
                          Builder(builder: (_) {
                            final ok = isKeyMode || expected.contains(rIdx);
                            final color =
                                ok ? MarkazColors.success : MarkazColors.danger;
                            final label = rIdx >= 0 && rIdx < rights.length
                                ? val(rights[rIdx])
                                : 'Kanan ${rIdx + 1}';
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: color.withValues(alpha: .45)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: _bidiText(
                                      label,
                                      fontWeight: FontWeight.w700,
                                      color: color,
                                      expandWidth: false,
                                    ),
                                  ),
                                  if (!isKeyMode) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      ok
                                          ? Icons.check_circle_rounded
                                          : Icons.cancel_rounded,
                                      size: 14,
                                      color: color,
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                ],
              ),
            );
          }),
      ],
    );
  }
}
