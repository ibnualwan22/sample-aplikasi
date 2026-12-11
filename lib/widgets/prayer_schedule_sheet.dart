import 'dart:async';
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/feature_guide_service.dart';
import '../services/prayer_notification_service.dart';
import '../theme/markaz_theme.dart';
import 'feature_guide_sheet.dart';
import 'prayer_reminder_card.dart';

typedef _PrayerRowEntry = ({
  String label,
  DateTime time,
  IconData icon,
  WajibPrayer? wajib,
});

class PrayerScheduleSheet extends StatefulWidget {
  const PrayerScheduleSheet(
      {super.key,
      required this.latitude,
      required this.longitude,
      required this.location,
      this.now});
  final double latitude, longitude;
  final String location;
  final DateTime Function()? now;

  @override
  State<PrayerScheduleSheet> createState() => _PrayerScheduleSheetState();
}

class _PrayerScheduleSheetState extends State<PrayerScheduleSheet>
    with WidgetsBindingObserver {
  final _prayerSvc = PrayerNotificationService.instance;
  DateTime get now => widget.now?.call() ?? DateTime.now();
  late DateTime selected;
  Timer? ticker;
  bool followToday = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _prayerSvc.addListener(_onServiceChanged);
    unawaited(_prayerSvc.loadSettings());
    selected = DateUtils.dateOnly(now);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(showFeatureGuideOnceIfNeeded(
            context, FeatureGuideId.prayerSchedule));
      }
    });
    ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() {
          if (followToday) selected = DateUtils.dateOnly(now);
        });
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _prayerSvc.removeListener(_onServiceChanged);
    ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
    }
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  PrayerTimes times(DateTime date) => PrayerTimes(
      Coordinates(widget.latitude, widget.longitude),
      DateComponents(date.year, date.month, date.day),
      CalculationMethod.singapore.getParameters()..madhab = Madhab.shafi);

  List<_PrayerRowEntry> allPrayerEntries(PrayerTimes p) => [
        (
          label: 'Imsak',
          time: p.fajr.subtract(const Duration(minutes: 10)),
          icon: Icons.brightness_2_outlined,
          wajib: null,
        ),
        (
          label: 'Subuh',
          time: p.fajr,
          icon: Icons.wb_twilight_rounded,
          wajib: WajibPrayer.fajr,
        ),
        (
          label: 'Terbit',
          time: p.sunrise,
          icon: Icons.wb_sunny_outlined,
          wajib: null,
        ),
        (
          label: 'Dhuha',
          time: p.sunrise.add(const Duration(minutes: 20)),
          icon: Icons.light_mode_outlined,
          wajib: null,
        ),
        (
          label: 'Zuhur',
          time: p.dhuhr,
          icon: Icons.light_mode_rounded,
          wajib: WajibPrayer.dhuhr,
        ),
        (
          label: 'Ashar',
          time: p.asr,
          icon: Icons.wb_sunny_outlined,
          wajib: WajibPrayer.asr,
        ),
        (
          label: 'Maghrib',
          time: p.maghrib,
          icon: Icons.wb_twilight_rounded,
          wajib: WajibPrayer.maghrib,
        ),
        (
          label: 'Isya',
          time: p.isha,
          icon: Icons.nights_stay_rounded,
          wajib: WajibPrayer.isha,
        ),
      ];

  void changeDate(DateTime value) => setState(() {
        selected = DateUtils.dateOnly(value);
        followToday = DateUtils.isSameDay(selected, now);
      });

  Future<void> pickDate() async {
    final value = await showDatePicker(
        context: context,
        initialDate: selected,
        firstDate: DateTime(now.year - 1),
        lastDate: DateTime(now.year + 2, 12, 31),
        helpText: 'Pilih tanggal jadwal salat');
    if (value != null && mounted) changeDate(value);
  }

  Future<void> _openPrayerAlertSheet(
    BuildContext context,
    _PrayerRowEntry entry,
  ) async {
    final wajib = entry.wajib;
    if (wajib == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Pengingat dan audio adzan hanya untuk salat 5 waktu.'),
        ),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (_) => _PerPrayerAlertSheet(
        prayer: wajib,
        timeText: DateFormat('HH:mm').format(entry.time),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = now;
    final isToday = DateUtils.isSameDay(current, selected);
    final p = times(selected);
    final entries = allPrayerEntries(p);
    final wajibEntries = entries.where((e) => e.wajib != null).toList();
    final upcoming = isToday
        ? wajibEntries.where((e) => e.time.isAfter(current)).firstOrNull
        : null;
    final next = upcoming ??
        (isToday
            ? allPrayerEntries(times(
                    DateTime(current.year, current.month, current.day + 1)))
                .firstWhere((e) => e.wajib != null)
            : null);
    final minutes = next == null ? 0 : next.time.difference(current).inMinutes;
    final countdown = minutes < 1
        ? 'Kurang dari 1 menit lagi'
        : minutes < 60
            ? '$minutes menit lagi'
            : '${minutes ~/ 60} jam ${minutes % 60} menit lagi';
    return SafeArea(
        top: false,
        child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Row(children: [
                const _PrayerBadge(icon: Icons.schedule_rounded),
                const SizedBox(width: 12),
                Expanded(
                    child: Text('Jadwal Salat',
                        style: Theme.of(context).textTheme.headlineSmall)),
                IconButton(
                    tooltip: 'Panduan jadwal salat',
                    onPressed: () => showFeatureGuideSheet(
                        context, FeatureGuideId.prayerSchedule),
                    icon: const Icon(Icons.help_outline_rounded)),
                IconButton(
                    tooltip: 'Tutup jadwal',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded)),
              ]),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.location_on_outlined,
                    size: 18, color: MarkazColors.muted),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(widget.location,
                        style: Theme.of(context).textTheme.bodySmall)),
              ]),
              const SizedBox(height: 20),
              if (next != null)
                Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                        color: MarkazColors.tint,
                        borderRadius: BorderRadius.circular(16),
                        border: const Border(
                            left: BorderSide(
                                color: MarkazColors.gold, width: 4))),
                    child: LayoutBuilder(builder: (c, box) {
                      final copy = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('SALAT BERIKUTNYA',
                                style: TextStyle(
                                    fontSize: 11,
                                    letterSpacing: 1,
                                    color: MarkazColors.muted)),
                            const SizedBox(height: 6),
                            Text(
                                '${next.label}${upcoming == null ? ' · besok' : ''}',
                                style: Theme.of(c).textTheme.titleLarge),
                            const SizedBox(height: 4),
                            Text(countdown,
                                style: Theme.of(c).textTheme.bodySmall),
                          ]);
                      final clock = Text(DateFormat('HH:mm').format(next.time),
                          style: Theme.of(c).textTheme.headlineLarge);
                      return box.maxWidth /
                                  MediaQuery.textScalerOf(c).scale(1) <
                              240
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  copy,
                                  const SizedBox(height: 8),
                                  clock
                                ])
                          : Row(children: [
                              Expanded(child: copy),
                              const SizedBox(width: 12),
                              clock
                            ]);
                    })),
              const SizedBox(height: 16),
              DecoratedBox(
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: MarkazColors.line)),
                  child: Row(children: [
                    IconButton(
                        tooltip: 'Hari sebelumnya',
                        onPressed: selected.isAfter(DateTime(current.year - 1))
                            ? () => changeDate(DateTime(selected.year,
                                selected.month, selected.day - 1))
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded)),
                    Expanded(
                        child: TextButton(
                            onPressed: pickDate,
                            child: Column(children: [
                              Text(DateFormat('EEEE', 'id_ID').format(selected),
                                  style: const TextStyle(
                                      fontSize: 12, color: MarkazColors.muted)),
                              const SizedBox(height: 2),
                              Text(
                                  DateFormat('d MMM yyyy', 'id_ID')
                                      .format(selected),
                                  textAlign: TextAlign.center),
                            ]))),
                    IconButton(
                        tooltip: 'Hari berikutnya',
                        onPressed: selected
                                .isBefore(DateTime(current.year + 2, 12, 31))
                            ? () => changeDate(DateTime(selected.year,
                                selected.month, selected.day + 1))
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded)),
                  ])),
              Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                      onPressed: isToday ? null : () => changeDate(current),
                      icon: const Icon(Icons.today_outlined, size: 18),
                      label:
                          Text(isToday ? 'Hari ini' : 'Kembali ke hari ini'))),
              const SizedBox(height: 4),
              Text('Waktu salat',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                'Ketuk ikon notifikasi untuk mengatur pengingat & izin.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              for (final entry in entries)
                _timeRow(
                  context,
                  entry,
                  active: upcoming?.label == entry.label,
                ),
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                      'Imsak: 10 menit sebelum Subuh · Dhuha: ±20 menit setelah terbit. Pengingat & adzan hanya untuk 5 waktu.',
                      style:
                          TextStyle(fontSize: 12, color: MarkazColors.muted))),
              const SizedBox(height: 8),
              const PrayerReminderCard(compact: true),
              const SizedBox(height: 12),
              const Text('Waktu mengikuti zona waktu perangkat.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: MarkazColors.muted)),
            ]));
  }

  Widget _timeRow(
    BuildContext context,
    _PrayerRowEntry entry, {
    bool active = false,
  }) {
    final wajib = entry.wajib;
    final isWajib = wajib != null;
    final alertOn = isWajib && _prayerSvc.isPrayerAlertActive(wajib);
    final isPast = DateUtils.isSameDay(selected, now) &&
        !active &&
        entry.time.isBefore(now);
    final textColor =
        isWajib && !isPast ? MarkazColors.ink : MarkazColors.muted;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: active ? MarkazColors.gold : MarkazColors.ivory,
        borderRadius: BorderRadius.circular(12),
        border: active
            ? Border.all(color: MarkazColors.ink.withValues(alpha: 0.2))
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: active
                  ? MarkazColors.surface.withValues(alpha: 0.65)
                  : MarkazColors.surface,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(entry.icon, size: 19, color: textColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isWajib ? FontWeight.w600 : FontWeight.w500,
                    color: textColor,
                  ),
                ),
                if (active)
                  const Text(
                    'Berikutnya',
                    style: TextStyle(fontSize: 11, color: MarkazColors.ink),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            DateFormat('HH:mm').format(entry.time),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
          IconButton(
            tooltip: isWajib
                ? 'Atur notifikasi ${entry.label}'
                : 'Pengingat khusus 5 waktu (${entry.label})',
            onPressed: () => _openPrayerAlertSheet(context, entry),
            icon: Icon(
              isWajib
                  ? (alertOn
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_outlined)
                  : Icons.notifications_off_outlined,
              size: 20,
              color: isWajib
                  ? (alertOn ? MarkazColors.success : MarkazColors.muted)
                  : MarkazColors.muted.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }
}

class _PerPrayerAlertSheet extends StatefulWidget {
  const _PerPrayerAlertSheet({
    required this.prayer,
    required this.timeText,
  });

  final WajibPrayer prayer;
  final String timeText;

  @override
  State<_PerPrayerAlertSheet> createState() => _PerPrayerAlertSheetState();
}

class _PerPrayerAlertSheetState extends State<_PerPrayerAlertSheet>
    with WidgetsBindingObserver {
  final _prayerSvc = PrayerNotificationService.instance;
  bool _notifAllowed = true;
  bool _exactAllowed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _prayerSvc.addListener(_onChanged);
    _refreshPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _prayerSvc.removeListener(_onChanged);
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
    final preOn = _prayerSvc.preReminderEnabled &&
        _prayerSvc.isPrayerPreReminderEnabled(widget.prayer);
    final adzanOn = _prayerSvc.adzanEnabled &&
        _prayerSvc.isPrayerAdzanEnabled(widget.prayer);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const _PrayerBadge(icon: Icons.notifications_active_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Notifikasi ${widget.prayer.label}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        'Jadwal pukul ${widget.timeText}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Pengingat 10 menit sebelum ${widget.prayer.label}',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              value: preOn,
              onChanged: (value) async {
                await _prayerSvc.setPrayerPreReminder(widget.prayer, value);
                await _refreshPermissions();
              },
            ),
            const Divider(height: 1, color: MarkazColors.line),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Audio adzan saat masuk ${widget.prayer.label}',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              value: adzanOn,
              onChanged: (value) async {
                await _prayerSvc.setPrayerAdzan(widget.prayer, value);
                await _refreshPermissions();
              },
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: MarkazColors.ivory,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: MarkazColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _notifAllowed
                            ? Icons.check_circle_outline
                            : Icons.notifications_off_outlined,
                        size: 18,
                        color: _notifAllowed
                            ? MarkazColors.success
                            : MarkazColors.warning,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _notifAllowed
                              ? 'Izin notifikasi aktif'
                              : 'Izin notifikasi belum aktif',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      if (!_notifAllowed)
                        TextButton(
                          onPressed: () async {
                            await _prayerSvc.requestNotificationPermission();
                            await _refreshPermissions();
                          },
                          child: const Text('Izinkan'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        _exactAllowed
                            ? Icons.alarm_on_rounded
                            : Icons.alarm_off_rounded,
                        size: 18,
                        color: _exactAllowed
                            ? MarkazColors.success
                            : MarkazColors.warning,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _exactAllowed
                              ? 'Izin alarm tepat waktu aktif'
                              : 'Izin alarm tepat waktu belum aktif',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      if (!_exactAllowed)
                        TextButton(
                          onPressed: () async {
                            await _prayerSvc.requestExactAlarmPermission();
                            await _refreshPermissions();
                          },
                          child: const Text('Buka izin'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrayerBadge extends StatelessWidget {
  const _PrayerBadge({required this.icon});
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
          color: MarkazColors.gold, borderRadius: BorderRadius.circular(12)),
      child: Icon(icon, color: MarkazColors.ink));
}
