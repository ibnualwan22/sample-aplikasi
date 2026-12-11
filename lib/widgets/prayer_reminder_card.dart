import 'package:flutter/material.dart';

import '../services/adzan_audio_service.dart';
import '../services/prayer_notification_service.dart';
import '../theme/markaz_theme.dart';

/// Kartu pengaturan pengingat 10 menit sebelum salat & audio adzan
/// khusus untuk salat 5 waktu (Subuh, Zuhur, Ashar, Maghrib, Isya).
class PrayerReminderCard extends StatefulWidget {
  const PrayerReminderCard({super.key, this.compact = false});

  final bool compact;

  @override
  State<PrayerReminderCard> createState() => _PrayerReminderCardState();
}

class _PrayerReminderCardState extends State<PrayerReminderCard>
    with WidgetsBindingObserver {
  final _prayerSvc = PrayerNotificationService.instance;
  final _audioSvc = AdzanAudioService.instance;

  bool _notifAllowed = true;
  bool _exactAllowed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _prayerSvc.addListener(_onChanged);
    _audioSvc.addListener(_onChanged);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _prayerSvc.removeListener(_onChanged);
    _audioSvc.removeListener(_onChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPermissions();
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    await _prayerSvc.loadSettings();
    await _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    final notif = await _prayerSvc.areNotificationsEnabled();
    final exact = await _prayerSvc.canScheduleExactAlarms();
    if (!mounted) return;
    setState(() {
      _notifAllowed = notif;
      _exactAllowed = exact;
    });
  }

  @override
  Widget build(BuildContext context) {
    final anyEnabled =
        _prayerSvc.preReminderEnabled || _prayerSvc.adzanEnabled;
    final needsNotifPerm = anyEnabled && !_notifAllowed;
    final needsExactPerm = anyEnabled && _notifAllowed && !_exactAllowed;

    return Material(
      color: MarkazColors.ivory,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: MarkazColors.line),
      ),
      child: Padding(
        padding: EdgeInsets.all(widget.compact ? 14 : 16),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: MarkazColors.gold,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  size: 20,
                  color: MarkazColors.ink,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pengingat & Audio Adzan',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Text(
                      'Hanya untuk salat 5 waktu (Subuh, Zuhur, Ashar, Maghrib, Isya)',
                      style: TextStyle(
                        fontSize: 12,
                        color: MarkazColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: MarkazColors.line),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Pengingat 10 menit sebelum salat',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Notifikasi persiapan sebelum masuk waktu salat',
              style: TextStyle(fontSize: 12, color: MarkazColors.muted),
            ),
            value: _prayerSvc.preReminderEnabled,
            onChanged: (value) async {
              await _prayerSvc.setPreReminderEnabled(value);
              await _refreshPermissions();
            },
          ),
          const Divider(height: 1, color: MarkazColors.line),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Audio adzan saat waktu salat',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Notifikasi beserta suara adzan saat waktu adzan tiba',
              style: TextStyle(fontSize: 12, color: MarkazColors.muted),
            ),
            value: _prayerSvc.adzanEnabled,
            onChanged: (value) async {
              await _prayerSvc.setAdzanEnabled(value);
              await _refreshPermissions();
            },
          ),
          if (needsNotifPerm || needsExactPerm) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: MarkazColors.tint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: MarkazColors.gold),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded,
                      size: 18, color: MarkazColors.ink),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      needsNotifPerm
                          ? 'Izin notifikasi belum aktif agar pengingat bisa muncul.'
                          : 'Aktifkan izin alarm tepat waktu agar adzan berbunyi tepat saat waktunya.',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () async {
                      if (needsNotifPerm) {
                        await _prayerSvc.requestNotificationPermission();
                      } else {
                        await _prayerSvc.requestExactAlarmPermission();
                      }
                      await _refreshPermissions();
                    },
                    child: Text(needsNotifPerm ? 'Aktifkan' : 'Izinkan'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _audioSvc.isLoading ? null : _audioSvc.toggle,
              icon: Icon(
                _audioSvc.isPlaying
                    ? Icons.stop_rounded
                    : Icons.volume_up_rounded,
              ),
              label: Text(
                _audioSvc.isLoading
                    ? 'Memuat audio adzan...'
                    : _audioSvc.isPlaying
                        ? 'Hentikan Audio Adzan'
                        : 'Uji Audio Adzan',
              ),
            ),
          ),
          if (_audioSvc.error != null) ...[
            const SizedBox(height: 6),
            Text(
              _audioSvc.error!,
              style: const TextStyle(fontSize: 12, color: MarkazColors.danger),
            ),
          ],
        ],
      ),
    ),
    );
  }
}

/// Tampilkan lembar pengaturan pengingat waktu salat & audio adzan.
Future<void> showPrayerReminderSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pengingat Salat & Adzan',
                    style: Theme.of(ctx).textTheme.headlineSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const PrayerReminderCard(),
          ],
        ),
      ),
    ),
  );
}
