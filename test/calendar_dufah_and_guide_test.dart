import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sample_aplikasi/screens/calendar_screen.dart';
import 'package:sample_aplikasi/screens/home_screen.dart';
import 'package:sample_aplikasi/screens/main_layout.dart';
import 'package:sample_aplikasi/screens/settings_screen.dart';
import 'package:sample_aplikasi/services/feature_guide_service.dart';
import 'package:sample_aplikasi/siakad/features.dart';
import 'package:sample_aplikasi/widgets/feature_guide_sheet.dart';
import 'theme_flow_test.dart' show app;
import 'widget_test.dart' show DemoApi;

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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('CalendarScreen Duf\'ah 7-6 period rules', () {
    test('dufahPeriodFor computes 7th of current/previous month to 6th of next/current', () {
      final midDec = CalendarScreen.dufahPeriodFor(DateTime(2026, 12, 11));
      expect(midDec.start, DateTime(2026, 12, 7));
      expect(midDec.end, DateTime(2027, 1, 6));

      final earlyDec = CalendarScreen.dufahPeriodFor(DateTime(2026, 12, 6));
      expect(earlyDec.start, DateTime(2026, 11, 7));
      expect(earlyDec.end, DateTime(2026, 12, 6));

      final earlyJan = CalendarScreen.dufahPeriodFor(DateTime(2027, 1, 3));
      expect(earlyJan.start, DateTime(2026, 12, 7));
      expect(earlyJan.end, DateTime(2027, 1, 6));
    });

    test('eventsInDufah filters range 7..6, deduplicates, and sorts chronologically', () {
      final start = DateTime(2026, 12, 7);
      final end = DateTime(2027, 1, 6);
      final raw = [
        {
          'id': '0',
          'judul': 'Di Luar Awal',
          'instanceDate': '2026-12-06T08:00:00',
        },
        {
          'id': '2',
          'judul': 'Evaluasi Januari',
          'instanceDate': '2027-01-05T09:00:00',
        },
        {
          'id': '1',
          'judul': 'Pembukaan Duf\'ah',
          'instanceDate': '2026-12-07T07:30:00',
        },
        {
          // Duplikat lintas fetch bulan.
          'id': '1',
          'judul': 'Pembukaan Duf\'ah',
          'instanceDate': '2026-12-07T07:30:00',
        },
        {
          'id': '3',
          'judul': 'Di Luar Akhir',
          'instanceDate': '2027-01-07T08:00:00',
        },
      ];

      final scoped = CalendarScreen.eventsInDufah(raw, start, end);
      expect(scoped.map((e) => e['judul']).toList(), [
        'Pembukaan Duf\'ah',
        'Evaluasi Januari',
      ]);
    });

    test('isAgendaPassed checks both past dates and past clock times on today', () {
      final now = DateTime(2026, 12, 11, 14, 0);

      expect(
        CalendarScreen.isAgendaPassed(
          {'instanceDate': '2026-12-10T20:00:00'},
          now,
        ),
        isTrue,
      );
      expect(
        CalendarScreen.isAgendaPassed(
          {'instanceDate': '2026-12-12T08:00:00'},
          now,
        ),
        isFalse,
      );
      expect(
        CalendarScreen.isAgendaPassed(
          {
            'instanceDate': '2026-12-11T08:00:00',
            'instanceWaktuSelesai': '2026-12-11T10:00:00',
          },
          now,
        ),
        isTrue,
      );
      expect(
        CalendarScreen.isAgendaPassed(
          {
            'instanceDate': '2026-12-11T13:00:00',
            'instanceWaktuSelesai': '2026-12-11T16:00:00',
          },
          now,
        ),
        isFalse,
      );
    });

    testWidgets(
        'CalendarScreen fetches 2 months, shows Agenda Duf\'ah Ini directly, and greys out passed items',
        (t) async {
      await FeatureGuideService.markAllSeen();
      final queriedMonths = <(int, int)>[];

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 900);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);

      await t.pumpWidget(app(CalendarScreen(
        now: () => DateTime(2026, 12, 11, 14, 0),
        fetchAgenda: (month, year) async {
          queriedMonths.add((month, year));
          if (month == 12 && year == 2026) {
            return {
              'success': true,
              'data': [
                {
                  'id': 'past',
                  'judul': 'Kajian Lalu',
                  'deskripsi': 'Sudah lewat',
                  'instanceDate': '2026-12-08T08:00:00',
                  'instanceWaktuSelesai': '2026-12-08T09:30:00',
                },
                {
                  'id': 'out',
                  'judul': 'Di Luar Periode',
                  'deskripsi': 'Sebelum tgl 7',
                  'instanceDate': '2026-12-05T08:00:00',
                },
              ],
            };
          }
          return {
            'success': true,
            'data': [
              {
                'id': 'upcoming',
                'judul': 'Ujian Akhir Duf\'ah',
                'deskripsi': 'Gedung Utama',
                'instanceDate': '2027-01-04T08:00:00',
                'instanceWaktuSelesai': '2027-01-04T10:00:00',
              },
            ],
          };
        },
      )));
      await t.pumpAndSettle();

      expect(queriedMonths, [(12, 2026), (1, 2027)]);
      expect(find.text('Agenda Duf\'ah Ini'), findsOneWidget);
      expect(find.text('Kajian Lalu'), findsOneWidget);
      expect(find.text('Ujian Akhir Duf\'ah'), findsOneWidget);
      expect(find.text('Di Luar Periode'), findsNothing);

      final pastTitle = t.widget<Text>(find.text('Kajian Lalu'));
      final upcomingTitle = t.widget<Text>(find.text('Ujian Akhir Duf\'ah'));
      expect(pastTitle.style?.color, Colors.grey.shade600);
      expect(upcomingTitle.style?.color, isNot(Colors.grey.shade600));
    });
  });

  group('FeatureGuideService & 1-time contextual guides', () {
    test('claimFirstView returns true once per FeatureGuideId and false thereafter', () async {
      for (final id in FeatureGuideId.values) {
        expect(await FeatureGuideService.claimFirstView(id), isTrue);
        expect(await FeatureGuideService.claimFirstView(id), isFalse);
        expect(await FeatureGuideService.hasSeen(id), isTrue);
      }
    });

    testWidgets('Global What\'s New shows once on first launch and does not repeat', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 900);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);

      await t.pumpWidget(app(const MainLayout()));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Pembaruan Aplikasi Terbaru'), findsOneWidget);

      await t.tap(find.text('Mengerti'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Pembaruan Aplikasi Terbaru'), findsNothing);

      // Re-mount MainLayout: should NOT show again.
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(app(const MainLayout()));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Pembaruan Aplikasi Terbaru'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('SettingsScreen shows guide once automatically and reopens on ? tap', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 900);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);

      await t.pumpWidget(app(const SettingsScreen()));
      await t.pumpAndSettle();
      expect(find.text('Panduan Pengaturan & Akun'), findsOneWidget);

      await t.tap(find.text('Mengerti'));
      await t.pumpAndSettle();
      expect(find.text('Panduan Pengaturan & Akun'), findsNothing);

      // Revisit: does not pop up automatically.
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(app(const SettingsScreen()));
      await t.pumpAndSettle();
      expect(find.text('Panduan Pengaturan & Akun'), findsNothing);

      // Tapping ? reopens guide manually.
      await t.tap(find.byTooltip('Panduan akun & pengaturan'));
      await t.pumpAndSettle();
      expect(find.text('Panduan Pengaturan & Akun'), findsOneWidget);
    });

    testWidgets('HomeScreen ? button opens Home guide sheet', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 900);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);

      await t.pumpWidget(app(const HomeScreen()));
      await t.pump(const Duration(milliseconds: 400));

      await t.tap(find.byTooltip('Panduan beranda'));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(FeatureGuideSheet), findsOneWidget);
      expect(find.text('Panduan Beranda Baru'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('Ujian Usbu\'i FeaturePage shows exam guide once before entering exam', (t) async {
      final api = DemoApi();
      addTearDown(api.dispose);
      await t.pumpWidget(app(Scaffold(
        body: FeaturePage(
          name: "Ujian Usbu'i",
          me: const {'santri': {'id': 's1', 'nama': 'Ahmad'}},
          api: api,
          onChanged: () async {},
        ),
      )));
      await t.pumpAndSettle();
      expect(find.text('Panduan Ujian Usbu\'i'), findsOneWidget);
      await t.tap(find.text('Mengerti'));
      await t.pumpAndSettle();
      expect(find.text('Panduan Ujian Usbu\'i'), findsNothing);
    });
  });
}
