import 'dart:convert';

import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sample_aplikasi/screens/settings_screen.dart';
import 'package:sample_aplikasi/services/feature_guide_service.dart';
import 'package:sample_aplikasi/services/prayer_notification_service.dart';
import 'package:sample_aplikasi/widgets/prayer_reminder_card.dart';
import 'package:sample_aplikasi/widgets/prayer_schedule_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme_flow_test.dart' show app;

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    for (final (family, path) in [
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
      ('STIXTwoText', 'assets/fonts/STIXTwoText.ttf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FeatureGuideService.markAllSeen();
  });

  test('hanya menjadwalkan 5 waktu salat (tanpa Imsak, Terbit, Dhuha)', () {
    final plan = buildPrayerNotificationPlan(
      latitude: defaultPrayerLatitude,
      longitude: defaultPrayerLongitude,
      locationName: 'Tulungrejo, Pare',
      now: DateTime(2026, 12, 11, 0, 5),
      preReminderEnabled: true,
      adzanEnabled: true,
      days: 1,
    );

    // 5 salat x (1 pengingat 10 menit sebelum + 1 adzan) = 10 notifikasi.
    expect(plan, hasLength(10));

    final prayers = plan.map((e) => e.prayer).toSet();
    expect(prayers, {
      WajibPrayer.fajr,
      WajibPrayer.dhuhr,
      WajibPrayer.asr,
      WajibPrayer.maghrib,
      WajibPrayer.isha,
    });

    for (final alert in plan) {
      expect(alert.title, isNot(contains('Imsak')));
      expect(alert.title, isNot(contains('Terbit')));
      expect(alert.title, isNot(contains('Dhuha')));
      expect(alert.id, greaterThanOrEqualTo(prayerNotificationIdStart));
      expect(alert.id, lessThan(prayerNotificationIdEnd));
    }
  });

  test('pengingat tepat 10 menit sebelum waktu adzan untuk setiap salat wajib',
      () {
    final date = DateTime(2026, 12, 11);
    final times = PrayerTimes(
      Coordinates(defaultPrayerLatitude, defaultPrayerLongitude),
      DateComponents(date.year, date.month, date.day),
      CalculationMethod.singapore.getParameters()..madhab = Madhab.shafi,
    );

    final plan = buildPrayerNotificationPlan(
      latitude: defaultPrayerLatitude,
      longitude: defaultPrayerLongitude,
      locationName: 'Tulungrejo, Pare',
      now: DateTime(2026, 12, 11, 0, 5),
      preReminderEnabled: true,
      adzanEnabled: true,
      days: 1,
    );

    final expectedTimes = {
      WajibPrayer.fajr: times.fajr,
      WajibPrayer.dhuhr: times.dhuhr,
      WajibPrayer.asr: times.asr,
      WajibPrayer.maghrib: times.maghrib,
      WajibPrayer.isha: times.isha,
    };

    for (final prayer in WajibPrayer.values) {
      final pre = plan.singleWhere(
        (a) => a.prayer == prayer && a.kind == PrayerAlertKind.preReminder,
      );
      final adzan = plan.singleWhere(
        (a) => a.prayer == prayer && a.kind == PrayerAlertKind.adzan,
      );

      final expectedAdzan = expectedTimes[prayer]!;
      expect(adzan.scheduledAt, expectedAdzan);
      expect(
        pre.scheduledAt,
        expectedAdzan.subtract(const Duration(minutes: 10)),
      );
      expect(adzan.scheduledAt.difference(pre.scheduledAt),
          const Duration(minutes: 10));

      final prePayload = jsonDecode(pre.payload) as Map<String, dynamic>;
      final adzanPayload = jsonDecode(adzan.payload) as Map<String, dynamic>;
      expect(prePayload['kind'], 'pre_reminder');
      expect(adzanPayload['kind'], 'adzan');
      expect(adzanPayload['prayer'], prayer.label);
    }
  });

  test('ID notifikasi unik untuk 5 hari dan melewati waktu yang sudah lewat',
      () {
    final times = PrayerTimes(
      Coordinates(defaultPrayerLatitude, defaultPrayerLongitude),
      DateComponents(2026, 12, 11),
      CalculationMethod.singapore.getParameters()..madhab = Madhab.shafi,
    );
    // 5 menit sebelum Zuhur: Subuh lewat & pengingat 10 menit Zuhur sudah lewat.
    final now = times.dhuhr.subtract(const Duration(minutes: 5));

    final day1Only = buildPrayerNotificationPlan(
      latitude: defaultPrayerLatitude,
      longitude: defaultPrayerLongitude,
      locationName: 'Mencari lokasi...',
      now: now,
      preReminderEnabled: true,
      adzanEnabled: true,
      days: 1,
    );

    // Hari ini tersisa: Zuhur (adzan saja = 1), Ashar (2), Maghrib (2), Isya (2) = 7.
    expect(day1Only, hasLength(7));
    expect(
      day1Only.any(
        (a) =>
            a.prayer == WajibPrayer.dhuhr &&
            a.kind == PrayerAlertKind.preReminder,
      ),
      isFalse,
    );
    expect(
      day1Only.any(
        (a) => a.prayer == WajibPrayer.dhuhr && a.kind == PrayerAlertKind.adzan,
      ),
      isTrue,
    );
    expect(day1Only.first.body, isNot(contains('Mencari lokasi')));

    final fiveDays = buildPrayerNotificationPlan(
      latitude: defaultPrayerLatitude,
      longitude: defaultPrayerLongitude,
      locationName: 'Tulungrejo, Pare',
      now: DateTime(2026, 12, 11, 0, 5),
      preReminderEnabled: true,
      adzanEnabled: true,
      days: 5,
    );
    expect(fiveDays, hasLength(50));
    expect(fiveDays.map((e) => e.id).toSet(), hasLength(50));
  });

  test('opsi pengingat dan adzan dapat dinonaktifkan secara terpisah', () {
    final preOnly = buildPrayerNotificationPlan(
      latitude: defaultPrayerLatitude,
      longitude: defaultPrayerLongitude,
      locationName: 'Tulungrejo, Pare',
      now: DateTime(2026, 12, 11, 0, 5),
      preReminderEnabled: true,
      adzanEnabled: false,
      days: 1,
    );
    expect(preOnly, hasLength(5));
    expect(
      preOnly.every((a) => a.kind == PrayerAlertKind.preReminder),
      isTrue,
    );

    final adzanOnly = buildPrayerNotificationPlan(
      latitude: defaultPrayerLatitude,
      longitude: defaultPrayerLongitude,
      locationName: 'Tulungrejo, Pare',
      now: DateTime(2026, 12, 11, 0, 5),
      preReminderEnabled: false,
      adzanEnabled: true,
      days: 1,
    );
    expect(adzanOnly, hasLength(5));
    expect(adzanOnly.every((a) => a.kind == PrayerAlertKind.adzan), isTrue);

    final none = buildPrayerNotificationPlan(
      latitude: defaultPrayerLatitude,
      longitude: defaultPrayerLongitude,
      locationName: 'Tulungrejo, Pare',
      now: DateTime(2026, 12, 11, 0, 5),
      preReminderEnabled: false,
      adzanEnabled: false,
      days: 1,
    );
    expect(none, isEmpty);
  });

  testWidgets('Settings membuka lembar Pengingat Salat & Adzan dan toggle',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 900);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    await t.pumpWidget(app(const SettingsScreen()));
    await t.pumpAndSettle();

    expect(find.text('Pengingat Salat & Adzan'), findsOneWidget);
    await t.tap(find.text('Pengingat Salat & Adzan'));
    await t.pumpAndSettle();

    expect(find.byType(PrayerReminderCard), findsOneWidget);
    expect(find.text('Pengingat 10 menit sebelum salat'), findsOneWidget);
    expect(find.text('Audio adzan saat waktu salat'), findsOneWidget);
    expect(find.text('Uji Audio Adzan'), findsOneWidget);

    await t.tap(find.text('Pengingat 10 menit sebelum salat'));
    await t.pumpAndSettle();
    expect(PrayerNotificationService.instance.preReminderEnabled, isFalse);

    await t.tap(find.text('Audio adzan saat waktu salat'));
    await t.pumpAndSettle();
    expect(PrayerNotificationService.instance.adzanEnabled, isFalse);

    // Kembalikan nilai default agar tidak memengaruhi tes lain.
    await PrayerNotificationService.instance.setPreReminderEnabled(true);
    await PrayerNotificationService.instance.setAdzanEnabled(true);
    expect(t.takeException(), isNull);
  });

  testWidgets('PrayerScheduleSheet menampilkan kontrol pengingat 5 waktu & adzan',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 900);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    await t.pumpWidget(app(
      Scaffold(
        body: PrayerScheduleSheet(
          latitude: defaultPrayerLatitude,
          longitude: defaultPrayerLongitude,
          location: 'Tulungrejo, Pare',
          now: () => DateTime(2026, 12, 11, 10, 0),
        ),
      ),
    ));
    await t.pumpAndSettle();

    await t.scrollUntilVisible(find.text('Pengingat & Audio Adzan'), 180,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Pengingat & Audio Adzan'), findsOneWidget);
    expect(
      find.text('Hanya untuk salat 5 waktu (Subuh, Zuhur, Ashar, Maghrib, Isya)'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  test('pengaturan per salat memfilter jadwal pengingat dan adzan', () {
    final plan = buildPrayerNotificationPlan(
      latitude: defaultPrayerLatitude,
      longitude: defaultPrayerLongitude,
      locationName: 'Tulungrejo, Pare',
      now: DateTime(2026, 12, 11, 0, 5),
      preReminderEnabled: true,
      adzanEnabled: true,
      enabledPreReminderPrayers: {WajibPrayer.fajr, WajibPrayer.maghrib},
      enabledAdzanPrayers: {WajibPrayer.maghrib},
      days: 1,
    );

    expect(plan, hasLength(3));
    expect(
      plan.any((a) =>
          a.prayer == WajibPrayer.fajr &&
          a.kind == PrayerAlertKind.preReminder),
      isTrue,
    );
    expect(
      plan.any(
          (a) => a.prayer == WajibPrayer.fajr && a.kind == PrayerAlertKind.adzan),
      isFalse,
    );
    expect(
      plan.where((a) => a.prayer == WajibPrayer.maghrib),
      hasLength(2),
    );
  });

  testWidgets(
      'PrayerScheduleSheet menampilkan seluruh 8 waktu dan pengaturan per waktu salat',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 900);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    await t.pumpWidget(app(
      Scaffold(
        body: PrayerScheduleSheet(
          latitude: defaultPrayerLatitude,
          longitude: defaultPrayerLongitude,
          location: 'Tulungrejo, Pare',
          now: () => DateTime(2026, 12, 11, 10, 0),
        ),
      ),
    ));
    await t.pumpAndSettle();

    for (final label in ['Imsak', 'Subuh', 'Terbit', 'Dhuha']) {
      expect(find.text(label), findsAtLeastNWidgets(1));
    }
    await t.drag(find.byType(ListView).first, const Offset(0, -350));
    await t.pumpAndSettle();
    for (final label in ['Zuhur', 'Ashar', 'Maghrib', 'Isya']) {
      expect(find.text(label), findsAtLeastNWidgets(1));
    }

    await t.drag(find.byType(ListView).first, const Offset(0, 350));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Atur notifikasi Subuh'));
    await t.pumpAndSettle();
    expect(find.text('Notifikasi Subuh'), findsOneWidget);
    expect(find.text('Pengingat 10 menit sebelum Subuh'), findsOneWidget);
    expect(find.text('Audio adzan saat masuk Subuh'), findsOneWidget);

    await t.tap(find.text('Pengingat 10 menit sebelum Subuh'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(
      PrayerNotificationService.instance
          .isPrayerPreReminderEnabled(WajibPrayer.fajr),
      isFalse,
    );

    await t.tap(find.text('Pengingat 10 menit sebelum Subuh'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(
      PrayerNotificationService.instance
          .isPrayerPreReminderEnabled(WajibPrayer.fajr),
      isTrue,
    );
    expect(t.takeException(), isNull);
  });
}
