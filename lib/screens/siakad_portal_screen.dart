import 'dart:async';

import '../widgets/feature_guide_sheet.dart';
import '../widgets/markaz_components.dart';
import '../theme/markaz_theme.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/feature_guide_service.dart';
import '../services/push_service.dart';
import '../siakad/api.dart';
import '../siakad/catalog.dart';
import '../siakad/features.dart';

class SiakadPortalScreen extends StatefulWidget {
  const SiakadPortalScreen(
      {super.key,
      this.isActive = true,
      this.onExit,
      this.onAuth,
      this.onMeChanged,
      this.resultRequest = 0,
      this.featureRequest = 0,
      this.logoutSignal = 0,
      this.requestedFeature,
      this.initialFeature,
      this.api});
  final bool isActive;
  final VoidCallback? onExit;
  final ValueChanged<bool>? onAuth;
  final void Function(Json? me, SantriApi api)? onMeChanged;
  final int resultRequest;
  final int featureRequest;
  final int logoutSignal;
  final String? requestedFeature;
  final String? initialFeature;
  final SantriApi? api;
  @override
  State<SiakadPortalScreen> createState() => _Portal();
}

class _Portal extends State<SiakadPortalScreen> {
  late final api = widget.api ?? SantriApi();
  late final push = SantriPush(api);
  final nis = TextEditingController();
  Json? me;
  String? error, detail, pendingFeature;
  bool busy = true, pending = false;
  int tab = 1;
  @override
  void initState() {
    super.initState();
    pendingFeature = widget.requestedFeature ?? widget.initialFeature;
    pending = widget.resultRequest > 0 || pendingFeature != null;
    api.onExpired = expired;
    push.pendingLink.addListener(_onPendingLink);
    restore();
  }

  /// Ketukan notifikasi: buka tautan eksternal, atau buka inbox
  /// Pengumuman (dan satu pengumumannya bila ada id).
  void _onPendingLink() {
    final link = push.pendingLink.value;
    if (link == null || link.isEmpty) return;
    push.pendingLink.value = null;
    if (link.externalUrl != null) {
      unawaited(launchUrl(Uri.parse(link.externalUrl!),
          mode: LaunchMode.externalApplication));
      return;
    }
    if (!mounted) return;
    SantriPush.openPengumumanId = link.pengumumanId;
    open(features.firstWhere((f) => f.title == 'Pengumuman'));
  }

  void expired() {
    if (!mounted) return;
    SantriPush.unreadCount.value = 0;
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() {
      me = null;
      detail = null;
      tab = 1;
      error = 'Sesi berakhir. Masuk kembali.';
    });
    widget.onMeChanged?.call(null, api);
    widget.onAuth?.call(false);
  }

  Future<void> restore() async {
    try {
      if (await api.restore()) await identity();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Feature? _findFeature(String target) {
    final normalized = target == 'Ujian' ? 'Ujian Usbu\'i' : target;
    for (final f in features) {
      if (f.title == normalized) return f;
    }
    return null;
  }

  Future<void> identity() async {
    final data = obj(await api.call('/api/santri/me'));
    if (data['santri'] == null) {
      throw const PortalError('Profil tidak dapat dibaca.');
    }
    if (!mounted) return;
    setState(() {
      me = data;
      error = null;
      if (pending) {
        final target = pendingFeature ?? 'Hasil Tes';
        final match = _findFeature(target);
        detail = match?.title ?? 'Hasil Tes';
        tab = match?.tab ?? 1;
        pending = false;
        pendingFeature = null;
      }
    });
    widget.onMeChanged?.call(data, api);
    widget.onAuth?.call(true);
    // Push FCM: daftarkan perangkat + muat badge belum-dibaca.
    unawaited(push.registerAfterLogin());
    unawaited(push.refreshUnread());
  }

  Future<void> login() async {
    if (busy || nis.text.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (api.session == null) {
        await api.call('/api/santri/auth/login',
            method: 'POST', body: {'nis': nis.text.trim()});
      }
      await identity();
      nis.clear();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void didUpdateWidget(covariant SiakadPortalScreen old) {
    super.didUpdateWidget(old);
    if (widget.logoutSignal != old.logoutSignal && me != null) {
      unawaited(() async {
        try {
          await push.unregisterBeforeLogout();
          await api.logout();
        } finally {
          if (mounted) {
            expired();
            setState(() => error = null);
          }
        }
      }());
      return;
    }
    if (widget.resultRequest != old.resultRequest) {
      if (me == null) {
        pendingFeature = 'Hasil Tes';
        pending = true;
      } else {
        tab = 1;
        detail = 'Hasil Tes';
      }
    } else if (widget.featureRequest != old.featureRequest &&
        widget.requestedFeature != null) {
      final target = widget.requestedFeature!;
      if (me == null) {
        pendingFeature = target;
        pending = true;
      } else {
        final match = _findFeature(target);
        if (match != null) {
          open(match);
        }
      }
    } else if (widget.isActive && !old.isActive) {
      if (me != null) {
        detail = null;
        identity().catchError((Object e) {
          if (mounted) setState(() => error = e.toString());
        });
      } else {
        restore();
      }
    }
  }

  @override
  void dispose() {
    api.onExpired = null;
    push.pendingLink.removeListener(_onPendingLink);
    if (widget.api == null) api.dispose();
    nis.dispose();
    super.dispose();
  }

  void exit() {
    if (widget.onExit != null) {
      widget.onExit!();
    } else {
      Navigator.pop(context);
    }
  }

  void back() {
    if (detail != null) {
      setState(() => detail = null);
    } else {
      exit();
    }
  }

  void open(Feature f) => setState(() {
        detail = f.title;
        tab = f.tab;
      });
  List<Feature> get allowed => features.where((f) {
        final r = obj(me?['menu']);
        if (f.title == 'QR Saya' && obj(me?['santri'])['isAktif'] != true)
          return false;
        return f.role == null ||
            (f.role == 'pelapor'
                ? (r['isJasus'] == true || r['isLajnah'] == true)
                : r[f.role] == true);
      }).toList();
  Widget cards(List<Feature> items) => FeatureGrid(children: [
        for (final f in items)
          FeatureCard(
              // Website: santri Turats melihat "Pemilihan OSIM".
              // Nama internal tetap 'Pemilihan' agar FeaturePage tak berubah.
              label: f.title == 'Pemilihan' &&
                      obj(me?['menu'])['isTurats'] == true
                  ? 'Pemilihan OSIM'
                  : f.title,
              icon: f.icon,
              onTap: () => open(f)),
      ]);
  @override
  Widget build(BuildContext context) {
    if (!widget.isActive) return const SizedBox.shrink();
    final user = obj(me?['santri']);
    final history = rows(me?['riwayat']);
    final signed = me != null;
    final hasReturnConfirm = history.any((h) => rows(h['perizinan']).any((p) =>
        p['statusIzin'] == 'AKTIF' &&
        ['KELUAR_PARE', 'BERHARI_HARI'].contains(p['tipeIzin']) &&
        p['selfieAt'] == null));
    final activeExams = rows(me?['ujianAktif']);
    return PopScope(
        canPop: !widget.isActive || (widget.onExit == null && detail == null),
        onPopInvokedWithResult: (did, _) {
          if (!did && widget.isActive) back();
        },
        child: Scaffold(
            appBar: AppBar(
                automaticallyImplyLeading: false,
                leading: detail != null || (!signed && widget.onExit == null)
                    ? IconButton(
                        icon: const Icon(Icons.arrow_back), onPressed: back)
                    : null,
                title: Text(detail ?? 'SIAKAD',
                    maxLines: 2, style: const TextStyle(fontSize: 17)),
                actions: [
                  if (detail == 'Ujian Usbu\'i' || detail == 'Ujian')
                    IconButton(
                      tooltip: 'Panduan Ujian Usbu\'i',
                      onPressed: () => showFeatureGuideSheet(
                          context, FeatureGuideId.ujianUsbui),
                      icon: const Icon(Icons.help_outline_rounded),
                    ),
                  if (signed)
                    ValueListenableBuilder<int>(
                        valueListenable: SantriPush.unreadCount,
                        builder: (_, count, __) => IconButton(
                            tooltip: 'Pengumuman',
                            onPressed: () => open(features.firstWhere(
                                (f) => f.title == 'Pengumuman')),
                            icon: Badge.count(
                                count: count.clamp(0, 99),
                                isLabelVisible: count > 0,
                                child: const Icon(
                                    Icons.notifications_outlined)))),
                ]),
            body: SafeArea(
                child: !signed
                    ? ListView(padding: const EdgeInsets.all(24), children: [
                        const Align(
                            alignment: Alignment.centerLeft,
                            child: MarkazMascot(size: 120)),
                        const SizedBox(height: 20),
                        Text('Masuk sebagai santri',
                            style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 12),
                        const Text(
                            'Gunakan Nomor Induk Santri yang sama dengan akun website.'),
                        const SizedBox(height: 32),
                        TextField(
                            controller: nis,
                            enabled: !busy,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            decoration: const InputDecoration(
                                labelText: 'Nomor Induk Santri',
                                prefixIcon: Icon(Icons.badge_outlined)),
                            onSubmitted: (_) => login()),
                        if (error != null)
                          Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(error!,
                                  style: const TextStyle(
                                      color: MarkazColors.danger))),
                        const SizedBox(height: 16),
                        FilledButton(
                            onPressed: busy
                                ? null
                                : api.session != null
                                    ? restore
                                    : login,
                            child: Text(busy
                                ? 'Memeriksa sesi…'
                                : api.session != null
                                    ? 'Muat ulang profil'
                                    : 'Masuk'))
                      ])
                    : detail != null
                        ? FeaturePage(
                            key: ValueKey('${user['id']}:$detail'),
                            name: detail!,
                            me: me!,
                            api: api,
                            onChanged: identity)
                        : ListView(
                            padding: const EdgeInsets.all(18),
                            children: [
                                if (error != null)
                                  Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      child: Text(error!,
                                          style: const TextStyle(
                                              color: MarkazColors.danger))),
                                Card(
                                    color: MarkazColors.tint,
                                    child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(val(user['nama']),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium
                                                      ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w700)),
                                              if (history.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                    "${val(history.first['kelasNama'])} · ${val(history.first['programNama'])}",
                                                    style: const TextStyle(
                                                        color:
                                                            MarkazColors.muted,
                                                        fontSize: 13)),
                                              ],
                                            ]))),
                                if (hasReturnConfirm ||
                                    activeExams.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  if (hasReturnConfirm)
                                    Card(
                                        child: ListTile(
                                            leading: const Icon(
                                                Icons.camera_alt_outlined),
                                            title: const Text(
                                                'Konfirmasi kembali'),
                                            subtitle: const Text(
                                                'Lihat tasrih aktif'),
                                            trailing: const Icon(
                                                Icons.chevron_right),
                                            onTap: () => open(
                                                features.firstWhere((f) =>
                                                    f.title == 'Perizinan')))),
                                  for (final u in activeExams.take(2))
                                    Card(
                                        child: ListTile(
                                            leading:
                                                const Icon(Icons.quiz_outlined),
                                            title: Text(val(u['nama'])),
                                            subtitle: const Text(
                                                'Ujian Usbu\'i sedang aktif'),
                                            trailing: const Icon(
                                                Icons.chevron_right),
                                            onTap: () => open(
                                                features.firstWhere((f) =>
                                                    f.title ==
                                                    'Ujian Usbu\'i')))),
                                ],
                                const SizedBox(height: 12),
                                SegmentedButton<int>(
                                  segments: const [
                                    ButtonSegment(
                                        value: 1,
                                        icon: Icon(Icons.menu_book_rounded,
                                            size: 18),
                                        label: Text('Akademik')),
                                    ButtonSegment(
                                        value: 2,
                                        icon: Icon(Icons.assignment_rounded,
                                            size: 18),
                                        label: Text('Layanan')),
                                  ],
                                  selected: {tab == 2 ? 2 : 1},
                                  onSelectionChanged: (s) =>
                                      setState(() => tab = s.first),
                                ),
                                const SizedBox(height: 16),
                                cards(allowed
                                    .where((f) => f.tab == (tab == 2 ? 2 : 1))
                                    .toList())
                              ]))));
  }
}
