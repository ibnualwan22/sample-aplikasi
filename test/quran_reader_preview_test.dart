import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sample_aplikasi/screens/quran_reader_screen.dart';
import 'package:sample_aplikasi/services/quran_reading_service.dart';
import 'package:sample_aplikasi/theme/markaz_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Font paket qcf_quran_lite — nama family HARUS memakai namespace paket,
/// sama seperti yang dipakai TextStyle(package: 'qcf_quran_lite') di
/// dalam paket. Tanpa ini, glif Arab jadi kotak di golden.
Future<void> _loadPackageFonts() async {
  const fonts = {
    'packages/qcf_quran_lite/hafs':
        'packages/qcf_quran_lite/assets/fonts/HafsSmart_08.ttf',
    'packages/qcf_quran_lite/uthmanic_hafs':
        'packages/qcf_quran_lite/assets/fonts/uthmanic_hafs.ttf',
    'packages/qcf_quran_lite/arsura':
        'packages/qcf_quran_lite/assets/fonts/arsura.ttf',
    'packages/qcf_quran_lite/QCF4_BSML':
        'packages/qcf_quran_lite/assets/fonts/QCF4_BSML/QCF4_BSML.ttf',
  };
  for (final entry in fonts.entries) {
    final loader = FontLoader(entry.key)
      ..addFont(rootBundle.load(entry.value));
    await loader.load();
  }
}

/// Roboto dari aset aplikasi (sudah dibundel aplikasi) — HANYA untuk tes.
/// MaterialIcons dari SDK Flutter (ikut uses-material-design di aplikasi,
/// tapi tidak tersedia sebagai aset pubspec di tes). Tanpa keduanya,
/// teks header dan ikon jadi kotak di golden.
Future<void> _loadUiFonts() async {
  final roboto = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
  await roboto.load();

  const dir =
      '/home/hatch/workspace/flutter-build/flutter/bin/cache/artifacts/material_fonts';
  final icons = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(
        (await File('$dir/MaterialIcons-Regular.otf').readAsBytes())
            .buffer
            .asByteData(),
      ),
    );
  await icons.load();
}

Future<void> _pumpReader(
  WidgetTester tester,
  int page, {
  bool dark = false,
}) async {
  tester.view.physicalSize = const Size(780, 1688); // 390x844 logis @ DPR 2
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  // Tema terang/gelap reader dibaca dari preferensi tersimpan.
  await QuranReadingService.updatePref('readerDark', dark);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: markazTheme(),
      home: QuranReaderScreen(initialPage: page),
    ),
  );
  // Beri waktu font QCF + data halaman + preferensi dimuat.
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await _loadPackageFonts();
    await _loadUiFonts();
  });

  testWidgets('reader halaman 2 terang', (tester) async {
    await _pumpReader(tester, 2);
    await expectLater(
      find.byType(QuranReaderScreen),
      matchesGoldenFile('goldens/quran_reader_page2_light.png'),
    );
  });

  testWidgets('reader halaman 3 terang', (tester) async {
    await _pumpReader(tester, 3);
    await expectLater(
      find.byType(QuranReaderScreen),
      matchesGoldenFile('goldens/quran_reader_page3_light.png'),
    );
  });

  testWidgets('reader halaman 3 gelap', (tester) async {
    await _pumpReader(tester, 3, dark: true);
    await expectLater(
      find.byType(QuranReaderScreen),
      matchesGoldenFile('goldens/quran_reader_page3_dark.png'),
    );
  });
}
