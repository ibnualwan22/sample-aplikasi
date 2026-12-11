import '../widgets/feature_guide_sheet.dart';
import '../widgets/home_shortcut_sheet.dart';
import '../widgets/prayer_schedule_sheet.dart';
import '../widgets/markaz_components.dart';
import '../theme/markaz_theme.dart';
import '../siakad/api.dart';
import '../siakad/prayer.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:adhan/adhan.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';
import 'denah_sakan_screen.dart';
import 'article_list_screen.dart';
import 'kiblat_screen.dart';
import 'siakad_portal_screen.dart';
import 'tafsir_screen.dart';
import 'article_detail_screen.dart';
import 'public_pengumuman_screen.dart';
import '../data/articles.dart';
import '../services/api_service.dart';
import '../services/feature_guide_service.dart';
import '../services/home_shortcut_service.dart';
import '../services/prayer_notification_service.dart';
import '../services/push_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';

// ============================================================
// WARNA TEMA — Putih & Emas
// ============================================================
const kBgDark = MarkazColors.surface;
const kBgCard = MarkazColors.surface;
const kBgCard2 = MarkazColors.ivory;
const kGold = MarkazColors.gold;
const kGoldLight = MarkazColors.ink;
const kGoldDark = MarkazColors.warning;
const kGoldDim = MarkazColors.tint;
const kTextPri = MarkazColors.ink;
const kTextSec = MarkazColors.muted;

class HomeScreen extends StatefulWidget {
  const HomeScreen(
      {super.key,
      this.isActive = true,
      this.santriLoggedIn = false,
      this.onOpenSiakad,
      this.onOpenFeature,
      this.onOpenResults,
      this.onSantriLoaded});
  final bool isActive;
  // Diisi MainLayout dari status login portal SIAKAD; dipakai untuk
  // memuat ulang kartu santri saat login/logout lewat portal.
  final bool santriLoggedIn;
  final VoidCallback? onOpenSiakad, onOpenResults;
  final void Function(String featureTitle)? onOpenFeature;
  final void Function(Json? me)? onSantriLoaded;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  String _currentDate = '';
  String _lokasiKota = 'Mencari lokasi...';
  String _nextPrayerName = 'MEMUAT...';
  String _nextPrayerTime = '--:--';
  String _countdownStr = '--:--:--';
  String _currentTime = '';
  bool _isLoading = true;
  double _lat = -7.7613;
  double _lng = 112.1818;

  DateTime? _nextPrayerDt;
  Timer? _timer;
  bool _appResumed = true;
  String _cachedDailyKey = '';
  List<(String, String)> _cachedDailyPrayers = const [];

  // Butir 7: carousel artikel (5 terbaru, auto-slide 5 detik).
  List<dynamic> _artikelCarousel = [];
  bool _artikelGagal = false;
  final ValueNotifier<int> _artikelPageNotifier = ValueNotifier<int>(0);
  PageController? _artikelCtrl;
  Timer? _artikelTimer;

  final _shorebirdUpdater = ShorebirdUpdater();

  // Dibuat malas di _loadSantri: konstruktor SantriApi membaca dotenv,
  // yang belum tentu siap saat State dibuat (mis. di tes widget).
  SantriApi? _santriApi;
  Json? _santriMe;
  List<String> _customShortcutIds =
      List<String>.of(HomeShortcutService.defaultCustomizableIds);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentDate =
        DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(DateTime.now());
    _updateClock();
    _initPrayerLocationAndNotifications();
    _syncTimers();
    _checkForUpdates();
    _loadCustomShortcuts();
    _loadSantri();
    _loadArtikelCarousel();
  }

  bool get _timersShouldRun => widget.isActive && _appResumed;

  void _syncTimers() {
    if (!_timersShouldRun) {
      _timer?.cancel();
      _timer = null;
      _artikelTimer?.cancel();
      _artikelTimer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      _updateCountdown();
      _updateClock();
      prayerInfo.value = (
        clock: _currentTime,
        location: _lokasiKota,
        prayer: _nextPrayerName,
        time: _nextPrayerTime,
        countdown: _countdownStr,
        schedule: _openPrayerSchedule,
      );
    });
    if (_artikelCarousel.length >= 2 && _artikelTimer == null) {
      _mulaiTimerArtikel();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed != resumed) {
      _appResumed = resumed;
      _syncTimers();
    }
  }

  Future<void> _loadCustomShortcuts() async {
    try {
      final ids = await HomeShortcutService.loadSelectedIds();
      if (!mounted) return;
      setState(() => _customShortcutIds = ids);
    } catch (_) {}
  }

  Future<void> _openShortcutCustomizer() async {
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxWidth: 560,
        maxHeight: MediaQuery.sizeOf(context).height * .88,
      ),
      builder: (_) => HomeShortcutCustomizerSheet(
        initialIds: _customShortcutIds,
        santriMe: _santriMe,
      ),
    );
    if (result == null || !mounted) return;
    final saved = await HomeShortcutService.saveSelectedIds(result);
    if (!mounted) return;
    setState(() => _customShortcutIds = saved);
  }

  Future<void> _checkForUpdates() async {
    try {
      if (!_shorebirdUpdater.isAvailable) return;

      final currentPatch = await _shorebirdUpdater.readCurrentPatch();
      final currentVersion = currentPatch?.number ?? 0;

      final status = await _shorebirdUpdater.checkForUpdate();

      if (status == UpdateStatus.outdated && mounted) {
        _showUpdateDialog(context, currentVersion);
      }
    } catch (e) {
      debugPrint('Shorebird error: $e');
    }
  }

  void _showUpdateDialog(BuildContext ctx, int currentVersion) {
    showDialog(
        context: ctx,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
              backgroundColor: kBgCard,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: const [
                  Icon(Icons.system_update_alt, color: MarkazColors.ink),
                  SizedBox(width: 10),
                  Expanded(
                      child: Text('Pembaruan aplikasi',
                          style: TextStyle(
                              color: MarkazColors.ink,
                              fontSize: 18,
                              fontWeight: FontWeight.bold))),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'Terdapat versi pembaruan aplikasi terbaru dari Markaz. (Versi Lama Anda: v$currentVersion)',
                      style: const TextStyle(
                          color: MarkazColors.muted,
                          fontSize: 13,
                          height: 1.4)),
                  const SizedBox(height: 16),
                  const Text('Silakan unduh untuk memperbarui.',
                      style: TextStyle(
                          color: kGoldLight,
                          fontSize: 12,
                          fontStyle: FontStyle.italic)),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Nanti Saja',
                      style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kGold,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () async {
                    Navigator.pop(context);
                    if (ctx.mounted)
                      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                          content: Text(
                              'Mengunduh Pembaruan di Latar Belakang...')));
                    try {
                      await _shorebirdUpdater.update();
                      if (ctx.mounted) {
                        showDialog(
                          context: ctx,
                          builder: (_) => AlertDialog(
                            backgroundColor: kBgCard,
                            title: const Text('Berhasil Diunduh!',
                                style: TextStyle(color: MarkazColors.ink)),
                            content: const Text(
                                'Silakan tutup aplikasi ini sepenuhnya (Hapus dari Recent Apps) dan buka Google/Aplikasi kembali untuk menikmati fitur baru!',
                                style: TextStyle(color: MarkazColors.muted)),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Mengerti',
                                      style:
                                          TextStyle(color: MarkazColors.ink)))
                            ],
                          ),
                        );
                      }
                    } catch (e) {
                      if (ctx.mounted)
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text('Gagal mengunduh pembaruan.')));
                    }
                  },
                  child: const Text('Unduh Sekarang',
                      style: TextStyle(
                          color: Colors.black, fontWeight: FontWeight.bold)),
                ),
              ],
            ));
  }

  void _openPrayerSchedule() {
    if (mounted) _showJadwalDialog(context);
  }

  void _updateClock() {
    final str = DateFormat('HH:mm').format(DateTime.now());
    if (mounted && _currentTime != str) {
      final date =
          DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(DateTime.now());
      _currentTime = str;
      if (date != _currentDate) setState(() => _currentDate = date);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _artikelTimer?.cancel();
    _artikelPageNotifier.dispose();
    _artikelCtrl?.dispose();
    _santriApi?.dispose();
    prayerInfo.value = (
      clock: prayerInfo.value.clock,
      location: prayerInfo.value.location,
      prayer: prayerInfo.value.prayer,
      time: prayerInfo.value.time,
      countdown: prayerInfo.value.countdown,
      schedule: null
    );
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant HomeScreen old) {
    super.didUpdateWidget(old);
    if (widget.isActive != old.isActive) {
      _syncTimers();
    }
    if (widget.santriLoggedIn && !old.santriLoggedIn) {
      _loadSantri();
    } else if (!widget.santriLoggedIn && old.santriLoggedIn) {
      setState(() => _santriMe = null);
    }
  }

  /// Data santri untuk sapaan di Beranda dan status login portal SIAKAD.
  Future<void> _loadSantri() async {
    try {
      final api = _santriApi ??= SantriApi();
      if (!await api.restore()) return;
      final me = obj(await api.call('/api/santri/me'));
      if (me['santri'] == null) return;
      if (!mounted) return;
      setState(() => _santriMe = me);
      widget.onSantriLoaded?.call(me);
    } catch (_) {}
  }

  String? get _santriNama {
    if (_santriMe == null) return null;
    final n = val(obj(_santriMe?['santri'])['nama']);
    return n == '—' ? null : n;
  }

  Future<void> _initPrayerLocationAndNotifications() async {
    final prayerSvc = PrayerNotificationService.instance;
    await prayerSvc.loadSettings();
    if (!mounted) return;
    if (prayerSvc.hasSavedLocation) {
      setState(() {
        _lat = prayerSvc.latitude;
        _lng = prayerSvc.longitude;
        _lokasiKota = prayerSvc.locationName;
      });
      _calcPrayer();
    }
    unawaited(prayerSvc.init().then((_) {
      if (mounted) {
        return prayerSvc.ensurePermissionPromptedOnce();
      }
      return Future<void>.value();
    }));
    if (!prayerSvc.isManualLocation) {
      await _determinePosition();
    }
  }

  // ── GPS ────────────────────────────────────────────────────
  Future<void> _determinePosition() async {
    final prayerSvc = PrayerNotificationService.instance;
    try {
      bool svc = await Geolocator.isLocationServiceEnabled();
      if (!svc) {
        if (mounted && !prayerSvc.hasSavedLocation) {
          setState(() => _lokasiKota = 'Tulungrejo, Pare (GPS Off)');
        }
        _calcPrayer();
        unawaited(
            prayerSvc.updateLocation(_lat, _lng, _lokasiKota, manual: false));
        return;
      }
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied)
        perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        final lbl =
            perm == LocationPermission.deniedForever ? 'Diblokir' : 'Ditahan';
        if (mounted && !prayerSvc.hasSavedLocation) {
          setState(() => _lokasiKota = 'Tulungrejo, Pare ($lbl)');
        }
        _calcPrayer();
        unawaited(
            prayerSvc.updateLocation(_lat, _lng, _lokasiKota, manual: false));
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      if (mounted)
        setState(() {
          _lat = pos.latitude;
          _lng = pos.longitude;
        });
      final url =
          'https://nominatim.openstreetmap.org/reverse?format=json&lat=${pos.latitude}&lon=${pos.longitude}';
      final res = await http
          .get(Uri.parse(url), headers: {'User-Agent': 'SigmaApp/1.0'});
      if (res.statusCode == 200 && mounted) {
        final addr =
            (jsonDecode(res.body)['address'] as Map<String, dynamic>?) ?? {};
        final v = addr['village'] ?? addr['suburb'] ?? addr['neighbourhood'];
        final d = addr['city_district'] ?? addr['county'] ?? addr['district'];
        final c = addr['city'] ??
            addr['town'] ??
            addr['municipality'] ??
            addr['state_district'];
        final parts = [v, d, c]
            .where((e) => e != null && e.toString().trim().isNotEmpty)
            .toSet()
            .toList();
        setState(() => _lokasiKota =
            parts.isNotEmpty ? parts.join(', ') : 'Lokasi Terdeteksi');
      } else if (mounted) {
        setState(() => _lokasiKota = 'Lokasi Terdeteksi');
      }
    } catch (_) {
      if (mounted && !prayerSvc.hasSavedLocation)
        setState(() => _lokasiKota = 'Tulungrejo, Pare (lokasi bawaan)');
    }
    _calcPrayer();
    unawaited(prayerSvc.updateLocation(_lat, _lng, _lokasiKota, manual: false));
  }

  void _showLocationDialog(BuildContext ctx) {
    showDialog(
            context: ctx,
            builder: (_) => LocationSearchDialog(onUseGps: () async {
                  await PrayerNotificationService.instance
                      .clearManualLocationFlag();
                  unawaited(_determinePosition());
                }))
        .then((result) {
      if (result != null && mounted) {
        final addr = result['address'] ?? {};
        final v = addr['village'] ?? addr['suburb'] ?? addr['neighbourhood'];
        final d = addr['city_district'] ?? addr['county'] ?? addr['district'];
        final c = addr['city'] ??
            addr['town'] ??
            addr['municipality'] ??
            addr['state_district'];
        final parts = [v, d, c]
            .where((e) => e != null && e.toString().trim().isNotEmpty)
            .toSet()
            .toList();
        setState(() {
          _lat = double.parse(result['lat']);
          _lng = double.parse(result['lon']);
          _lokasiKota = parts.isNotEmpty
              ? parts.join(', ')
              : (result['name'] ?? 'Wilayah Terpilih');
          _isLoading = true;
        });
        _calcPrayer();
        unawaited(PrayerNotificationService.instance
            .updateLocation(_lat, _lng, _lokasiKota, manual: true));
      }
    });
  }

  // ── Prayer ─────────────────────────────────────────────────
  void _calcPrayer() {
    final coords = Coordinates(_lat, _lng);
    final params = CalculationMethod.singapore.getParameters()
      ..madhab = Madhab.shafi;
    final now = DateTime.now();
    final today = PrayerTimes.today(coords, params);
    final list = [
      {'name': 'Subuh', 'dt': today.fajr},
      {'name': 'Zuhur', 'dt': today.dhuhr},
      {'name': 'Ashar', 'dt': today.asr},
      {'name': 'Maghrib', 'dt': today.maghrib},
      {'name': 'Isya', 'dt': today.isha},
    ];
    DateTime? nextDt;
    String nextName = 'Subuh';
    for (final p in list) {
      if (now.isBefore(p['dt'] as DateTime)) {
        nextDt = p['dt'] as DateTime;
        nextName = p['name'] as String;
        break;
      }
    }
    if (nextDt == null) {
      final tmr = now.add(const Duration(days: 1));
      final t = PrayerTimes(
          coords, DateComponents(tmr.year, tmr.month, tmr.day), params);
      nextDt = t.fajr;
      nextName = 'Subuh';
    }
    if (mounted)
      setState(() {
        _isLoading = false;
        _nextPrayerDt = nextDt;
        _nextPrayerName = nextName;
        _nextPrayerTime = DateFormat('HH:mm').format(nextDt!);
      });
    _updateCountdown();
    prayerInfo.value = (
      clock: _currentTime,
      location: _lokasiKota,
      prayer: _nextPrayerName,
      time: _nextPrayerTime,
      countdown: _countdownStr,
      schedule: _openPrayerSchedule
    );
  }

  void _updateCountdown() {
    if (_nextPrayerDt == null || _isLoading) return;
    final diff = _nextPrayerDt!.difference(DateTime.now());
    if (diff.isNegative || diff.inSeconds == 0) {
      _calcPrayer();
      return;
    }
    final h = diff.inHours.toString().padLeft(2, '0');
    final m = (diff.inMinutes % 60).toString().padLeft(2, '0');
    final s = (diff.inSeconds % 60).toString().padLeft(2, '0');
    final str = '- $h : $m : $s';
    _countdownStr = str;
  }

  void _showJadwalDialog(BuildContext ctx) {
    showModalBottomSheet<void>(
      context: ctx,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
          maxWidth: 560, maxHeight: MediaQuery.sizeOf(ctx).height * .92),
      builder: (_) => PrayerScheduleSheet(
          latitude: _lat, longitude: _lng, location: _lokasiKota),
    );
  }

  // ══════════════════════════════════════════════════════════
  // BUILD
  // ══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
        body: SafeArea(
            child: CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          sliver: SliverList.list(children: [
            Row(children: [
              Expanded(
                  child: Text('Markaz Arabiyah Tech',
                      style: Theme.of(context).textTheme.headlineSmall)),
              IconButton(
                tooltip: 'Panduan beranda',
                icon: const Icon(Icons.help_outline_rounded),
                onPressed: () =>
                    showFeatureGuideSheet(context, FeatureGuideId.home),
              ),
              ValueListenableBuilder<int>(
                valueListenable: SantriPush.unreadCount,
                builder: (_, unread, __) => IconButton(
                  tooltip: 'Notifikasi',
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    label: Text(unread > 99 ? '99+' : '$unread'),
                    child: const Icon(Icons.notifications_none_rounded),
                  ),
                  onPressed: _openPengumuman,
                ),
              ),
            ]),
            const SizedBox(height: 16),
            RepaintBoundary(child: WelcomePanel(name: _santriNama)),
            const SizedBox(height: 20),
            Text(_currentDate,
                style:
                    const TextStyle(color: MarkazColors.muted, fontSize: 13)),
            const SizedBox(height: 8),
            const RepaintBoundary(child: PrayerPanel()),
            TextButton.icon(
                onPressed: () => _showLocationDialog(context),
                icon: const Icon(Icons.location_on_outlined, size: 18),
                label: Text(_lokasiKota, textAlign: TextAlign.center)),
            _dailyPrayers(),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                  child: Text('Ibadah & layanan',
                      style: Theme.of(context).textTheme.titleLarge)),
              TextButton.icon(
                  onPressed: _openShortcutCustomizer,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Atur')),
            ]),
            const SizedBox(height: 8),
            RepaintBoundary(child: _buildGridMenu(context)),
            const SizedBox(height: 24),
            _buildSectionTitle('Artikel', context),
            const SizedBox(height: 12),
            RepaintBoundary(child: _buildArticleCarousel(context)),
            const SizedBox(height: 24),
            RepaintBoundary(child: _buildSocialSection(context)),
          ]),
        ),
      ],
    )));
  }

  Widget _dailyPrayers() {
    final now = DateTime.now();
    final cacheKey = '${now.year}-${now.month}-${now.day}|$_lat|$_lng';
    if (_cachedDailyKey != cacheKey) {
      final p = PrayerTimes.today(Coordinates(_lat, _lng),
          CalculationMethod.singapore.getParameters()..madhab = Madhab.shafi);
      final hm = DateFormat('HH:mm');
      _cachedDailyKey = cacheKey;
      _cachedDailyPrayers = [
        ('Subuh', hm.format(p.fajr)),
        ('Zuhur', hm.format(p.dhuhr)),
        ('Ashar', hm.format(p.asr)),
        ('Maghrib', hm.format(p.maghrib)),
        ('Isya', hm.format(p.isha)),
      ];
    }
    final times = _cachedDailyPrayers;
    return LayoutBuilder(builder: (c, box) {
      final n = MediaQuery.textScalerOf(c).scale(1) > 1.3 ? 3 : 5;
      return Wrap(spacing: 4, runSpacing: 8, children: [
        for (final t in times)
          SizedBox(
              width: (box.maxWidth - (n - 1) * 4) / n,
              child: Material(
                  color: t.$1 == _nextPrayerName
                      ? MarkazColors.tint
                      : MarkazColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                      onTap: _openPrayerSchedule,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Column(children: [
                            Text(t.$1,
                                style: const TextStyle(
                                    fontSize: 12, color: MarkazColors.muted)),
                            const SizedBox(height: 4),
                            Text(t.$2,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600))
                          ])))))
      ]);
    });
  }


  // ══════════════════════════════════════════════════════════
  // BUTIR 6 — PENDAFTARAN
  // ══════════════════════════════════════════════════════════
  /// Tile Pendaftaran: tamu memilih lembaga dulu (teks sama persis dengan
  /// PPDB) lalu dibuka di browser luar; sudah login jadi Daftar Ulang
  /// (alur portal yang sudah ada).
  Future<void> _openPendaftaran() async {
    final loggedIn = _santriMe != null || widget.santriLoggedIn;
    if (loggedIn) {
      if (!mounted) return;
      if (widget.onOpenFeature != null) {
        widget.onOpenFeature!('Daftar ulang');
      } else {
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    const SiakadPortalScreen(initialFeature: 'Daftar ulang')));
      }
      return;
    }
    final kategori = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (c) => ListView(shrinkWrap: true, children: [
        const ListTile(title: Text('Pilih Lembaga')),
        for (final (nama, desc, kode) in [
          (
            'Program Reguler',
            'Fokus intensif pembelajaran Bahasa Arab.',
            'REGULER'
          ),
          (
            'Program Turats',
            'Fokus pembelajaran kutubut turats (Fathul Qorib, Ibnu Aqil, dll).',
            'TUROTS'
          ),
          ('Program Hufadz', "Fokus tahfidz Al-Qur'an.", 'HUFADZ'),
        ])
          ListTile(
            title: Text(nama),
            subtitle: Text(desc),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(c, kode),
          ),
      ]),
    );
    if (kategori == null || !mounted) return;
    final uri = Uri.parse(
        'https://ppdb.markazarabiyah.site/pendaftaran?kategori=$kategori');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  // ══════════════════════════════════════════════════════════
  // BUTIR 7 — CAROUSEL ARTIKEL (5 terbaru, auto-slide 5 detik)
  // ══════════════════════════════════════════════════════════
  Future<void> _loadArtikelCarousel() async {
    // Carousel hanya butuh 10 terbaru (bukan 100): muatan jauh lebih
    // ringan sehingga muat sebelum batas waktu di koneksi lambat.
    final list = await ApiService.getArticles(perPage: 10);
    if (!mounted) return;
    _artikelPageNotifier.value = 0;
    setState(() {
      _artikelCarousel = (list ?? []).take(5).toList();
      _artikelGagal = list == null;
    });
    _mulaiTimerArtikel();
  }

  void _mulaiTimerArtikel() {
    _artikelTimer?.cancel();
    _artikelTimer = null;
    if (!_timersShouldRun || _artikelCarousel.length < 2) return;
    _artikelTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_timersShouldRun) return;
      final c = _artikelCtrl;
      if (c == null || !c.hasClients || _artikelCarousel.isEmpty) return;
      final next = (_artikelPageNotifier.value + 1) % _artikelCarousel.length;
      c.animateToPage(next,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut);
    });
  }

  Widget _buildArticleCarousel(BuildContext ctx) {
    if (_artikelGagal || _artikelCarousel.isEmpty) {
      return MarkazState(
          title: 'Artikel belum dapat dimuat',
          message: 'Periksa koneksi, lalu buka lagi halaman Beranda.',
          actionLabel: 'Coba lagi',
          onAction: _loadArtikelCarousel);
    }
    _artikelCtrl ??= PageController();
    final items = _artikelCarousel;
    return Column(children: [
      SizedBox(
        height: 200,
        child: PageView.builder(
          controller: _artikelCtrl,
          itemCount: items.length,
          onPageChanged: (i) {
            _artikelPageNotifier.value = i;
            _mulaiTimerArtikel();
          },
          itemBuilder: (context, index) {
            final a = items[index] as Map<String, dynamic>;
            final title = plainText(a['title']?['rendered'] ?? '');
            final img = articleImage(a);
            final rtl = isArabicText(title);
            return RepaintBoundary(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Material(
                  color: MarkazColors.ivory,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.hardEdge,
                  child: InkWell(
                    onTap: () => Navigator.push(
                        ctx,
                        MaterialPageRoute(
                            builder: (_) => ArticleDetailScreen(article: a))),
                    child: Stack(fit: StackFit.expand, children: [
                      if (img != null && img.isNotEmpty)
                        CachedNetworkImage(
                            imageUrl: img,
                            fit: BoxFit.cover,
                            memCacheWidth: 800,
                            errorWidget: (_, __, ___) =>
                                const SizedBox.shrink()),
                    Container(
                        decoration: const BoxDecoration(
                            gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                          Colors.transparent,
                          Colors.black54
                        ]))),
                    Positioned(
                        left: 12,
                        right: 12,
                        bottom: 12,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Directionality(
                                  textDirection: rtl
                                      ? TextDirection.rtl
                                      : TextDirection.ltr,
                                  child: Text(title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700))),
                              const SizedBox(height: 4),
                              Text(articleDate(a),
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 12)),
                            ])),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 10),
      ValueListenableBuilder<int>(
        valueListenable: _artikelPageNotifier,
        builder: (_, activePage, __) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < items.length; i++)
              Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == activePage
                          ? MarkazColors.gold
                          : MarkazColors.line)),
          ],
        ),
      ),
    ]);
  }

  // ══════════════════════════════════════════════════════════
  // PENGUMUMAN (via ikon lonceng di header Beranda)
  // ══════════════════════════════════════════════════════════
  /// Lonceng Beranda: login → inbox Pengumuman di portal; tamu → daftar
  /// pengumuman global (endpoint publik, tanpa login).
  void _openPengumuman() {
    final loggedIn = _santriMe != null || widget.santriLoggedIn;
    if (loggedIn) {
      if (widget.onOpenFeature != null) {
        widget.onOpenFeature!('Pengumuman');
      } else {
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    const SiakadPortalScreen(initialFeature: 'Pengumuman')));
      }
    } else {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => const PublicPengumumanScreen()));
    }
  }

  Widget _buildGridMenu(BuildContext ctx) {
    void page(Widget page) =>
        Navigator.push(ctx, MaterialPageRoute(builder: (_) => page));
    void openSiakad(String title) {
      if (widget.onOpenFeature != null) {
        widget.onOpenFeature!(title);
      } else {
        page(SiakadPortalScreen(initialFeature: title));
      }
    }

    // 4 menu utama tetap di posisi teratas; sisanya dapat dikustomisasi
    // (isi dan urutannya) oleh pengguna melalui pintasan SIAKAD & layanan.
    final loggedIn = _santriMe != null || widget.santriLoggedIn;
    final fixedTopItems = <(String, IconData, VoidCallback)>[
      (
        loggedIn ? 'Daftar Ulang' : 'Pendaftaran',
        Icons.app_registration_rounded,
        _openPendaftaran
      ),
      (
        'Artikel',
        Icons.article_rounded,
        () => page(const ArticleListScreen())
      ),
      ('Jadwal Salat', Icons.schedule_rounded, _openPrayerSchedule),
      ('Kiblat', Icons.explore_rounded, () => page(const KiblatScreen())),
    ];

    final customItems =
        HomeShortcutService.resolveActiveItems(_customShortcutIds, _santriMe);
    final items = <(String, IconData, VoidCallback)>[
      ...fixedTopItems,
      for (final item in customItems)
        (
          HomeShortcutService.resolveLabel(item, _santriMe),
          item.icon,
          () {
            switch (item.id) {
              case 'tafsir':
                page(const TafsirScreen());
                break;
              case 'denah_sakan':
                page(const DenahSakanScreen());
                break;
              case 'pengumuman':
                _openPengumuman();
                break;
              case 'hasil_tes':
                (widget.onOpenResults ??
                        () => page(const SiakadPortalScreen(
                            initialFeature: 'Hasil Tes')))
                    .call();
                break;
              default:
                if (item.siakadTitle != null) {
                  openSiakad(item.siakadTitle!);
                }
            }
          },
        ),
    ];
    return FeatureGrid(children: [
      for (final item in items)
        FeatureCard(label: item.$1, icon: item.$2, onTap: item.$3)
    ]);
  }

  Widget _buildSectionTitle(String title, BuildContext ctx) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Row(children: [
          Container(
              width: 4,
              height: 20,
              decoration: BoxDecoration(
                  color: kGold, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Text(title,
              style: const TextStyle(
                  color: kTextPri, fontSize: 18, fontWeight: FontWeight.bold)),
        ]),
        GestureDetector(
            onTap: () {
              Navigator.push(
                  ctx,
                  MaterialPageRoute(
                      builder: (_) => const ArticleListScreen()));
            },
            child: const Icon(Icons.chevron_right, color: kTextSec)),
      ]),
    );
  }


  // ──────────────────────────────────────────────────────────
  // IKUTI KAMI (logo sosmed)
  // ──────────────────────────────────────────────────────────
  Widget _buildSocialSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                    color: kGold, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 8),
            const Text('Ikuti Kami',
                style: TextStyle(
                    color: kTextPri,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
          ]),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _socialButton('Instagram', 'assets/icons/instagram.svg',
                'https://www.instagram.com/ofc_markazarabiyah/'),
            _socialButton('TikTok', 'assets/icons/tiktok.svg',
                'https://www.tiktok.com/@markazarabiyah/'),
            _socialButton(
                'Website', null, 'https://www.markazarabiyah.com/'),
          ],
        ),
      ],
    );
  }

  Widget _socialButton(String label, String? svgAsset, String url) {
    final graphic = svgAsset != null
        ? SvgPicture.asset(svgAsset,
            width: 26,
            height: 26,
            colorFilter: const ColorFilter.mode(
                MarkazColors.ink, BlendMode.srcIn))
        : const Icon(Icons.language, size: 26, color: MarkazColors.ink);
    return Column(children: [
      Material(
        color: MarkazColors.tint,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _openSocial(url),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: graphic,
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(label,
          style: const TextStyle(fontSize: 12, color: MarkazColors.muted)),
    ]);
  }

  Future<void> _openSocial(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

class LocationSearchDialog extends StatefulWidget {
  final VoidCallback onUseGps;
  const LocationSearchDialog({super.key, required this.onUseGps});
  @override
  State<LocationSearchDialog> createState() => _LocationSearchDialogState();
}

class _LocationSearchDialogState extends State<LocationSearchDialog> {
  final _ctrl = TextEditingController();
  List<dynamic> _results = [];
  bool _loading = false;
  Timer? _debounce;
  String? _searchError;
  bool _searched = false;
  int _request = 0;

  void _onChange(String q) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    if (q.trim().length < 3) {
      _request++;
      setState(() {
        _results = [];
        _loading = false;
        _searched = false;
        _searchError = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 800), () => _search(q));
  }

  Future<void> _search(String q) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _searchError = null;
    });
    try {
      final res = await http.get(
          Uri.https('nominatim.openstreetmap.org', '/search', {
            'q': q,
            'format': 'json',
            'addressdetails': '1',
            'countrycodes': 'id',
            'limit': '6',
          }),
          headers: {
            'User-Agent': 'MarkazArabiyah/1.0'
          }).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw const FormatException();
      final results = jsonDecode(res.body) as List;
      if (mounted && request == _request) setState(() => _results = results);
    } catch (_) {
      if (mounted && request == _request)
        setState(() {
          _searchError =
              'Wilayah belum dapat dicari. Periksa koneksi lalu coba lagi.';
          _results = [];
        });
    } finally {
      if (mounted && request == _request)
        setState(() {
          _loading = false;
          _searched = true;
        });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      backgroundColor: kBgCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Cari Wilayah Anda',
          style: TextStyle(color: MarkazColors.ink)),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _ctrl,
            onChanged: _onChange,
            style: const TextStyle(color: MarkazColors.ink),
            decoration: InputDecoration(
              hintText: 'Misal: Bangsri, Sleman...',
              hintStyle: const TextStyle(color: MarkazColors.muted),
              filled: true,
              fillColor: kBgCard2,
              prefixIcon: const Icon(Icons.search, color: MarkazColors.muted),
              suffixIcon: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(MarkazColors.ink)))
                  : null,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 16),
          if (_searchError != null)
            Text(_searchError!,
                style: const TextStyle(color: MarkazColors.danger)),
          if (_searched &&
              _results.isEmpty &&
              _searchError == null &&
              !_loading)
            const Text(
                'Wilayah tidak ditemukan. Coba nama kota atau kecamatan.'),
          if (_results.isNotEmpty)
            ListView.separated(
              physics: const NeverScrollableScrollPhysics(),
              shrinkWrap: true,
              itemCount: _results.length,
              separatorBuilder: (_, __) =>
                  const Divider(color: MarkazColors.line, height: 1),
              itemBuilder: (_, i) {
                final item = _results[i];
                final addr = item['address'] ?? {};

                final v =
                    addr['village'] ?? addr['suburb'] ?? addr['neighbourhood'];
                final d =
                    addr['city_district'] ?? addr['district'] ?? addr['county'];
                final c = addr['city'] ??
                    addr['town'] ??
                    addr['municipality'] ??
                    addr['state_district'];

                final titleParts = [v, d]
                    .where((e) => e != null && e.toString().trim().isNotEmpty)
                    .toSet()
                    .toList();
                final titleStr = titleParts.isNotEmpty
                    ? titleParts.join(', ')
                    : (item['name'] ?? 'Wilayah');

                final subParts = [c, addr['state']]
                    .where((e) => e != null && e.toString().trim().isNotEmpty)
                    .toSet()
                    .toList();
                final subStr =
                    subParts.isNotEmpty ? subParts.join(', ') : 'Indonesia';

                return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(titleStr,
                        style: const TextStyle(
                            color: MarkazColors.ink,
                            fontWeight: FontWeight.bold)),
                    subtitle: Text(subStr,
                        style: const TextStyle(
                            color: MarkazColors.muted, fontSize: 12)),
                    onTap: () => Navigator.pop(context, item));
              },
            ),
          if (_results.isEmpty && !_loading)
            SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.gps_fixed, color: Colors.black),
                  label: const Text('Gunakan GPS Saat Ini',
                      style: TextStyle(
                          color: Colors.black, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: kGold,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onUseGps();
                  },
                )),
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal', style: TextStyle(color: Colors.grey)),
        ),
      ],
    );
  }
}
