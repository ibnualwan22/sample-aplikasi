import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sample_aplikasi/siakad/api.dart';
import 'package:sample_aplikasi/siakad/exam.dart';
import 'package:sample_aplikasi/siakad/exam/keyboard.dart';
import 'package:sample_aplikasi/siakad/features.dart';
import 'theme_flow_test.dart' show app;
import 'widget_test.dart' show DemoApi;

class _Fase3Api extends DemoApi {
  @override
  Future<dynamic> call(String path, {String method = 'GET', Json? body}) async {
    if (path == '/api/santri/me/daftar-ulang') {
      return {'data': {'pending': null}};
    }
    if (path == '/api/santri/me/status') {
      return {
        'data': {
          'masaAktif': {'sisaBulanBerjalan': 0, 'sisaKoutaBulan': 0},
          'logikaSistem': {'klaimTersedia': false, 'butuhDaftarUlang': true},
        },
        'meta': {
          'informasiPendaftaranBuka': {'nama': "Duf'ah 96"},
          'programTersedia': [
            {
              'id': 'z1',
              'nama': 'Zuhri Reguler',
              'kategoriProgram': 'REGULER',
              'durasiBulan': 1,
              'durasiBulanFormatted': '1 bulan',
              'tglProgramFormatted': '10 Jan',
              'harga': 1200000,
              'hargaFormatted': 'Rp 1.200.000',
            },
            {
              'id': 'a1',
              'nama': 'Akbarnas Turats',
              'kategoriProgram': 'TURATS',
              'durasiBulan': 2,
              'durasiBulanFormatted': '2 bulan',
              'tglProgramFormatted': '10 Jan',
              'harga': 2300000,
              'hargaFormatted': 'Rp 2.300.000',
            },
          ],
        },
      };
    }
    if (path == '/api/santri/me/tauzi') {
      return {
        'riwayat': {
          'program': {'nama_indo': 'I’dad Tsani'}
        },
        'programs': [
          {'id': 'p2', 'nama_indo': 'Ziyadah'},
          {'id': 'p1', 'nama_indo': 'Akbarnas'},
        ],
      };
    }
    if (path == '/api/tauzi/hasil') {
      return {
        'peserta': {'nama': 'Ahmad', 'nis': '001', 'program': 'Akbarnas'},
        'nilaiTahriri': 50,
        'breakdown': [
          {
            'id': 's1',
            'pertanyaan': 'Pilih isim',
            'userAnswerId': 'j2',
            'isCorrect': false,
            'jawabanList': [
              {'id': 'j1', 'teks': 'كِتَابٌ', 'isCorrect': true},
              {'id': 'j2', 'teks': 'يَكْتُبُ', 'isCorrect': false},
            ],
          }
        ],
      };
    }
    return super.call(path, method: method, body: body);
  }
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: '');
    await initializeDateFormatting('id_ID');
  });

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('markaz/exam'),
      (call) async => call.method == 'begin'
          ? 'monitored'
          : call.method == 'active'
              ? true
              : null,
    );
  });

  testWidgets('Daftar Ulang filters by lembaga and sorts programs alphabetically',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _Fase3Api();
    addTearDown(api.dispose);
    await tester.pumpWidget(app(Scaffold(
      body: FeaturePage(
        name: 'Daftar ulang',
        me: const {
          'santri': {'id': '001', 'nama': 'Ahmad'},
          'riwayat': []
        },
        api: api,
        onChanged: () async {},
      ),
    )));
    await tester.pumpAndSettle();

    expect(find.text('Akbarnas Turats'), findsOneWidget);
    expect(find.text('Zuhri Reguler'), findsOneWidget);
    final akbarnasY = tester.getTopLeft(find.text('Akbarnas Turats')).dy;
    final zuhriY = tester.getTopLeft(find.text('Zuhri Reguler')).dy;
    expect(akbarnasY, lessThan(zuhriY));

    final turatsChip = find.widgetWithText(ChoiceChip, 'Turats');
    await tester.ensureVisible(turatsChip);
    await tester.tap(turatsChip);
    await tester.pumpAndSettle();
    expect(find.text('Akbarnas Turats'), findsOneWidget);
    expect(find.text('Zuhri Reguler'), findsNothing);
  });

  testWidgets('Tauzi exam hides Arabic keyboard and shows question navigator',
      (tester) async {
    final api = _Fase3Api();
    addTearDown(api.dispose);
    await tester.pumpWidget(app(ExamPage(
      api: api,
      tauzi: true,
      owner: '001',
      data: const {
        'attemptId': 'att1',
        'soalList': [
          {
            'id': 'q1',
            'pertanyaan': 'Soal satu',
            'jawabanList': [
              {'id': 'o1', 'teks': 'Opsi A'},
              {'id': 'o2', 'teks': 'Opsi B'},
            ],
          },
          {
            'id': 'q2',
            'pertanyaan': 'Soal dua',
            'jawabanList': [
              {'id': 'o3', 'teks': 'Opsi C'},
            ],
          },
        ],
      },
    )));
    await tester.pumpAndSettle();

    expect(find.byType(ExamKeyboard), findsNothing);
    expect(find.text('Ujian Berbasis Komputer'), findsOneWidget);
    expect(find.text('SOAL NOMOR 1 / 2'), findsOneWidget);
    expect(find.text('Terjawab 0/2 · Tersimpan di server'), findsOneWidget);
    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    expect(find.text('Navigasi Soal'), findsOneWidget);
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.text('SOAL NOMOR 2 / 2'), findsOneWidget);
  });

  testWidgets('Tauzi hasil shows answer key and user answer', (tester) async {
    final api = _Fase3Api();
    addTearDown(api.dispose);
    await tester.pumpWidget(app(Scaffold(
      body: FeaturePage(
        name: 'Tauzi’ Fushul',
        me: const {
          'santri': {'id': '001', 'nama': 'Ahmad'},
          'riwayat': []
        },
        api: api,
        onChanged: () async {},
      ),
    )));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Hasil tes penempatan'));
    await tester.tap(find.text('Hasil tes penempatan'));
    await tester.pumpAndSettle();

    expect(find.text('Kunci jawaban'), findsOneWidget);
    expect(find.text('Jawaban Anda'), findsOneWidget);
  });
}
