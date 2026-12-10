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
import 'package:sample_aplikasi/siakad/exam/keyboard.dart';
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
    await tester.tap(find.text('Kumpulkan Jawaban'));
    await tester.pumpAndSettle();

    expect(api.paths, contains('/api/santri/ujian/submit'));
    expect(find.text('Silakan tunggu hasil taqwim untuk melihat nilai.'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'ExamPage supports hybrid monitored mode (Opsi B) and redesigned UI',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('markaz/exam'),
      (call) async => call.method == 'end' ? null : 'monitored',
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
            'sesiId': 'monitored-1',
            'sisaWaktuDetik': 600,
            'mobileSync': false,
            'soal': [
              {
                'soalId': 'q1',
                'namaMapel': 'Nahwu',
                'tipeSoal': 'PG',
                'perintah': '<p>Pilih jawaban benar</p>',
                'pertanyaan': '<p>Apa tanda rafa?</p>',
                'opsiList': [
                  {'id': 'o1', 'teks': 'Dhommah'},
                  {'id': 'o2', 'teks': 'Fathah'},
                ],
              }
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nahwu'), findsOneWidget);
    expect(find.text('Pilihan Ganda'), findsOneWidget);
    expect(find.textContaining('Mode pengawasan aktif'), findsOneWidget);
    expect(find.text('Arah Pengerjaan · Pilihan Ganda'), findsOneWidget);

    await tester.tap(find.text('Dhommah'));
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();
    expect(api.paths, contains('/api/santri/ujian/jawab'));

    await tester.tap(find.text('Daftar soal'));
    await tester.pumpAndSettle();
    expect(find.text('Nahwu · Pilihan Ganda'), findsOneWidget);
    await tester.tap(find.text('1').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Selesaikan ujian'));
    await tester.pumpAndSettle();
    expect(find.text('Terjawab'), findsOneWidget);
    await tester.tap(find.text('Kumpulkan Jawaban'));
    await tester.pumpAndSettle();
    expect(api.paths, contains('/api/santri/ujian/submit'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('QuranReaderScreen supports fullscreen toggle and fixed page font',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(app(const QuranReaderScreen(initialPage: 3)));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(QuranReaderHeader), findsOneWidget);
    expect(find.byTooltip('Ukuran huruf'), findsNothing);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.byTooltip('Layar penuh'));
    await tester.pumpAndSettle();
    expect(find.byType(QuranReaderHeader), findsNothing);
    expect(find.byTooltip('Keluar layar penuh'), findsOneWidget);

    await tester.tap(find.byTooltip('Keluar layar penuh'));
    await tester.pumpAndSettle();
    expect(find.byType(QuranReaderHeader), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HomeScreen places prayer schedule right below welcome card without pengumuman list',
      (tester) async {
    await tester.pumpWidget(app(const HomeScreen(santriLoggedIn: true)));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(WelcomePanel), findsOneWidget);
    expect(find.byType(PrayerPanel), findsOneWidget);
    expect(find.byTooltip('Notifikasi'), findsOneWidget);
    expect(find.text('Pengumuman Terbaru'), findsNothing);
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

  testWidgets(
      'ExamKeyboard supports Pegon, Harokat Pegon, Indonesia, symbols 1/2-2/2 without height shift',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final kb = ExamKeyboardController();
    final textCtrl = TextEditingController();
    addTearDown(kb.dispose);
    addTearDown(textCtrl.dispose);

    await tester.pumpWidget(
      app(
        Scaffold(
          body: Column(
            children: [
              const Expanded(child: SizedBox()),
              ExamKeyboard(controller: kb),
            ],
          ),
        ),
      ),
    );
    kb.activate(textCtrl, (_) {});
    await tester.pumpAndSettle();

    final initialHeight = tester.getSize(find.byType(ExamKeyboard)).height;
    expect(find.text('العربية'), findsWidgets);
    expect(find.text('Pegon'), findsOneWidget);
    expect(find.text('Indonesia'), findsOneWidget);

    // Tekan tombol Arab, tinggi keyboard harus tetap sama (tidak naik-turun)
    final press = await tester.startGesture(tester.getCenter(find.text('ب')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.getSize(find.byType(ExamKeyboard)).height, initialHeight);
    await press.up();
    await tester.pumpAndSettle();
    expect(textCtrl.text, 'ب');

    // Mode Pegon + Harokat Pegon + simbol 1/2 <-> 2/2
    await tester.tap(find.text('Pegon').first);
    await tester.pumpAndSettle();
    expect(find.text('ڠ'), findsOneWidget);
    expect(find.text('Harokat'), findsOneWidget);

    await tester.tap(find.text('Harokat'));
    await tester.pumpAndSettle();
    expect(find.text('-ě'), findsOneWidget);

    await tester.tap(find.text('؟٣٢١'));
    await tester.pumpAndSettle();
    expect(find.text('١'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    await tester.tap(find.text('1/2'));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    expect(find.text('٪'), findsOneWidget);

    await tester.tap(find.text('Indonesia').first);
    await tester.pumpAndSettle();
    expect(find.text('q'), findsOneWidget);
  });

  testWidgets(
      'ExamPage keeps stable Y position on input and blocks manual submit when unanswered or doubtful',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('markaz/exam'),
      (call) async => call.method == 'begin'
          ? 'monitored'
          : call.method == 'active'
              ? true
              : null,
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
            'sesiId': 'block-1',
            'sisaWaktuDetik': 900,
            'mobileSync': false,
            'soal': [
              {
                'soalId': 'q1',
                'namaMapel': 'Shorof',
                'tipeSoal': 'ESSAY_ARAB',
                'pertanyaan': '<p>Tulis fiil madhi</p>',
              },
              {
                'soalId': 'q2',
                'namaMapel': 'Shorof',
                'tipeSoal': 'PG',
                'pertanyaan': '<p>Pilih jawaban</p>',
                'opsiList': [
                  {'id': 'o1', 'teks': 'Benar'},
                  {'id': 'o2', 'teks': 'Salah'},
                ],
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cardBefore = tester.getTopLeft(find.text('Tulis fiil madhi')).dy;
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ض'));
    await tester.pump();
    final cardAfterType = tester.getTopLeft(find.text('Tulis fiil madhi')).dy;
    expect(cardAfterType, cardBefore);
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();

    // Ke soal terakhir (q2 masih belum dijawab)
    await tester.tap(find.text('Selanjutnya'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Selesaikan ujian'));
    await tester.pumpAndSettle();
    expect(find.text('Ringkasan Ujian'), findsOneWidget);
    expect(find.text('Soal Belum Dijawab (1)'), findsOneWidget);
    expect(find.textContaining('Anda belum bisa mengumpulkan jawaban'),
        findsOneWidget);
    final submitBtnDisabled = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Kumpulkan Jawaban'),
    );
    expect(submitBtnDisabled.onPressed, isNull);

    // Tutup modal lalu jawab & tandai Ragu -> tetap diblokir
    await tester.tap(find.text('Kembali ke Soal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Benar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ragu'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Selesaikan ujian'));
    await tester.pumpAndSettle();
    expect(find.text('Soal Ragu-Ragu (1)'), findsOneWidget);
    final submitBtnRagu = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Kumpulkan Jawaban'),
    );
    expect(submitBtnRagu.onPressed, isNull);

    // Lepas ragu -> tombol Kumpulkan Jawaban aktif & berhasil submit
    await tester.tap(find.text('Kembali ke Soal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ragu'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Selesaikan ujian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kumpulkan Jawaban'));
    await tester.pumpAndSettle();

    expect(api.paths, contains('/api/santri/ujian/submit'));
    expect(find.text('Silakan tunggu hasil taqwim untuk melihat nilai.'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Tauzi exam locks screen, renders Qiraah without santri data, blocks incomplete submit, and shows score + key immediately',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final guardCalls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('markaz/exam'), (call) async {
      guardCalls.add(call.method);
      if (call.method == 'begin') return 'monitored';
      if (call.method == 'active') return true;
      return null;
    });

    final tauziApi = SantriApi(
      origin: Uri.parse('https://example.invalid'),
      client: MockClient((req) async {
        if (req.url.path == '/api/tauzi/autosave') {
          return http.Response(jsonEncode({'success': true}), 200);
        }
        if (req.url.path == '/api/tauzi/submit') {
          return http.Response(
              jsonEncode({'success': true, 'nilaiTahriri': 100}), 200);
        }
        if (req.url.path == '/api/tauzi/hasil') {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'peserta': {
                  'nama': 'Santri Rahasia',
                  'nis': '9999',
                  'program': 'Akbarnas'
                },
                'nilaiTahriri': 100,
                'breakdown': [
                  {
                    'id': 'tq1',
                    'urutan': 1,
                    'pertanyaan': '<p>Apa makna kata di teks?</p>',
                    'userAnswerId': 'tj1',
                    'isCorrect': true,
                    'qiraah': {
                      'judul': 'Qiraah Pertama',
                      'teks': '<p>نَصُّ القِرَاءَةِ</p>'
                    },
                    'jawabanList': [
                      {'id': 'tj1', 'teks': 'Benar sekali', 'isCorrect': true},
                      {'id': 'tj2', 'teks': 'Keliru', 'isCorrect': false},
                    ],
                  },
                ],
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 200);
      }),
    );
    addTearDown(tauziApi.dispose);

    await tester.pumpWidget(
      app(
        ExamPage(
          api: tauziApi,
          owner: '001',
          tauzi: true,
          data: const {
            'attemptId': 'att-qiraah',
            'peserta': {
              'nama': 'Santri Rahasia',
              'nis': '9999',
              'program': 'Akbarnas',
            },
            'soalList': [
              {
                'id': 'tq1',
                'qiraahId': 'qr1',
                'qiraahGroupPos': 1,
                'qiraahGroupTotal': 1,
                'qiraah': {'id': 'qr1', 'judul': 'Qiraah Pertama', 'teks': '<p>نَصُّ القِرَاءَةِ</p>'},
                'pertanyaan': '<p>Apa makna kata di teks?</p>',
                'jawabanList': [
                  {'id': 'tj1', 'teks': 'Benar sekali'},
                  {'id': 'tj2', 'teks': 'Keliru'},
                ],
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(guardCalls, contains('begin'));
    expect(guardCalls, contains('keepScreenOn'));
    expect(find.text('Ujian Berbasis Komputer'), findsOneWidget);
    expect(find.text('SOAL NOMOR 1 / 1'), findsOneWidget);
    expect(find.text('Qiraah Pertama'), findsOneWidget);
    expect(find.textContaining('Santri Rahasia'), findsNothing);
    expect(find.textContaining('9999'), findsNothing);

    // Belum dijawab -> tombol Kumpulkan Jawaban nonaktif
    await tester.tap(find.text('Selesai Ujian'));
    await tester.pumpAndSettle();
    expect(find.text('Soal Belum Dijawab (1)'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Kumpulkan Jawaban'))
          .onPressed,
      isNull,
    );

    await tester.tap(find.text('Kembali ke Soal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Benar sekali'));
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Selesai Ujian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kumpulkan Jawaban'));
    await tester.pumpAndSettle();

    expect(find.text('NILAI AKHIR'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(find.text('Kunci jawaban'), findsOneWidget);
    expect(find.textContaining('Santri Rahasia'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Tasmi page enables and disables keepScreenOn', (tester) async {
    final screenCalls = <bool>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('markaz/exam'), (call) async {
      if (call.method == 'keepScreenOn') {
        screenCalls.add(call.arguments['enabled'] == true);
      }
      return null;
    });
    final api = SantriApi(
      origin: Uri.parse('https://example.invalid'),
      client: MockClient((req) async => http.Response(
          jsonEncode({'isHufadz': false, 'items': [], 'total': 0}), 200)),
    );
    addTearDown(api.dispose);

    await tester.pumpWidget(
      app(
        Scaffold(
          body: FeaturePage(
            name: 'Tasmi’',
            me: const {'santri': {'id': '001', 'nama': 'Ahmad'}, 'riwayat': []},
            api: api,
            onChanged: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    expect(screenCalls, [true, false]);
  });
}
