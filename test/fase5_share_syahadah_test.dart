import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sample_aplikasi/screens/quran_share_screen.dart';
import 'package:sample_aplikasi/siakad/api.dart';
import 'package:sample_aplikasi/siakad/features.dart';

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: '');
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('QuranShareScreen displays ayat, translation, ref, and controls',
      (tester) async {
    final remoteTpl = ShareAyatTemplate.fromJson({
      'id': 'tpl-1',
      'nama': 'Hijau Senja',
      'fontArab': 'Amiri',
      'fontArabFamily': 'Amiri',
      'fontTerjemah': 'Roboto',
      'fontTerjemahFamily': 'Roboto',
      'warnaTeks': '#FFFFFF',
      'warnaTerjemah': '#E5E7EB',
      'overlayGelap': 0.3,
    });
    final templates = [remoteTpl];

    await tester.pumpWidget(
      MaterialApp(
        home: QuranShareScreen(
          surah: 94,
          ayah: 5,
          arabicText: 'فَإِنَّ مَعَ الْعُسْرِ يُسْرًا',
          translationText: 'Maka sesungguhnya bersama kesulitan ada kemudahan.',
          initialTemplates: templates,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bagikan QS. Ash-Sharh:5'), findsOneWidget);
    expect(find.text('فَإِنَّ مَعَ الْعُسْرِ يُسْرًا'), findsOneWidget);
    expect(
      find.text('"Maka sesungguhnya bersama kesulitan ada kemudahan."'),
      findsOneWidget,
    );
    expect(find.text('QS. Ash-Sharh:5'), findsOneWidget);
    expect(find.text('Hijau Senja'), findsOneWidget);
    expect(find.text('Bagikan Gambar'), findsOneWidget);

    final controlsScrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    ).last;
    await tester.tap(find.text('Terjemahan'));
    await tester.pump();
    await tester.tap(find.text('Referensi'));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('Lebar Maksimal'),
      80,
      scrollable: controlsScrollable,
    );
    expect(find.text('Lebar Maksimal'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Atas'),
      80,
      scrollable: controlsScrollable,
    );
    await tester.tap(find.text('Atas'));
    await tester.pump();
    await tester.tap(find.text('Bawah'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Riwayat FeaturePage displays Transkrip, Syahadah, and Syahadah Baru',
      (tester) async {
    final me = {
      'user': {'id': 's1', 'nama': 'Ahmad', 'roles': []},
      'riwayat': [
        {
          'id': 'riw-1',
          'dufahNama': "Duf'ah 1",
          'programNama': 'Ibtida’i',
          'kelasNama': 'A',
          'statusKelulusan': 'LULUS',
          'average': 92,
          'canDownloadSyahadah': true,
          'canDownloadSyahadahOffline': true,
          'nilaiRows': [
            {
              'namaIndo': 'Nahwu',
              'nilaiUsbu1': 90,
              'nilaiUsbu2': 92,
              'nilaiNihai': 94,
              'skor': 92,
              'predikat': {'indo': 'Mumtaz'}
            }
          ],
        }
      ],
    };

    final api = SantriApi(
      origin: Uri.parse('https://example.test'),
      client: MockClient((req) async {
        return http.Response(jsonEncode(me), 200, headers: {
          'content-type': 'application/json',
        });
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: FeaturePage(
          name: 'Nilai',
          api: api,
          me: me,
          onChanged: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Unduh syahadah baru'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Lihat transkrip nilai'), findsOneWidget);
    expect(find.text('Lihat syahadah'), findsOneWidget);
    expect(find.text('Unduh syahadah baru'), findsOneWidget);
  });
}
