import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sample_aplikasi/screens/quran_screen.dart';
import 'package:sample_aplikasi/services/feature_guide_service.dart';
import 'package:sample_aplikasi/services/quran_audio_service.dart';
import 'package:sample_aplikasi/services/quran_reading_service.dart';
import 'theme_flow_test.dart' show app;

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: '');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FeatureGuideService.markAllSeen();
  });

  test('QuranReadingService defaults to white paper and persists history/prefs',
      () async {
    final prefs = await QuranReadingService.getPrefs();
    expect(prefs['paperTheme'], QuranReadingService.paperWhite);
    expect(prefs['showTranslation'], isTrue);
    expect(prefs['showTransliteration'], isTrue);
    expect(prefs['qariCode'], '05');

    await QuranReadingService.updatePref('showTranslation', false);
    await QuranReadingService.updatePref(
        'paperTheme', QuranReadingService.paperCream);
    final updated = await QuranReadingService.getPrefs();
    expect(updated['showTranslation'], isFalse);
    expect(updated['paperTheme'], QuranReadingService.paperCream);
    expect(updated['readerDark'], isFalse);

    await QuranReadingService.recordHistory(
      surah: 2,
      ayah: 5,
      page: 2,
      mode: QuranReadingService.modePage,
    );
    final history = await QuranReadingService.getHistory();
    expect(history, hasLength(1));
    expect(history.first['surah'], 2);

    final added = await QuranReadingService.addBookmark(
      surah: 2,
      ayah: 5,
      page: 2,
      mode: QuranReadingService.modePage,
    );
    expect(added, isTrue);
    expect(
      await QuranReadingService.isBookmarked(surah: 2, ayah: 5, page: 2),
      isTrue,
    );
  });

  test('QuranAudioService builds valid equran CDN URLs', () {
    expect(
      QuranAudioService.ayahAudioUrl(2, 255, '05'),
      'https://cdn.equran.id/audio-partial/Misyari-Rasyid-Al-Afasi/002255.mp3',
    );
  });

  testWidgets('QuranScreen Juz tab shows Arabic opening words without star-only',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(const QuranScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Juz'));
    await tester.pumpAndSettle();

    expect(find.text('Juz 1'), findsOneWidget);
    expect(find.text('۞'), findsNothing);
  });
}
