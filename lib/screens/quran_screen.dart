import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:qcf_quran_lite/qcf_quran_lite.dart';
import '../config/app_config.dart';
import '../widgets/feature_guide_sheet.dart';
import '../widgets/markaz_components.dart';
import '../theme/markaz_theme.dart';
import '../services/api_service.dart';
import '../services/feature_guide_service.dart';
import '../services/quran_cache_service.dart';
import '../services/quran_image_cache_manager.dart';
import '../services/quran_reading_service.dart';
import '../data/quran_pages.dart';
import 'mushaf_viewer_screen.dart';
import 'quran_ayah_reader_screen.dart';
import 'quran_reader_screen.dart';
import 'quran_tajwid_guide_screen.dart';

/// Format ukuran byte ke satuan yang mudah dibaca (B / KB / MB).
String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
}

const _kCard2 = MarkazColors.ivory;
const _kSec = MarkazColors.muted;
const _kDiv = MarkazColors.line;

class QuranScreen extends StatefulWidget {
  const QuranScreen({super.key});
  @override
  State<QuranScreen> createState() => _QuranScreenState();
}

class _QuranScreenState extends State<QuranScreen>
    with SingleTickerProviderStateMixin {
  List<dynamic> _surahs = [];
  bool _loading = true;
  final _search = TextEditingController();
  late final TabController _tabController;
  int _tabIndex = 0;

  /// Riwayat baca (penanda terakhir, riwayat otomatis, dan bookmark).
  Map<String, dynamic>? _lastRead;
  List<Map<String, dynamic>> _history = [];
  List<Map<String, dynamic>> _bookmarks = [];
  bool _historyLoading = true;

  /// Status unduh mushaf: true bila semua halaman sudah terunduh dengan
  /// cloud yang sama seperti saat ini.
  bool _mushafDownloaded = false;
  int _mushafCachedPages = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      final idx = _tabController.index;
      if (idx == _tabIndex) return;
      setState(() => _tabIndex = idx);
      if (idx == 2) _loadHistory();
    });
    _fetch();
    _loadMushafStatus();
    _loadHistory();
    _search.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(showFeatureGuideOnceIfNeeded(context, FeatureGuideId.quran));
      }
    });
  }

  /// Muat status unduh mushaf (penanda persisten + hitungan halaman
  /// tersimpan). Migrasi cache lama dijalankan dulu supaya halaman yang
  /// sudah ada di lokasi lama ikut terhitung.
  Future<void> _loadMushafStatus() async {
    await QuranImageCacheManager.migrateLegacyCacheIfNeeded();
    final cloud = AppConfig.cloudinaryCloudName;
    final done = await QuranCacheService.isMushafDownloadedFor(cloud);
    if (!mounted) return;
    setState(() => _mushafDownloaded = done);
    if (done) {
      if (mounted) setState(() => _mushafCachedPages = kTotalMushafPages);
      return;
    }
    final cm = QuranImageCacheManager.instance;
    int count = 0;
    for (int i = 1; i <= kTotalMushafPages; i++) {
      if (await cm.getFileFromCache(mushafPageUrl(i)) != null) count++;
    }
    if (mounted) setState(() => _mushafCachedPages = count);
  }

  /// Ukur total ukuran mushaf + yang sudah tersimpan.
  /// Total adalah ESTIMASI dari rata-rata 24 halaman tersebar (ditandai
  /// "±"); ukuran unduhan sesungguhnya dihitung dari file yang masuk.
  Future<({int totalBytes, bool known, int cachedPages, int cachedBytes})>
      _measureMushaf() async {
    await QuranImageCacheManager.migrateLegacyCacheIfNeeded();
    final cm = QuranImageCacheManager.instance;
    int cachedPages = 0;
    int cachedBytes = 0;
    for (int i = 1; i <= kTotalMushafPages; i++) {
      final info = await cm.getFileFromCache(mushafPageUrl(i));
      if (info != null) {
        cachedPages++;
        try {
          cachedBytes += await info.file.length();
        } catch (_) {}
      }
    }
    final sample = <int>[
      for (int i = 0; i < 24; i++) 1 + (i * kTotalMushafPages ~/ 24)
    ];
    final client = http.Client();
    int sum = 0;
    int ok = 0;
    try {
      final results = await Future.wait(sample.map((page) async {
        try {
          final res = await client
              .head(Uri.parse(mushafPageUrl(page)))
              .timeout(const Duration(seconds: 10));
          return int.tryParse(res.headers['content-length'] ?? '');
        } catch (_) {
          return null;
        }
      }));
      for (final len in results) {
        if (len != null) {
          sum += len;
          ok++;
        }
      }
    } finally {
      client.close();
    }
    if (ok == 0) {
      return (
        totalBytes: 0,
        known: false,
        cachedPages: cachedPages,
        cachedBytes: cachedBytes
      );
    }
    return (
      totalBytes: (sum / ok * kTotalMushafPages).round(),
      known: true,
      cachedPages: cachedPages,
      cachedBytes: cachedBytes
    );
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _tabController.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    List<dynamic>? list;
    try {
      list = await ApiService.getSurahList();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _surahs = list ?? [];
      _loading = false;
    });
  }

  Future<void> _loadHistory() async {
    final last = await QuranReadingService.getLastRead();
    final history = await QuranReadingService.getHistory();
    final bookmarks = await QuranReadingService.getBookmarks();
    if (!mounted) return;
    setState(() {
      _lastRead = last;
      _history = history;
      _bookmarks = bookmarks;
      _historyLoading = false;
    });
  }

  String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r"[\s'’‘-]"), '')
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '');

  bool _matches(String name, String arabic, int number) {
    final query = _normalize(_search.text);
    if (query.isEmpty) return true;
    if (int.tryParse(query) != null) return number.toString() == query;
    return _normalize(name).contains(query) ||
        _normalize(arabic).contains(query);
  }

  Future<void> _download() async {
    // 1. Hitung ukuran dulu, dengan indikator menunggu.
    showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const AlertDialog(
              content: Row(children: [
                SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5)),
                SizedBox(width: 16),
                Expanded(child: Text('Menghitung ukuran mushaf…')),
              ]),
            ));
    final sizes = await _measureMushaf();
    if (!mounted) return;
    Navigator.pop(context); // tutup dialog "menghitung"

    // 2. Konfirmasi dengan kapasitas yang dibutuhkan.
    final totalStr =
        sizes.known ? '±${_formatBytes(sizes.totalBytes)}' : 'tidak dapat dihitung';
    final remaining =
        sizes.known ? max(0, sizes.totalBytes - sizes.cachedBytes) : 0;
    final allCached = sizes.cachedPages >= kTotalMushafPages;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              scrollable: true,
              title: const MarkazDialogTitle('Simpan mushaf',
                  icon: Icons.download_outlined),
              content: Text(
                  'Unduh $kTotalMushafPages halaman agar mushaf dapat dibaca tanpa internet.\n\n'
                  'Butuh $totalStr ruang penyimpanan.\n'
                  'Sudah tersimpan: ${sizes.cachedPages}/$kTotalMushafPages halaman (${_formatBytes(sizes.cachedBytes)}).'
                  '${sizes.known && remaining > 0 ? '\nMasih perlu diunduh: ±${_formatBytes(remaining)}.' : ''}'
                  '${allCached ? '\nSemua halaman sudah tersimpan.' : ''}\n\n'
                  'Gunakan koneksi yang stabil. Halaman yang sudah tersimpan akan dilewati.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Nanti')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child:
                        Text(allCached ? 'Periksa ulang' : 'Mulai unduh')),
              ],
            ));
    if (!mounted || confirmed != true) return;

    // 3. Dialog progres (MB + halaman).
    await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => _DownloadMushafDialog(
              totalBytes: sizes.totalBytes,
              alreadyBytes: sizes.cachedBytes,
            ));

    // 4. Segarkan status setelah dialog ditutup.
    if (mounted) _loadMushafStatus();
  }

  // ── Pembuka mode baca ─────────────────────────────────────────────

  /// Buka posisi tersimpan di modenya; setelah kembali, segarkan Riwayat.
  Future<void> _openInMode({
    required String mode,
    required int page,
    int? surah,
    int? ayah,
  }) async {
    await QuranReadingService.updatePref('lastMode', mode);
    if (!mounted) return;
    final Widget target;
    switch (mode) {
      case QuranReadingService.modeAyah:
        target = QuranAyahReaderScreen(
          initialSurah: surah ?? getSurahForPage(page.clamp(1, 604)),
          initialAyah: ayah,
        );
      case QuranReadingService.modeMushaf:
        target = MushafViewerScreen(initialPage: page);
      case QuranReadingService.modePage:
      default:
        target = QuranReaderScreen(
          initialPage: page.clamp(1, 604),
          initialSurah: surah,
          initialAyah: ayah,
        );
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => target),
    );
    _loadHistory();
  }

  /// Bottom sheet pilih mode — tampil SETIAP kali surah/juz diklik
  /// (mode tidak diingat).
  void _showModeSheet({
    required int surah,
    required int ayah,
    required int page,
    required String title,
  }) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              ListTile(
                leading: _modeIcon(Icons.auto_stories),
                title: const Text('Per Halaman'),
                subtitle: const Text('Mushaf Madani dengan warna tajwid'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openInMode(
                    mode: QuranReadingService.modePage,
                    page: page,
                    surah: surah,
                    ayah: ayah,
                  );
                },
              ),
              ListTile(
                leading: _modeIcon(Icons.list_alt),
                title: const Text('Per Ayat + Terjemahan'),
                subtitle: const Text(
                    'Ayat demi ayat dengan terjemahan Indonesia'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openInMode(
                    mode: QuranReadingService.modeAyah,
                    page: page,
                    surah: surah,
                    ayah: ayah,
                  );
                },
              ),
              ListTile(
                leading: _modeIcon(Icons.menu_book),
                title: const Text('Mushaf Asli'),
                subtitle: const Text('Gambar mushaf, 608 halaman'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openInMode(
                    mode: QuranReadingService.modeMushaf,
                    page: page,
                    surah: surah,
                    ayah: ayah,
                  );
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Widget _modeIcon(IconData icon) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: MarkazColors.tint,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 20, color: MarkazColors.ink),
    );
  }

  // ── Bantuan data juz (dari paket qcf, pemetaan Madani 604) ────────

  /// Ayat pertama halaman: {surah, start} dari getPageData.
  ({int surah, int ayah}) _pageStart(int page) {
    try {
      final data = getPageData(page);
      if (data.isNotEmpty) {
        return (
          surah: data.first['surah'] as int,
          ayah: data.first['start'] as int
        );
      }
    } catch (_) {}
    final s = getSurahForPage(page);
    return (surah: s, ayah: 1);
  }

  /// Ayat terakhir halaman: {surah, end} dari getPageData.
  ({int surah, int ayah}) _pageEnd(int page) {
    try {
      final data = getPageData(page);
      if (data.isNotEmpty) {
        return (
          surah: data.last['surah'] as int,
          ayah: data.last['end'] as int
        );
      }
    } catch (_) {}
    final s = getSurahForPage(page);
    return (surah: s, ayah: 1);
  }

  /// Penggalan awal ayat (3–4 kata) untuk baris juz, membersihkan simbol
  /// Rub' el Hizb (۞) & waqaf agar bukan sekadar tanda bintang.
  String _juzFirstWord(int surah, int ayah) {
    try {
      final text = getVerse(surah, ayah)
          .replaceAll(RegExp(r'[\u06DE\u06E9\u06D6-\u06DC\u06DF-\u06ED]'), ' ')
          .replaceAll(RegExp(r'[\u0660-\u0669\u06F0-\u06F90-9]+'), '')
          .replaceAll('\n', ' ')
          .trim();
      final words = text
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      if (words.isEmpty) return '';
      return words.take(4).join(' ');
    } catch (_) {
      return '';
    }
  }

  String _modeLabel(String mode) {
    switch (mode) {
      case QuranReadingService.modeAyah:
        return 'Per Ayat';
      case QuranReadingService.modeMushaf:
        return 'Mushaf Asli';
      case QuranReadingService.modePage:
      default:
        return 'Per Halaman';
    }
  }

  String _formatTime(int millis) {
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    return '${d.day}/${d.month}/${d.year} '
        '${d.hour}:${d.minute.toString().padLeft(2, '0')}';
  }

  /// Judul penanda/bookmark: "QS. Al-Baqarah 2: Ayat 6" atau "Halaman N".
  String _positionTitle(Map<String, dynamic> item) {
    final surah = item['surah'] as int?;
    final ayah = item['ayah'] as int?;
    final page = item['page'] as int? ?? 1;
    if (surah != null && ayah != null) {
      return 'QS. ${surahNamesLatin[surah]} $surah: Ayat $ayah';
    }
    return 'Halaman $page';
  }

  Future<void> _openBookmark(Map<String, dynamic> b) async {
    await _openInMode(
      mode: b['mode'] as String? ?? QuranReadingService.modePage,
      page: b['page'] as int? ?? 1,
      surah: b['surah'] as int?,
      ayah: b['ayah'] as int?,
    );
  }

  @override
  Widget build(BuildContext context) {
    final surahs = _surahs
        .where((s) =>
            _matches('${s['name_latin']}', '${s['name']}', s['number'] as int))
        .toList();
    final juz = List.generate(30, (i) => i + 1).where((j) {
      final query = _normalize(_search.text).replaceFirst(RegExp(r'^juz'), '');
      if (query.isEmpty) return true;
      if (int.tryParse(query) != null) return j.toString() == query;
      return _normalize(
              '${juzNames[j]} ${surahNamesLatin[getSurahForPage(juzStartPage[j])]}')
          .contains(query);
    }).toList();
    final count = _tabIndex == 1 ? juz.length : surahs.length;
    return Scaffold(
      appBar: AppBar(
        title: const Text("Al-Qur’an"),
        actions: [
          IconButton(
            tooltip: 'Panduan Al-Qur\'an',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () =>
                showFeatureGuideSheet(context, FeatureGuideId.quran),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Surah'),
            Tab(text: 'Juz'),
            Tab(text: 'Riwayat'),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        // NestedScrollView: kartu header + pencarian ikut bergulir bila
        // tidak muat (mis. teks 200%), sementara TabBarView selalu
        // mengisi sisa layar. Column kaku di sini meluap pada teks besar.
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: MarkazColors.tint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.menu_book_rounded, size: 30),
                      const SizedBox(height: 12),
                      Text(
                        'Ruang untuk membaca',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Pilih surah atau juz, lalu pilih cara membaca: '
                        'per halaman, per ayat dengan terjemahan, atau '
                        'mushaf asli.',
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          FilledButton.icon(
                            onPressed: () => _openInMode(
                              mode: QuranReadingService.modeMushaf,
                              page: 1,
                            ),
                            icon: const Icon(
                              Icons.auto_stories_outlined,
                              size: 20,
                            ),
                            label: const Text('Buka mushaf'),
                          ),
                          TextButton.icon(
                            onPressed: _download,
                            icon:
                                const Icon(Icons.download_outlined, size: 20),
                            label: const Text('Unduh'),
                          ),
                          TextButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const QuranTajwidGuideScreen(),
                              ),
                            ),
                            icon: const Icon(Icons.school, size: 20),
                            label: const Text('Panduan Tajwid'),
                          ),
                        ],
                      ),
                      if (_mushafDownloaded) ...[
                        const SizedBox(height: 12),
                        const Row(children: [
                          Icon(Icons.check_circle_outline, size: 16),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Mushaf sudah diunduh — siap dibaca offline',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ]),
                      ] else if (_mushafCachedPages > 0) ...[
                        const SizedBox(height: 12),
                        Row(children: [
                          const Icon(Icons.download_done_outlined, size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '$_mushafCachedPages/$kTotalMushafPages halaman sudah tersimpan',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ]),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (_tabIndex < 2)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          labelText:
                              _tabIndex == 1 ? 'Cari juz' : 'Cari surah',
                          hintText: _tabIndex == 1
                              ? 'Nomor juz atau surah awal'
                              : 'Nama atau nomor surah',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Hapus pencarian',
                                  onPressed: _search.clear,
                                  icon: const Icon(Icons.close),
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '$count ${_tabIndex == 1 ? 'juz' : 'surah'}'
                        '${_search.text.trim().isEmpty ? '' : ' ditemukan'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
          ],
          body: TabBarView(
            controller: _tabController,
            children: [
              _surahList(surahs),
              _juzList(juz),
              _historyTab(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _surahList(List<dynamic> surahs) {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      );
    }
    if (surahs.isEmpty) {
      return SingleChildScrollView(
        child: Center(
          child: MarkazState(
            title: _surahs.isEmpty
                ? 'Surah belum dapat dimuat'
                : 'Tidak ditemukan',
            message: _surahs.isEmpty
                ? 'Periksa koneksi lalu coba lagi. Mushaf yang sudah diunduh tetap dapat dibuka.'
                : 'Coba nama atau nomor yang lain.',
            pose: _surahs.isEmpty ? MascotPose.help : MascotPose.empty,
            actionLabel: _surahs.isEmpty ? 'Coba lagi' : 'Hapus pencarian',
            onAction: _surahs.isEmpty ? _fetch : _search.clear,
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      itemCount: surahs.length,
      itemBuilder: (context, i) {
        final s = surahs[i];
        final number = s['number'] as int;
        return _entry(
          number: number,
          title: '${s['name_latin']}',
          subtitle: '${s['revelation']} • ${s['number_of_ayahs']} ayat',
          arabic: '${s['name']}',
          onTap: () => _showModeSheet(
            surah: number,
            ayah: 1,
            page: getSurahStartPage(number),
            title: 'QS. ${s['name_latin']}',
          ),
        );
      },
    );
  }

  Widget _juzList(List<int> juz) {
    if (juz.isEmpty) {
      return SingleChildScrollView(
        child: Center(
          child: MarkazState(
            title: 'Tidak ditemukan',
            message: 'Coba nomor juz yang lain.',
            pose: MascotPose.empty,
            actionLabel: 'Hapus pencarian',
            onAction: _search.clear,
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      itemCount: juz.length,
      itemBuilder: (context, i) {
        final j = juz[i];
        final start = juzStartPage[j];
        final endPage = j < 30 ? juzStartPage[j + 1] - 1 : 604;
        final first = _pageStart(start);
        final last = _pageEnd(endPage);
        final firstWord = _juzFirstWord(first.surah, first.ayah);
        return _entry(
          number: j,
          title: 'Juz $j',
          subtitle:
              '${surahNamesLatin[first.surah]} ${first.ayah} – '
              '${surahNamesLatin[last.surah]} ${last.ayah}',
          arabic: firstWord.isEmpty ? null : firstWord,
          detail: 'Halaman $start–$endPage',
          onTap: () => _showModeSheet(
            surah: first.surah,
            ayah: first.ayah,
            page: start,
            title: 'Juz $j',
          ),
        );
      },
    );
  }

  Widget _historyTab() {
    if (_historyLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      );
    }
    final last = _lastRead ?? (_history.isNotEmpty ? _history.first : null);
    final bookmarks = _bookmarks;
    final recent = _history;
    if (last == null && bookmarks.isEmpty && recent.isEmpty) {
      return const SingleChildScrollView(
        child: Center(
          child: MarkazState(
            title: 'Belum ada riwayat bacaan',
            message:
                'Mulai membaca surah/juz atau tandai ayat lewat menu saat membaca.',
            pose: MascotPose.empty,
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        if (last != null) ...[
          Text(
            _lastRead != null ? 'Terakhir dibaca' : 'Bacaan terakhir',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _positionTitle(last),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_modeLabel(last['mode'] as String? ?? 'page')} • '
                    '${_formatTime(last['updatedAt'] as int? ?? 0)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: MarkazColors.muted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _openInMode(
                        mode: last['mode'] as String? ??
                            QuranReadingService.modePage,
                        page: last['page'] as int? ?? 1,
                        surah: last['surah'] as int?,
                        ayah: last['ayah'] as int?,
                      ),
                      icon: const Icon(Icons.play_arrow, size: 20),
                      label: const Text('Lanjutkan'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (bookmarks.isNotEmpty) ...[
          const Text(
            'Bookmark',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          ...bookmarks.map(
            (b) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(_positionTitle(b)),
                subtitle: Text(
                  '${_modeLabel(b['mode'] as String? ?? 'page')} • '
                  '${_formatTime(b['createdAt'] as int? ?? 0)}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Hapus bookmark',
                  onPressed: () async {
                    await QuranReadingService.removeBookmark(
                      b['id'] as String,
                    );
                    _loadHistory();
                  },
                ),
                onTap: () => _openBookmark(b),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (recent.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Riwayat bacaan',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              TextButton(
                onPressed: () async {
                  await QuranReadingService.clearHistory();
                  _loadHistory();
                },
                child: const Text('Bersihkan'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ...recent.map(
            (h) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.history_rounded,
                    color: MarkazColors.muted),
                title: Text(_positionTitle(h)),
                subtitle: Text(
                  '${_modeLabel(h['mode'] as String? ?? 'page')} • '
                  'Hal. ${h['page'] ?? 1} • '
                  '${_formatTime(h['updatedAt'] as int? ?? 0)}',
                ),
                onTap: () => _openBookmark(h),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _entry(
          {required int number,
          required String title,
          required String subtitle,
          String? arabic,
          String? detail,
          required VoidCallback onTap}) =>
      Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                        width: 44,
                        constraints: const BoxConstraints(minHeight: 44),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: MarkazColors.gold,
                            borderRadius: BorderRadius.circular(12)),
                        child: Text('$number',
                            style:
                                const TextStyle(fontWeight: FontWeight.w600))),
                    const SizedBox(width: 14),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(title,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 16)),
                          const SizedBox(height: 4),
                          Text(subtitle,
                              style: const TextStyle(
                                  fontSize: 12, color: MarkazColors.muted)),
                          if (arabic != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(arabic,
                                    textDirection: TextDirection.rtl,
                                    style: const TextStyle(
                                        fontFamily: 'Amiri', fontSize: 22))),
                          if (detail != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(detail)),
                        ])),
                    const Icon(Icons.chevron_right,
                        size: 20, color: MarkazColors.muted),
                  ],
                ))),
      );
}

class _DownloadMushafDialog extends StatefulWidget {
  /// Estimasi total ukuran (byte, 0 bila tidak dapat dihitung).
  final int totalBytes;

  /// Byte yang sudah tersimpan sebelum unduhan ini dimulai.
  final int alreadyBytes;

  const _DownloadMushafDialog(
      {required this.totalBytes, required this.alreadyBytes});

  @override
  State<_DownloadMushafDialog> createState() => _DownloadMushafDialogState();
}

class _DownloadMushafDialogState extends State<_DownloadMushafDialog> {
  int _progress = 0;
  int _downloadedBytes = 0;
  bool _isDownloading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _downloadedBytes = widget.alreadyBytes;
    _startDownload();
  }

  Future<void> _startDownload() async {
    setState(() {
      _isDownloading = true;
      _hasError = false;
    });
    try {
      final cacheManager = QuranImageCacheManager.instance;
      for (int i = 1; i <= kTotalMushafPages; i++) {
        if (!mounted) return;
        final url = mushafPageUrl(i);
        final file = await cacheManager.getFileFromCache(url);
        if (!mounted) return;
        if (file == null) {
          final downloaded = await cacheManager.downloadFile(url);
          try {
            _downloadedBytes += await downloaded.file.length();
          } catch (_) {}
        }
        if (!mounted) return;
        setState(() => _progress = i);
      }
      // Selesai penuh → tandai agar lain kali tidak dihitung ulang.
      await QuranCacheService.saveMushafDownloaded(
          cloudName: AppConfig.cloudinaryCloudName,
          pageCount: kTotalMushafPages);
      if (mounted) setState(() => _isDownloading = false);
    } catch (_) {
      if (mounted)
        setState(() {
          _isDownloading = false;
          _hasError = true;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pct = widget.totalBytes > 0
        ? (_downloadedBytes / widget.totalBytes).clamp(0.0, 1.0)
        : _progress / kTotalMushafPages;
    final sizeLine = widget.totalBytes > 0
        ? '${_formatBytes(_downloadedBytes)} dari ${_formatBytes(widget.totalBytes)} • ${(pct * 100).toInt()}%'
        : '${_formatBytes(_downloadedBytes)} terunduh';
    return AlertDialog(
      scrollable: true,
      backgroundColor: _kCard2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const MarkazDialogTitle('Unduh mushaf',
          icon: Icons.download_outlined),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isDownloading) ...[
            const Text('Mengunduh halaman untuk akses offline...',
                style: TextStyle(color: MarkazColors.ink, fontSize: 13)),
            const SizedBox(height: 16),
            LinearProgressIndicator(
                value: pct, color: MarkazColors.ink, backgroundColor: _kDiv),
            const SizedBox(height: 8),
            Text(sizeLine,
                style: const TextStyle(color: _kSec, fontSize: 12)),
            const SizedBox(height: 4),
            Text('$_progress / $kTotalMushafPages halaman',
                style: const TextStyle(color: _kSec, fontSize: 12)),
          ] else if (_hasError) ...[
            const Icon(Icons.error_outline,
                color: MarkazColors.danger, size: 48),
            const SizedBox(height: 16),
            Text(
                'Gagal mengunduh di halaman ${_progress + 1}. ${_formatBytes(_downloadedBytes)} sudah tersimpan — halaman yang sudah tersimpan akan dilewati saat mencoba lagi.',
                style: const TextStyle(color: MarkazColors.ink, fontSize: 13),
                textAlign: TextAlign.center),
          ] else ...[
            const Icon(Icons.check_circle_outline,
                color: MarkazColors.ink, size: 48),
            const SizedBox(height: 16),
            Text(
                'Mushaf berhasil diunduh dan siap dibaca offline! (${_formatBytes(_downloadedBytes)} tersimpan di perangkat.)',
                style: const TextStyle(color: MarkazColors.ink, fontSize: 13),
                textAlign: TextAlign.center),
          ]
        ],
      ),
      actions: [
        if (_hasError)
          FilledButton(
              onPressed: _startDownload, child: const Text('Coba lagi')),
        if (!_isDownloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child:
                const Text('Tutup', style: TextStyle(color: MarkazColors.ink)),
          )
        else
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal', style: TextStyle(color: _kSec)),
          ),
      ],
    );
  }
}
