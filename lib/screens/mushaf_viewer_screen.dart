import '../theme/markaz_theme.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:qcf_quran_lite/qcf_quran_lite.dart';
import '../data/quran_pages.dart';
import '../services/quran_image_cache_manager.dart';
import '../services/quran_reading_service.dart';

const _kGold = MarkazColors.gold;
const _kGoldLight = MarkazColors.ink;
const _kGoldDim = MarkazColors.tint;
const _kTextSec = MarkazColors.muted;
const _kBgCard2 = MarkazColors.ivory;

class MushafViewerScreen extends StatefulWidget {
  final int initialPage;
  const MushafViewerScreen({super.key, this.initialPage = 1});

  @override
  State<MushafViewerScreen> createState() => _MushafViewerScreenState();
}

class _MushafViewerScreenState extends State<MushafViewerScreen> {
  late final PageController _ctrl;
  late int _currentPage;
  bool _showOverlay = true;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, kTotalMushafPages);
    // Animasi kertas (paper_curl) DIHAPUS 11 Nov 2026 atas perintah user:
    // sulit di-RTL-kan (cermin ganda + indeks terbalik, arah lipat tak
    // kunjung benar) — dikerjakan lagi kapan-kapan. Penggantinya PageView
    // polos dengan reverse: true — halaman 0 di kanan, geser kiri =
    // halaman berikut, persis arah baca mushaf. Tanpa cermin, tanpa
    // indeks terbalik: indeks widget i = halaman mushaf (i + 1).
    _ctrl = PageController(initialPage: _currentPage - 1);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    unawaited(_recordMushafHistory(_currentPage));
  }

  Future<void> _recordMushafHistory(int page) async {
    final first = _firstAyahOfPage(page);
    await QuranReadingService.recordHistory(
      surah: first?.surah,
      ayah: first?.ayah,
      page: page,
      mode: QuranReadingService.modeMushaf,
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _precache(int currentPage) {
    for (final d in [-2, -1, 1, 2]) {
      final p = currentPage + d;
      if (p >= 1 && p <= kTotalMushafPages) {
        precacheImage(NetworkImage(mushafPageUrl(p)), context);
      }
    }
  }

  void _goToPage(int page) {
    final p = page.clamp(1, kTotalMushafPages);
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.jumpToPage(p - 1);
    } else if (p == _currentPage + 1) {
      // Satu halaman maju (di PageView reverse, ini geser ke kiri).
      _ctrl.nextPage(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut);
    } else if (p == _currentPage - 1) {
      _ctrl.previousPage(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut);
    } else {
      _ctrl.jumpToPage(p - 1);
    }
  }

  void _showJumpDialog() {
    String answer = '$_currentPage';
    final form = GlobalKey<FormState>();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        scrollable: true,
        backgroundColor: _kBgCard2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Lompat ke Halaman',
            style: TextStyle(color: _kGoldLight)),
        content: Form(
            key: form,
            child: TextFormField(
              initialValue: answer,
              onChanged: (v) => answer = v,
              validator: (v) {
                final page = int.tryParse(v ?? '');
                return page == null || page < 1 || page > kTotalMushafPages
                    ? 'Masukkan halaman 1–$kTotalMushafPages.'
                    : null;
              },
              keyboardType: TextInputType.number,
              autofocus: true,
              textAlign: TextAlign.center,
              style: const TextStyle(color: MarkazColors.ink, fontSize: 20),
              decoration: InputDecoration(
                hintText: '1 – $kTotalMushafPages',
                hintStyle: const TextStyle(color: _kTextSec),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide:
                        BorderSide(color: _kGold.withValues(alpha: 0.4))),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: MarkazColors.ink)),
              ),
            )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal', style: TextStyle(color: _kTextSec))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: _kGold,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            onPressed: () {
              if (!form.currentState!.validate()) return;
              final p = int.parse(answer);
              Navigator.pop(context);
              _goToPage(p);
            },
            child: const Text('Pergi',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surahNum = getSurahForPage(_currentPage);
    final juzNum = getJuzForPage(_currentPage);
    final surahName = surahNamesLatin[surahNum];

    return Scaffold(
      backgroundColor: Colors.white,
      body: GestureDetector(
        onTap: () => setState(() => _showOverlay = !_showOverlay),
        child: Stack(
          children: [
            // ── PageView polos (tanpa animasi kertas): geser kiri =
            // halaman berikut (RTL via reverse). Animasi curl dihapus
            // 11 Nov — dikerjakan lagi kapan-kapan.
            PageView.builder(
              controller: _ctrl,
              reverse: true,
              itemCount: kTotalMushafPages,
              onPageChanged: (i) {
                final page = i + 1;
                setState(() => _currentPage = page);
                _precache(page);
                unawaited(_recordMushafHistory(page));
              },
              itemBuilder: (context, index) => _buildPage(index + 1),
            ),

            // ── Overlay ──────────────────────────────────────────────────────
            AnimatedOpacity(
              opacity: _showOverlay ? 1.0 : 0.0,
              duration: Duration(
                  milliseconds:
                      MediaQuery.disableAnimationsOf(context) ? 0 : 180),
              child: IgnorePointer(
                ignoring: !_showOverlay,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildTopBar(surahName, juzNum),
                    _buildBottomBar(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPage(int pageNum) {
    final url = mushafPageUrl(pageNum);
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
        10,
        MediaQuery.of(context).padding.top + 8,
        10,
        MediaQuery.of(context).padding.bottom + 8,
      ),
      child: InteractiveViewer(
        minScale: 1.0,
        maxScale: 3.0,
        child: Center(
          child: CachedNetworkImage(
            imageUrl: url,
            cacheManager: QuranImageCacheManager.instance,
            fit: BoxFit.contain,
        // Loading
        progressIndicatorBuilder: (context, url, progress) {
          final pct = progress.progress;
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: 52,
                height: 52,
                child: CircularProgressIndicator(
                  value: pct,
                  valueColor: const AlwaysStoppedAnimation<Color>(_kGold),
                  strokeWidth: 3,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                pct != null
                    ? 'Memuat ${(pct * 100).toInt()}%'
                    : 'Memuat halaman $pageNum...',
                style: const TextStyle(color: _kTextSec, fontSize: 13),
              ),
            ]),
          );
        },
        // Error
        errorWidget: (context, url, error) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.signal_wifi_off_rounded,
                color: _kTextSec, size: 52),
            const SizedBox(height: 10),
            Text('Halaman $pageNum belum di-cache',
                style: const TextStyle(color: _kTextSec, fontSize: 13)),
            const SizedBox(height: 4),
            const Text('Butuh koneksi internet untuk pertama kali',
                style: TextStyle(color: _kTextSec, fontSize: 11)),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => setState(() {}),
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Coba Lagi'),
              style: ElevatedButton.styleFrom(
                  backgroundColor: _kGoldDim,
                  foregroundColor: _kGoldLight,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
            ),
          ]),
        ),
      ),
        ),
      ),
    );
  }

  Widget _buildTopBar(String surahName, int juzNum) {
    return Container(
      decoration: BoxDecoration(
        color: MarkazColors.surface,
      ),
      padding: EdgeInsets.fromLTRB(
          16, MediaQuery.of(context).padding.top + 10, 16, 12),
      child: Row(children: [
        // Tombol kembali
        GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: MarkazColors.tint,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _kGold.withValues(alpha: 0.4)),
            ),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.arrow_back_ios_new, color: _kGoldLight, size: 14),
              SizedBox(width: 6),
              Text('Kembali',
                  style: TextStyle(color: _kGoldLight, fontSize: 12)),
            ]),
          ),
        ),
        const Spacer(),
        // Info surah & juz
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(surahName,
              style: const TextStyle(
                  color: _kGoldLight,
                  fontSize: 14,
                  fontWeight: FontWeight.w700)),
          Text('Juz $juzNum  ·  Hal. $_currentPage / $kTotalMushafPages',
              style: const TextStyle(color: _kTextSec, fontSize: 11)),
        ]),
      ]),
    );
  }

  /// Ayat pertama halaman saat ini (dari getPageData paket lite).
  /// null = halaman 605–608 (di luar teks Quran) atau data tidak
  /// tersedia → penanda disimpan sebagai halaman saja.
  ({int surah, int ayah})? _firstAyahOfPage(int page) {
    if (page > 604) return null;
    try {
      final data = getPageData(page);
      if (data.isEmpty) return null;
      return (
        surah: data.first['surah'] as int,
        ayah: data.first['start'] as int
      );
    } catch (_) {
      return null;
    }
  }

  Widget _buildBottomBar() {
    return Container(
      decoration: BoxDecoration(
        color: MarkazColors.surface,
      ),
      padding: EdgeInsets.fromLTRB(
          20, 12, 20, MediaQuery.of(context).padding.bottom + 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Tombol next (kiri = halaman berikutnya, RTL: maju ke kiri)
          _navBtn(
            Icons.chevron_left,
            enabled: _currentPage < kTotalMushafPages,
            onTap: () => _goToPage(_currentPage + 1),
          ),
          // Lompat ke halaman
          GestureDetector(
            onTap: _showJumpDialog,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
              decoration: BoxDecoration(
                color: _kGoldDim,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _kGold.withValues(alpha: 0.5)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.swap_vert, color: _kGoldLight, size: 14),
                const SizedBox(width: 6),
                Text('Halaman $_currentPage',
                    style: const TextStyle(
                        color: _kGoldLight,
                        fontSize: 13,
                        fontWeight: FontWeight.bold)),
              ]),
            ),
          ),
          // Penanda / bookmark halaman ini
          PopupMenuButton<String>(
            icon: const Icon(Icons.bookmark_add_outlined,
                color: _kGoldLight, size: 26),
            tooltip: 'Penanda',
            onSelected: (value) async {
              final first = _firstAyahOfPage(_currentPage);
              if (value == 'mark') {
                await QuranReadingService.saveLastRead(
                  surah: first?.surah,
                  ayah: first?.ayah,
                  page: _currentPage,
                  mode: QuranReadingService.modeMushaf,
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Ditandai sebagai terakhir dibaca'),
                    ),
                  );
                }
              } else if (value == 'bookmark') {
                final added = await QuranReadingService.addBookmark(
                  surah: first?.surah,
                  ayah: first?.ayah,
                  page: _currentPage,
                  mode: QuranReadingService.modeMushaf,
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(added
                          ? 'Bookmark ditambahkan'
                          : 'Halaman ini sudah di-bookmark'),
                    ),
                  );
                }
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'mark',
                child: Text('Tandai terakhir dibaca'),
              ),
              PopupMenuItem(
                value: 'bookmark',
                child: Text('Tambah bookmark halaman'),
              ),
            ],
          ),
          // Tombol prev (kanan = halaman sebelumnya, RTL: mundur ke kanan)
          _navBtn(
            Icons.chevron_right,
            enabled: _currentPage > 1,
            onTap: () => _goToPage(_currentPage - 1),
          ),
        ],
      ),
    );
  }

  Widget _navBtn(IconData icon,
      {required bool enabled, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        opacity: enabled ? 1.0 : 0.3,
        duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: MarkazColors.tint,
            shape: BoxShape.circle,
            border: Border.all(color: _kGold.withValues(alpha: 0.4)),
          ),
          child: Icon(icon, color: _kGoldLight, size: 26),
        ),
      ),
    );
  }
}
