import 'dart:async';
import 'dart:convert';

import 'package:adhan/adhan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'adzan_audio_service.dart';
import 'local_notification_registry.dart';

/// Channel notifikasi pengingat 10 menit sebelum salat 5 waktu.
const String prayerReminderChannelId = 'prayer_reminder_v1';
const String prayerReminderChannelName = 'Pengingat Waktu Salat';
const String prayerReminderChannelDescription =
    'Notifikasi pengingat 10 menit sebelum masuk waktu salat 5 waktu';
const String prayerReminderSoundName = 'three_bright_notes';

/// Channel notifikasi + audio adzan saat tepat masuk waktu salat 5 waktu.
const String prayerAdzanChannelId = 'prayer_adzan_v1';
const String prayerAdzanChannelName = 'Audio Adzan Salat 5 Waktu';
const String prayerAdzanChannelDescription =
    'Notifikasi dan audio adzan saat masuk waktu salat 5 waktu';
const String prayerAdzanSoundName = 'adzan';

/// Rentang ID khusus notifikasi salat agar tidak bertabrakan dengan notifikasi
/// pengumuman SIAKAD.
const int prayerNotificationIdStart = 10000;
const int prayerNotificationIdEnd = 20000;
const int prayerScheduleHorizonDays = 5;
const Duration prayerReminderLead = Duration(minutes: 10);

const double defaultPrayerLatitude = -7.7613;
const double defaultPrayerLongitude = 112.1818;
const String defaultPrayerLocation = 'Tulungrejo, Pare';

/// Hanya 5 salat fardhu (tanpa Imsak, Terbit, atau Dhuha).
enum WajibPrayer {
  fajr('Subuh', 0),
  dhuhr('Zuhur', 1),
  asr('Ashar', 2),
  maghrib('Maghrib', 3),
  isha('Isya', 4);

  const WajibPrayer(this.label, this.slot);
  final String label;
  final int slot;
}

enum PrayerAlertKind {
  preReminder(0),
  adzan(1);

  const PrayerAlertKind(this.offset);
  final int offset;
}

class ScheduledPrayerAlert {
  const ScheduledPrayerAlert({
    required this.id,
    required this.prayer,
    required this.kind,
    required this.scheduledAt,
    required this.prayerTime,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final WajibPrayer prayer;
  final PrayerAlertKind kind;
  final DateTime scheduledAt;
  final DateTime prayerTime;
  final String title;
  final String body;
  final String payload;
}

class PrayerNotificationTap {
  const PrayerNotificationTap({
    required this.prayer,
    required this.kind,
    required this.timeText,
  });

  final String prayer;
  final PrayerAlertKind kind;
  final String timeText;
}

/// Bersihkan label lokasi dari teks status sementara agar isi notifikasi rapi.
String cleanPrayerLocationLabel(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty ||
      trimmed == 'Mencari lokasi...' ||
      trimmed == 'Mencari lokasi…') {
    return '';
  }
  return trimmed;
}

/// Ekstrak tepat 5 waktu salat fardhu dari objek [PrayerTimes].
List<(WajibPrayer, DateTime)> extractFiveDailyPrayers(PrayerTimes p) => [
      (WajibPrayer.fajr, p.fajr),
      (WajibPrayer.dhuhr, p.dhuhr),
      (WajibPrayer.asr, p.asr),
      (WajibPrayer.maghrib, p.maghrib),
      (WajibPrayer.isha, p.isha),
    ];

/// Hitung daftar jadwal notifikasi untuk salat 5 waktu (fungsi murni agar mudah
/// diuji tanpa dependensi platform).
List<ScheduledPrayerAlert> buildPrayerNotificationPlan({
  required double latitude,
  required double longitude,
  required String locationName,
  required DateTime now,
  required bool preReminderEnabled,
  required bool adzanEnabled,
  Set<WajibPrayer>? enabledPreReminderPrayers,
  Set<WajibPrayer>? enabledAdzanPrayers,
  int days = prayerScheduleHorizonDays,
  Duration lead = prayerReminderLead,
}) {
  if (!preReminderEnabled && !adzanEnabled) return const [];

  final params = CalculationMethod.singapore.getParameters()
    ..madhab = Madhab.shafi;
  final coords = Coordinates(latitude, longitude);
  final cleanLocation = cleanPrayerLocationLabel(locationName);
  final locSuffix = cleanLocation.isEmpty ? '' : ' ($cleanLocation)';
  final hm = DateFormat('HH:mm');
  final alerts = <ScheduledPrayerAlert>[];

  for (var dayOffset = 0; dayOffset < days; dayOffset++) {
    final date = DateTime(now.year, now.month, now.day + dayOffset);
    final prayerTimes = PrayerTimes(
      coords,
      DateComponents(date.year, date.month, date.day),
      params,
    );
    final entries = extractFiveDailyPrayers(prayerTimes);

    for (final (prayer, prayerTime) in entries) {
      final timeText = hm.format(prayerTime);
      final prayerPre = enabledPreReminderPrayers?.contains(prayer) ?? true;
      final prayerAdzan = enabledAdzanPrayers?.contains(prayer) ?? true;

      if (preReminderEnabled && prayerPre) {
        final reminderAt = prayerTime.subtract(lead);
        if (reminderAt.isAfter(now)) {
          final id = prayerNotificationIdStart +
              dayOffset * 10 +
              prayer.slot * 2 +
              PrayerAlertKind.preReminder.offset;
          alerts.add(ScheduledPrayerAlert(
            id: id,
            prayer: prayer,
            kind: PrayerAlertKind.preReminder,
            scheduledAt: reminderAt,
            prayerTime: prayerTime,
            title: '10 Menit Menuju ${prayer.label}',
            body:
                'Waktu salat ${prayer.label} pukul $timeText$locSuffix. Mari bersiap.',
            payload: jsonEncode({
              'type': 'prayer',
              'kind': 'pre_reminder',
              'prayer': prayer.label,
              'time': timeText,
            }),
          ));
        }
      }

      if (adzanEnabled && prayerAdzan && prayerTime.isAfter(now)) {
        final id = prayerNotificationIdStart +
            dayOffset * 10 +
            prayer.slot * 2 +
            PrayerAlertKind.adzan.offset;
        alerts.add(ScheduledPrayerAlert(
          id: id,
          prayer: prayer,
          kind: PrayerAlertKind.adzan,
          scheduledAt: prayerTime,
          prayerTime: prayerTime,
          title: 'Waktu Salat ${prayer.label}',
          body:
              'Telah masuk waktu salat ${prayer.label} pukul $timeText$locSuffix.',
          payload: jsonEncode({
            'type': 'prayer',
            'kind': 'adzan',
            'prayer': prayer.label,
            'time': timeText,
          }),
        ));
      }
    }
  }

  return alerts;
}

/// Mengelola pengaturan, izin, dan penjadwalan notifikasi pengingat 10 menit
/// sebelum salat serta notifikasi audio adzan untuk salat 5 waktu.
class PrayerNotificationService extends ChangeNotifier {
  PrayerNotificationService._internal();

  static final PrayerNotificationService instance =
      PrayerNotificationService._internal();

  static const String _kPreReminder = 'prayer_notif_pre_reminder_v1';
  static const String _kAdzan = 'prayer_notif_adzan_v1';
  static const String _kLat = 'prayer_location_lat_v1';
  static const String _kLng = 'prayer_location_lng_v1';
  static const String _kLocationName = 'prayer_location_name_v1';
  static const String _kManualLocation = 'prayer_location_manual_v1';
  static const String _kHasSavedLocation = 'prayer_location_saved_v1';
  static const String _kPermissionPrompted =
      'prayer_notif_permission_prompted_v1';
  static const String _kExactAlarmPrompted =
      'prayer_exact_alarm_prompted_v1';
  static const String _kPrayerPrePrefix = 'prayer_notif_pre_item_v1_';
  static const String _kPrayerAdzanPrefix = 'prayer_notif_adzan_item_v1_';

  final ValueNotifier<PrayerNotificationTap?> pendingTap =
      ValueNotifier<PrayerNotificationTap?>(null);

  bool _initialized = false;
  bool _tzInitialized = false;
  bool _loaded = false;

  bool _preReminderEnabled = true;
  bool _adzanEnabled = true;
  final Map<WajibPrayer, bool> _prayerPreEnabled = {
    for (final p in WajibPrayer.values) p: true,
  };
  final Map<WajibPrayer, bool> _prayerAdzanEnabled = {
    for (final p in WajibPrayer.values) p: true,
  };
  double _latitude = defaultPrayerLatitude;
  double _longitude = defaultPrayerLongitude;
  String _locationName = defaultPrayerLocation;
  bool _isManualLocation = false;
  bool _hasSavedLocation = false;
  Future<void> _scheduleChain = Future<void>.value();

  bool get preReminderEnabled => _preReminderEnabled;
  bool get adzanEnabled => _adzanEnabled;
  bool isPrayerPreReminderEnabled(WajibPrayer prayer) =>
      _prayerPreEnabled[prayer] ?? true;
  bool isPrayerAdzanEnabled(WajibPrayer prayer) =>
      _prayerAdzanEnabled[prayer] ?? true;
  bool isPrayerAlertActive(WajibPrayer prayer) =>
      (_preReminderEnabled && isPrayerPreReminderEnabled(prayer)) ||
      (_adzanEnabled && isPrayerAdzanEnabled(prayer));
  double get latitude => _latitude;
  double get longitude => _longitude;
  String get locationName => _locationName;
  bool get isManualLocation => _isManualLocation;
  bool get hasSavedLocation => _hasSavedLocation;

  Future<void> loadSettings() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _preReminderEnabled = prefs.getBool(_kPreReminder) ?? true;
      _adzanEnabled = prefs.getBool(_kAdzan) ?? true;
      for (final prayer in WajibPrayer.values) {
        _prayerPreEnabled[prayer] =
            prefs.getBool('$_kPrayerPrePrefix${prayer.name}') ?? true;
        _prayerAdzanEnabled[prayer] =
            prefs.getBool('$_kPrayerAdzanPrefix${prayer.name}') ?? true;
      }
      _latitude = prefs.getDouble(_kLat) ?? defaultPrayerLatitude;
      _longitude = prefs.getDouble(_kLng) ?? defaultPrayerLongitude;
      _locationName = prefs.getString(_kLocationName) ?? defaultPrayerLocation;
      _isManualLocation = prefs.getBool(_kManualLocation) ?? false;
      _hasSavedLocation = prefs.getBool(_kHasSavedLocation) ?? false;
    } catch (_) {}
    _loaded = true;
    notifyListeners();
  }

  /// Inisialisasi channel notifikasi lokal, timezone, dan jadwal salat 5 waktu.
  /// Aman dipanggil pada lingkungan tes maupun platform non-mobile (no-op).
  Future<void> init() async {
    await loadSettings();
    if (_initialized) return;
    _initialized = true;

    AdzanAudioService.instance.onStopExternalAdzan =
        cancelActiveAdzanNotifications;

    try {
      if (!_tzInitialized) {
        tz_data.initializeTimeZones();
        _tzInitialized = true;
      }
      await LocalNotificationRegistry.ensureInitialized();
      LocalNotificationRegistry.addTapHandler(_handleTapPayload);
      await _ensureChannels();
    } catch (_) {
      return;
    }

    await reschedule();
  }

  void _handleTapPayload(String payload) {
    try {
      final data = jsonDecode(payload) as Map<String, dynamic>;
      if (data['type'] != 'prayer') return;
      LocalNotificationRegistry.clearPendingLaunchPayload();
      final kind = data['kind'] == 'adzan'
          ? PrayerAlertKind.adzan
          : PrayerAlertKind.preReminder;
      pendingTap.value = PrayerNotificationTap(
        prayer: (data['prayer'] as String?) ?? '',
        kind: kind,
        timeText: (data['time'] as String?) ?? '',
      );
    } catch (_) {}
  }

  Future<void> _ensureChannels() async {
    final androidPlugin = LocalNotificationRegistry.plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return;

    await androidPlugin.createNotificationChannel(
      const AndroidNotificationChannel(
        prayerReminderChannelId,
        prayerReminderChannelName,
        description: prayerReminderChannelDescription,
        importance: Importance.high,
        sound: RawResourceAndroidNotificationSound(prayerReminderSoundName),
      ),
    );
    await androidPlugin.createNotificationChannel(
      const AndroidNotificationChannel(
        prayerAdzanChannelId,
        prayerAdzanChannelName,
        description: prayerAdzanChannelDescription,
        importance: Importance.max,
        sound: RawResourceAndroidNotificationSound(prayerAdzanSoundName),
        audioAttributesUsage: AudioAttributesUsage.notification,
      ),
    );
  }

  /// Minta izin notifikasi dan langsung arahkan ke izin alarm tepat waktu bila
  /// belum diizinkan (dijalankan otomatis saat pertama kali dibuka).
  Future<void> ensurePermissionPromptedOnce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_kPermissionPrompted) != true) {
        await prefs.setBool(_kPermissionPrompted, true);
        await requestNotificationPermission();
      }
      if (prefs.getBool(_kExactAlarmPrompted) != true) {
        await prefs.setBool(_kExactAlarmPrompted, true);
        if ((_preReminderEnabled || _adzanEnabled) &&
            !(await canScheduleExactAlarms())) {
          await requestExactAlarmPermission();
        }
      }
    } catch (_) {}
  }

  Future<bool> areNotificationsEnabled() async {
    try {
      final plugin = LocalNotificationRegistry.plugin;
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return await android?.areNotificationsEnabled() ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final perms = await ios?.checkPermissions();
        return perms?.isEnabled ?? true;
      }
    } catch (_) {}
    return true;
  }

  Future<bool> canScheduleExactAlarms() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = LocalNotificationRegistry.plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        return await android?.canScheduleExactNotifications() ?? true;
      }
    } catch (_) {}
    return true;
  }

  Future<bool> requestNotificationPermission() async {
    var granted = true;
    try {
      final plugin = LocalNotificationRegistry.plugin;
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        granted = await android?.requestNotificationsPermission() ?? false;
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        granted = await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
    } catch (_) {
      return false;
    }
    if (granted) {
      await reschedule();
    }
    notifyListeners();
    return granted;
  }

  Future<bool> requestExactAlarmPermission() async {
    var granted = true;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = LocalNotificationRegistry.plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        granted = await android?.requestExactAlarmsPermission() ?? false;
      }
    } catch (_) {
      return false;
    }
    if (granted) {
      await reschedule();
    }
    notifyListeners();
    return granted;
  }

  Future<void> setPreReminderEnabled(bool enabled) async {
    await loadSettings();
    _preReminderEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kPreReminder, enabled);
    } catch (_) {}
    if (enabled) {
      await requestNotificationPermission();
    }
    await reschedule();
  }

  Future<void> setAdzanEnabled(bool enabled) async {
    await loadSettings();
    _adzanEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kAdzan, enabled);
    } catch (_) {}
    if (enabled) {
      await requestNotificationPermission();
    } else {
      await cancelActiveAdzanNotifications();
    }
    await reschedule();
  }

  Future<void> setPrayerPreReminder(WajibPrayer prayer, bool enabled) async {
    await loadSettings();
    _prayerPreEnabled[prayer] = enabled;
    if (enabled && !_preReminderEnabled) {
      _preReminderEnabled = true;
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('$_kPrayerPrePrefix${prayer.name}', enabled);
      if (enabled) {
        await prefs.setBool(_kPreReminder, true);
      }
    } catch (_) {}
    if (enabled) {
      await requestNotificationPermission();
    }
    await reschedule();
  }

  Future<void> setPrayerAdzan(WajibPrayer prayer, bool enabled) async {
    await loadSettings();
    _prayerAdzanEnabled[prayer] = enabled;
    if (enabled && !_adzanEnabled) {
      _adzanEnabled = true;
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('$_kPrayerAdzanPrefix${prayer.name}', enabled);
      if (enabled) {
        await prefs.setBool(_kAdzan, true);
      }
    } catch (_) {}
    if (enabled) {
      await requestNotificationPermission();
    }
    await reschedule();
  }

  Future<void> updateLocation(
    double latitude,
    double longitude,
    String locationName, {
    bool? manual,
  }) async {
    await loadSettings();
    final cleaned = cleanPrayerLocationLabel(locationName);
    final nextName = cleaned.isEmpty ? defaultPrayerLocation : cleaned;
    final nextManual = manual ?? _isManualLocation;
    final changed = (_latitude - latitude).abs() > 0.0001 ||
        (_longitude - longitude).abs() > 0.0001 ||
        _locationName != nextName ||
        _isManualLocation != nextManual ||
        !_hasSavedLocation;

    _latitude = latitude;
    _longitude = longitude;
    _locationName = nextName;
    _isManualLocation = nextManual;
    _hasSavedLocation = true;
    notifyListeners();

    if (!changed) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_kLat, latitude);
      await prefs.setDouble(_kLng, longitude);
      await prefs.setString(_kLocationName, nextName);
      await prefs.setBool(_kManualLocation, nextManual);
      await prefs.setBool(_kHasSavedLocation, true);
    } catch (_) {}
    await reschedule();
  }

  Future<void> clearManualLocationFlag() async {
    await loadSettings();
    if (!_isManualLocation) return;
    _isManualLocation = false;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kManualLocation, false);
    } catch (_) {}
  }

  /// Hentikan suara notifikasi adzan yang sedang aktif di tray notifikasi.
  Future<void> cancelActiveAdzanNotifications() async {
    try {
      final plugin = LocalNotificationRegistry.plugin;
      final android = plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return;
      final active = await android.getActiveNotifications();
      for (final n in active) {
        final id = n.id;
        if (id != null &&
            (n.channelId == prayerAdzanChannelId ||
                (id >= prayerNotificationIdStart &&
                    id < prayerNotificationIdEnd))) {
          await plugin.cancel(id: id);
        }
      }
    } catch (_) {}
  }

  /// Jadwalkan ulang seluruh pengingat salat 5 waktu (dibatalkan dulu agar
  /// idempotent dan tidak menumpuk).
  Future<void> reschedule() {
    _scheduleChain = _scheduleChain.then((_) => _rescheduleInternal());
    return _scheduleChain;
  }

  Future<void> _rescheduleInternal() async {
    await loadSettings();
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }

    try {
      if (!_tzInitialized) {
        tz_data.initializeTimeZones();
        _tzInitialized = true;
      }
      final plugin = await LocalNotificationRegistry.ensureInitialized();
      await _ensureChannels();

      // Batalkan jadwal salat lama tanpa menyentuh notifikasi pengumuman.
      final pending = await plugin.pendingNotificationRequests();
      for (final req in pending) {
        if (req.id >= prayerNotificationIdStart &&
            req.id < prayerNotificationIdEnd) {
          await plugin.cancel(id: req.id);
        }
      }

      if (!_preReminderEnabled && !_adzanEnabled) return;

      final exact = await canScheduleExactAlarms();
      final scheduleMode = exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;

      final plan = buildPrayerNotificationPlan(
        latitude: _latitude,
        longitude: _longitude,
        locationName: _locationName,
        now: DateTime.now(),
        preReminderEnabled: _preReminderEnabled,
        adzanEnabled: _adzanEnabled,
        enabledPreReminderPrayers: {
          for (final w in WajibPrayer.values)
            if (isPrayerPreReminderEnabled(w)) w,
        },
        enabledAdzanPrayers: {
          for (final w in WajibPrayer.values)
            if (isPrayerAdzanEnabled(w)) w,
        },
      );

      for (final alert in plan) {
        final scheduledTz = tz.TZDateTime.from(alert.scheduledAt.toUtc(), tz.UTC);
        final details = alert.kind == PrayerAlertKind.adzan
            ? NotificationDetails(
                android: AndroidNotificationDetails(
                  prayerAdzanChannelId,
                  prayerAdzanChannelName,
                  channelDescription: prayerAdzanChannelDescription,
                  importance: Importance.max,
                  priority: Priority.max,
                  category: AndroidNotificationCategory.reminder,
                  largeIcon:
                      const DrawableResourceAndroidBitmap('notif_logo'),
                  sound: const RawResourceAndroidNotificationSound(
                      prayerAdzanSoundName),
                  audioAttributesUsage: AudioAttributesUsage.notification,
                  styleInformation: BigTextStyleInformation(alert.body),
                ),
                iOS: const DarwinNotificationDetails(
                  presentAlert: true,
                  presentBadge: true,
                  presentSound: true,
                ),
              )
            : NotificationDetails(
                android: AndroidNotificationDetails(
                  prayerReminderChannelId,
                  prayerReminderChannelName,
                  channelDescription: prayerReminderChannelDescription,
                  importance: Importance.high,
                  priority: Priority.high,
                  category: AndroidNotificationCategory.reminder,
                  largeIcon:
                      const DrawableResourceAndroidBitmap('notif_logo'),
                  sound: const RawResourceAndroidNotificationSound(
                      prayerReminderSoundName),
                  styleInformation: BigTextStyleInformation(alert.body),
                ),
                iOS: const DarwinNotificationDetails(
                  presentAlert: true,
                  presentBadge: true,
                  presentSound: true,
                ),
              );

        await plugin.zonedSchedule(
          id: alert.id,
          title: alert.title,
          body: alert.body,
          scheduledDate: scheduledTz,
          notificationDetails: details,
          androidScheduleMode: scheduleMode,
          payload: alert.payload,
        );
      }
    } catch (_) {
      // Aman di platform/test yang tidak memiliki channel notifikasi native.
    }
  }
}
