import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sample_aplikasi/siakad/exam/review_page.dart';

import 'theme_flow_test.dart' show app;

void main() {
  setUpAll(() async {
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
    for (final (family, file) in [
      ('Roboto', 'Roboto-Regular.ttf'),
      ('Amiri', 'Amiri-Regular.ttf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/$file')))
          .load();
    }
  });

  test('isReviewRtlText mendeteksi arah Arab (RTL) vs Latin (LTR)', () {
    expect(isReviewRtlText('<p>ما معنى كلمة كتاب؟</p>'), isTrue);
    expect(isReviewRtlText('<p>Pilih jawaban yang tepat.</p>'), isFalse);
    expect(isReviewRtlText('Terjemahkan: ذَهَبَ الطَّالِبُ'), isFalse);
    expect(isReviewRtlText('ذَهَبَ الطَّالِبُ (Pergi)'), isTrue);
  });

  test('computeReviewQuestionScore menghitung poin & status esai wali kelas',
      () {
    final pgRight = computeReviewQuestionScore({
      'tipeSoal': 'PG',
      'bobot': 2,
      'isCorrect': true,
      'jawabanSantri': {'opsiId': 'o1'},
    });
    expect(pgRight.earned, 2);
    expect(pgRight.max, 2);
    expect(pgRight.waitingWaliKelas, isFalse);

    final tasrifPartial = computeReviewQuestionScore({
      'tipeSoal': 'TABEL_TASRIF',
      'bobot': 4,
      'dataTambahan': {
        'headers': ['الماضي', 'المضارع'],
        'rows': [
          {
            'label': 'هو',
            'cells': [
              {'value': 'كَتَبَ', 'isBlank': true},
              {'value': 'يَكْتُبُ', 'isBlank': true},
            ],
          },
        ],
      },
      'jawabanSantri': {
        'jawabanData': {
          // Jawaban pertama tanpa harakat tetap benar (1/2 * 4 = 2).
          'cells': {'0-0': 'كتب', '0-1': 'خطأ'},
        },
      },
    });
    expect(tasrifPartial.earned, 2);
    expect(tasrifPartial.max, 4);
    expect(tasrifPartial.waitingWaliKelas, isFalse);

    for (final tipe in ['ESSAY_PANJANG', 'ESSAY_SINGKAT']) {
      final essay = computeReviewQuestionScore({
        'tipeSoal': tipe,
        'bobot': 10,
        'skorEssay': 8,
        'jawabanSantri': {'jawabanTeks': 'Jawaban santri'},
      });
      expect(essay.waitingWaliKelas, isTrue);
      expect(essay.earned, isNull);
    }
  });

  testWidgets(
      'ExamReviewPage menampilkan soal, jawaban, kunci, poin, RTL tabel kanan-ke-kiri, menjodohkan terurut, dan esai',
      (t) async {
    t.view.physicalSize = const Size(390, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    final reviewData = {
      'paketNama': 'Ujian Usbu 1',
      'mapels': [
        {
          'namaMapel': 'Nahwu & Sharaf',
          'namaMapelArab': 'النحو والصرف',
          'groups': [
            {
              'tipeSoal': 'PG',
              'soalList': [
                {
                  'nomor': 1,
                  'tipeSoal': 'PG',
                  'bobot': 2,
                  'pertanyaan': '<p>Pilih arti kata <b>كتاب</b></p>',
                  'isCorrect': true,
                  'opsiList': [
                    {'id': 'a', 'teks': 'Buku', 'isCorrect': true},
                    {'id': 'b', 'teks': 'Pena', 'isCorrect': false},
                  ],
                  'jawabanSantri': {'opsiId': 'a'},
                },
              ],
            },
            {
              'tipeSoal': 'TABEL_TASRIF',
              'soalList': [
                {
                  'nomor': 2,
                  'tipeSoal': 'TABEL_TASRIF',
                  'bobot': 4,
                  'pertanyaan': '<p>أكمل جدول التصريف</p>',
                  'dataTambahan': {
                    'headers': ['الماضي', 'المضارع'],
                    'rows': [
                      {
                        'label': 'هو',
                        'cells': [
                          {'value': 'كَتَبَ', 'isBlank': true},
                          {'value': 'يَكْتُبُ', 'isBlank': false},
                        ],
                      },
                    ],
                  },
                  'jawabanSantri': {
                    'jawabanData': {
                      'cells': {'0-0': 'كتب'},
                    },
                  },
                },
              ],
            },
            {
              'tipeSoal': 'MENJODOHKAN',
              'soalList': [
                {
                  'nomor': 3,
                  'tipeSoal': 'MENJODOHKAN',
                  'bobot': 2,
                  'pertanyaan': '<p>Pasangkan kata berikut</p>',
                  'dataTambahan': {
                    'lefts': ['Pertama', 'Kedua'],
                    'rights': ['Satu', 'Dua'],
                  },
                  'jawabanSantri': {
                    'jawabanData': {
                      // Urutan klik terbalik, tampilan review tetap Pertama lalu Kedua.
                      'pairs': [
                        {'left': 'Kedua', 'right': 'Dua'},
                        {'left': 'Pertama', 'right': 'Satu'},
                      ],
                    },
                  },
                },
              ],
            },
            {
              'tipeSoal': 'ESSAY_SINGKAT',
              'soalList': [
                {
                  'nomor': 4,
                  'tipeSoal': 'ESSAY_SINGKAT',
                  'bobot': 5,
                  'pertanyaan': '<p>Sebutkan rukun kalam!</p>',
                  'kunciJawaban': 'Lafadz, Murakkab, Mufid, Bil Wadh-i',
                  'jawabanSantri': {'jawabanTeks': 'Lafadz, Murakkab, Mufid'},
                },
              ],
            },
            {
              'tipeSoal': 'ESSAY_PANJANG',
              'soalList': [
                {
                  'nomor': 5,
                  'tipeSoal': 'ESSAY_PANJANG',
                  'bobot': 10,
                  'pertanyaan': '<p>Jelaskan pembagian isim!</p>',
                  'kunciJawaban': 'Isim Mufrad, Mutsanna, Jamak',
                  'jawabanSantri': {'jawabanTeks': 'Penjelasan isim lengkap'},
                },
              ],
            },
          ],
        },
        {
          'namaMapel': 'Fiqih',
          'namaMapelArab': 'الفقه',
          'groups': [
            {
              'tipeSoal': 'PG',
              'soalList': [
                {
                  'nomor': 1,
                  'tipeSoal': 'PG',
                  'bobot': 2,
                  'pertanyaan': '<p>Soal Fiqih 1</p>',
                  'isCorrect': false,
                  'opsiList': [
                    {'id': 'f1', 'teks': 'Benar', 'isCorrect': true},
                    {'id': 'f2', 'teks': 'Salah', 'isCorrect': false},
                  ],
                  'jawabanSantri': {'opsiId': 'f2'},
                },
              ],
            },
          ],
        },
      ],
    };

    await t.pumpWidget(app(ExamReviewPage(
      data: reviewData,
      apiOrigin: Uri.parse('https://example.invalid'),
    )));
    await t.pumpAndSettle();

    expect(find.text('Ujian Usbu 1'), findsOneWidget);
    expect(find.text('Poin: 2 / 2'), findsOneWidget);

    // Gulir ke TABEL_TASRIF dan verifikasi kolom RTL (kanan ke kiri).
    await t.scrollUntilVisible(find.text('الماضي').first, 200,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    final labelRight = t.getTopLeft(find.text('الصيغة').first).dx;
    final col0X = t.getTopLeft(find.text('الماضي').first).dx;
    final col1X = t.getTopLeft(find.text('المضارع').first).dx;
    expect(labelRight, greaterThan(col0X));
    expect(col0X, greaterThan(col1X));

    // Gulir ke MENJODOHKAN dan pastikan urutan Pertama muncul di atas Kedua.
    await t.scrollUntilVisible(find.text('Pasangkan kata berikut'), 200,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    final pertamaY = t.getTopLeft(find.text('Pertama').first).dy;
    final keduaY = t.getTopLeft(find.text('Kedua').first).dy;
    expect(pertamaY, lessThan(keduaY));

    // Gulir ke ESSAY_SINGKAT & ESSAY_PANJANG.
    await t.scrollUntilVisible(find.text('Jelaskan pembagian isim!'), 220,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    expect(find.text('Menunggu dikoreksi wali kelas'), findsNWidgets(2));
    expect(find.text('Lafadz, Murakkab, Mufid'), findsOneWidget);
    expect(find.text('Lafadz, Murakkab, Mufid, Bil Wadh-i'), findsOneWidget);
    expect(find.text('Penjelasan isim lengkap'), findsOneWidget);
    expect(find.text('Isim Mufrad, Mutsanna, Jamak'), findsOneWidget);

    // Pindah tab mapel Fiqih.
    await t.scrollUntilVisible(find.text('Fiqih'), -300,
        scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Fiqih'));
    await t.pumpAndSettle();
    expect(find.text('Soal Fiqih 1'), findsOneWidget);
    expect(find.text('Poin: 0 / 2'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('ExamReviewPage muat rapi di layar sempit 320dp dengan teks 200%',
      (t) async {
    t.view.physicalSize = const Size(320, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    await t.pumpWidget(app(
      ExamReviewPage(
        data: const {
          'paketNama': 'Ujian Usbu',
          'mapels': [
            {
              'namaMapel': 'Sharaf',
              'groups': [
                {
                  'tipeSoal': 'ESSAY_PANJANG',
                  'soalList': [
                    {
                      'nomor': 1,
                      'tipeSoal': 'ESSAY_PANJANG',
                      'bobot': 10,
                      'pertanyaan': '<p>Jelaskan wazan tsulatsi mujarrad!</p>',
                      'kunciJawaban': 'Ada enam bab wazan.',
                      'jawabanSantri': {'jawabanTeks': 'Enam bab.'},
                    },
                  ],
                },
              ],
            },
          ],
        },
        apiOrigin: Uri.parse('https://example.invalid'),
      ),
      scale: 2,
    ));
    await t.pumpAndSettle();

    expect(find.text('Menunggu dikoreksi wali kelas'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
