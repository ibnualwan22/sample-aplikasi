import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:qcf_quran_lite/qcf_quran_lite.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sample_aplikasi/screens/calendar_screen.dart';
import 'package:sample_aplikasi/screens/home_screen.dart';
import 'package:sample_aplikasi/screens/quran_reader_screen.dart';
import 'package:sample_aplikasi/screens/quran_share_screen.dart';
import 'package:sample_aplikasi/siakad/api.dart';
import 'package:sample_aplikasi/siakad/exam.dart';
import 'package:sample_aplikasi/siakad/features.dart';
import 'package:sample_aplikasi/siakad/prayer.dart';
import 'package:sample_aplikasi/widgets/markaz_components.dart';
import 'package:sample_aplikasi/widgets/quran_reader_header.dart';
import 'theme_flow_test.dart' show app;

class _LegacyExamApi extends SantriApi {
  _LegacyExamApi() : super(origin: Uri.parse('https://example.invalid'));
  final List<String> paths = [];
  final List<Json?> bodies = [];

  @override
  Future<dynamic> call(String path, {String method = 'GET', Json? body}) async {
    paths.add(path);
    bodies.add(body);
    if (path.contains('/status')) {
      return {'status': 'MENGERJAKAN', 'sisaWaktuDetik': 900};
    }
    if (path.contains('mobile-sync')) {
      throw const PortalError('Layanan tidak ditemukan.', 404);
    }
    return {'success': true};
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dotenv.testLoad(fileInput: '');
    await initializeDateFormatting('id_ID');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('cleanArabicForTypography strips newlines, NBSP, and trailing ayah numbers',
      () {
    expect(
      QuranShareScreen.cleanArabicForTypography(
        'قَالُوا\nإِنَّمَا\u00a0نَحْنُ مُصْلِحُونَ ۝١١',
      ),
      'قَالُوا إِنَّمَا نَحْنُ مُصْلِحُونَ',
    );
    expect(
      QuranShareScreen.cleanArabicForTypography('يُؤْمِنُونَ٦\n'),
      'يُؤْمِنُونَ',
    );
    final rawFromPackage = getVerse(2, 11);
    final cleaned = QuranShareScreen.cleanArabicForTypography(rawFromPackage);
    expect(cleaned.contains('\n'), isFalse);
    expect(RegExp(r'[\u0660-\u0669\u06F0-\u06F90-9\u06DD]$').hasMatch(cleaned),
        isFalse);
  });

  test('CalendarScreen.eventsForDay keeps agendas whose end date precedes start',
      () {
    final agendas = [
      {
        'id': 'a1',
        'judul': 'Sosialisasi ',
        'deskripsi': 'Untuk Santri baru',
        'instanceDate': '2026-12-10T11:30:00.000Z',
        'instanceWaktuSelesai': '2026-12-09T09:00:00.000Z',
      },
      {
        'id': 'a2',
        'judul': 'PPDB',
        'deskripsi': 'Multi hari',
        'instanceDate': '2026-12-08T07:00:00.000Z',
        'instanceWaktuSelesai': '2026-12-10T12:00:00.000Z',
      },
    ];

    final dec10 = CalendarScreen.eventsForDay(agendas, DateTime(2026, 12, 10));
    expect(dec10.map((e) => e['id']), containsAll(['a1', 'a2']));

    final dec9 = CalendarScreen.eventsForDay(agendas, DateTime(2026, 12, 9));
    expect(dec9.map((e) => e['id']), ['a2']);
  });

  test('SantriApi throws 404 PortalError on HTML 404 instead of unreadable',
      () async {
    final api = SantriApi(
      origin: Uri.parse('https://example.invalid'),
      client: MockClient((_) async => http.Response('<!DOCTYPE html>', 404)),
    );
    addTearDown(api.dispose);
    await expectLater(
      api.call('/api/santri/ujian/mobile-sync'),
      throwsA(
        isA<PortalError>().having((e) => e.code, 'code', 404),
      ),
    );
  });

  testWidgets('ExamPage falls back to /jawab and /submit when mobileSync is false',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('markaz/exam'),
      (call) async => call.method == 'end' ? null : true,
    );
    final api = _LegacyExamApi();
    addTearDown(api.dispose);

    await tester.pumpWidget(
      app(
        ExamPage(
          api: api,
          owner: '001',
          tauzi: false,
          data: const {
            'sesiId': 'legacy-1',
            'sisaWaktuDetik': 900,
            'mobileSync': false,
            'soal': [
              {
                'soalId': 'q1',
                'tipeSoal': 'ESSAY',
                'pertanyaan': '<p>Tulis jawaban</p>',
              }
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ب'));
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();

    expect(api.paths, contains('/api/santri/ujian/jawab'));
    expect(api.bodies.last?['jawabanTeks'], 'ب');

    await tester.ensureVisible(find.text('Selesaikan ujian'));
    await tester.tap(find.text('Selesaikan ujian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selesaikan'));
    await tester.pumpAndSettle();

    expect(api.paths, contains('/api/santri/ujian/submit'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('QuranReaderScreen supports fullscreen toggle and font size change',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(app(const QuranReaderScreen(initialPage: 3)));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(QuranReaderHeader), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.byTooltip('Layar penuh'));
    await tester.pumpAndSettle();
    expect(find.byType(QuranReaderHeader), findsNothing);
    expect(find.byTooltip('Keluar layar penuh'), findsOneWidget);

    await tester.tap(find.byTooltip('Keluar layar penuh'));
    await tester.pumpAndSettle();
    expect(find.byType(QuranReaderHeader), findsOneWidget);

    await tester.tap(find.byTooltip('Ukuran huruf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('HomeScreen places prayer schedule right below welcome card',
      (tester) async {
    await tester.pumpWidget(app(const HomeScreen(santriLoggedIn: true)));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(WelcomePanel), findsOneWidget);
    expect(find.byType(PrayerPanel), findsOneWidget);
    expect(find.textContaining('Periode berjalan:'), findsNothing);
    expect(find.text('bulan tersisa'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Akun page shows Masa periode details', (tester) async {
    final api = SantriApi(
      origin: Uri.parse('https://example.invalid'),
      client: MockClient((req) async {
        if (req.url.path.endsWith('/me/status')) {
          return http.Response(
            jsonEncode({
              'data': {
                'masaAktif': {
                  'sisaBulanBerjalan': 4,
                  'dufahSekarangSistem': {'nama': "Duf'ah 95"},
                  'berakhirPadaDufahNama': "Duf'ah 99",
                },
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
    addTearDown(api.dispose);

    await tester.pumpWidget(
      app(
        Scaffold(
          body: FeaturePage(
            name: 'Akun',
            me: const {
              'santri': {'id': '001', 'nama': 'Ahmad', 'isAktif': true},
              'riwayat': [
                {
                  'programNama': 'Akbarnas',
                  'programKategori': 'REGULER',
                  'kelasNama': 'A',
                  'dufahNama': "Duf'ah 95",
                }
              ],
              'menu': {},
            },
            api: api,
            onChanged: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Masa periode'), 200);
    await tester.pumpAndSettle();

    expect(find.text('Masa periode'), findsOneWidget);
    expect(find.text('4 bulan tersisa'), findsOneWidget);
    expect(find.text("Duf'ah 95"), findsWidgets);
    expect(find.text("Duf'ah 99"), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });
}
