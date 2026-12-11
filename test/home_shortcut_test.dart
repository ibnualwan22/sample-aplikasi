import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sample_aplikasi/screens/home_screen.dart';
import 'package:sample_aplikasi/services/feature_guide_service.dart';
import 'package:sample_aplikasi/services/home_shortcut_service.dart';
import 'package:sample_aplikasi/siakad/api.dart';
import 'package:sample_aplikasi/siakad/catalog.dart';
import 'package:sample_aplikasi/siakad/features.dart';
import 'package:sample_aplikasi/widgets/markaz_components.dart';
import 'theme_flow_test.dart' show app;
import 'widget_test.dart' show DemoApi;

class _UjianTokenApi extends DemoApi {
  String? startedPaketId;
  String? startedKodeAkses;

  @override
  Future<dynamic> call(String path, {String method = 'GET', Json? body}) async {
    if (path == '/api/santri/ujian') {
      return [
        {
          'id': 'pak-1',
          'nama': 'Usbu 1 Nahwu',
          'status': 'BELUM_MULAI',
          'jumlahSoal': 10,
          'durasiMenit': 30,
        },
      ];
    }
    if (path == '/api/santri/ujian/mobile-sync') {
      return {'protocol': 1};
    }
    if (path == '/api/santri/ujian/start') {
      startedPaketId = body?['paketId']?.toString();
      startedKodeAkses = body?['kodeAkses']?.toString();
      throw const PortalError('Kode diuji');
    }
    return super.call(path, method: method, body: body);
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    dotenv.testLoad(fileInput: 'SIAKAD_URL=https://siakad.test\n');
  });

  group('HomeShortcutService', () {
    test('defaults to Tafsir, Denah Sakan, Hasil Tes when nothing is saved',
        () async {
      SharedPreferences.setMockInitialValues({});
      final ids = await HomeShortcutService.loadSelectedIds();
      expect(ids, ['tafsir', 'denah_sakan', 'hasil_tes']);
    });

    test('persists custom selection, order, and resets back to defaults',
        () async {
      SharedPreferences.setMockInitialValues({});
      final saved = await HomeShortcutService.saveSelectedIds(
          ['ujian_usbui', 'nilai', 'ujian_usbui', 'unknown_id', 'tafsir']);
      expect(saved, ['ujian_usbui', 'nilai', 'tafsir']);

      final reloaded = await HomeShortcutService.loadSelectedIds();
      expect(reloaded, ['ujian_usbui', 'nilai', 'tafsir']);

      final reset = await HomeShortcutService.resetToDefault();
      expect(reset, ['tafsir', 'denah_sakan', 'hasil_tes']);
    });

    test('allows empty custom list while keeping top 4 menus separate',
        () async {
      SharedPreferences.setMockInitialValues({});
      await HomeShortcutService.saveSelectedIds([]);
      final reloaded = await HomeShortcutService.loadSelectedIds();
      expect(reloaded, isEmpty);
    });

    test('filters role-gated SIAKAD shortcuts and adapts Pemilihan OSIM label',
        () {
      final hufadzAndTurats = <String, dynamic>{
        'santri': {'id': 's1', 'isAktif': true},
        'menu': {
          'isHufadz': true,
          'isTurats': true,
          'isQismUbudiyah': false,
        },
      };

      final available =
          HomeShortcutService.availableShortcutsFor(hufadzAndTurats);
      final ids = available.map((e) => e.id).toSet();
      expect(ids, contains('tasmi'));
      expect(ids, contains('qr_saya'));
      expect(ids, contains('ujian_usbui'));
      expect(ids, isNot(contains('qism_ubudiyah')));

      final pemilihan = HomeShortcutService.byId('pemilihan')!;
      expect(HomeShortcutService.resolveLabel(pemilihan, hufadzAndTurats),
          'Pemilihan OSIM');
    });
  });

  group('HomeScreen shortcut customizer UI', () {
    testWidgets(
        'keeps top 4 fixed and allows customizing content & order of remaining shortcuts',
        (t) async {
      SharedPreferences.setMockInitialValues({});
      String? openedFeature;
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 2000);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);

      await t.pumpWidget(app(HomeScreen(
        santriLoggedIn: true,
        onOpenFeature: (f) => openedFeature = f,
      )));
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));

      List<String> gridLabels() => t
          .widgetList<FeatureCard>(find.byType(FeatureCard))
          .map((c) => c.label)
          .toList();

      expect(gridLabels(), [
        'Daftar Ulang',
        'Artikel',
        'Jadwal Salat',
        'Kiblat',
        'Tafsir',
        'Denah Sakan',
        'Hasil Tes',
      ]);

      await t.ensureVisible(find.text('Atur'));
      await t.tap(find.text('Atur'));
      await t.pumpAndSettle();

      // Top 4 fixed menus are explained and cannot be removed.
      expect(find.text('Atur pintasan beranda'), findsOneWidget);

      // Remove Denah Sakan from active shortcuts.
      await t.tap(find.byTooltip('Hapus Denah Sakan'));
      await t.pumpAndSettle();

      // Add Ujian Usbu'i from SIAKAD & layanan pool.
      final ujianTooltip = find.byTooltip("Tambah Ujian Usbu'i");
      await t.scrollUntilVisible(
        ujianTooltip,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await t.tap(ujianTooltip);
      await t.pumpAndSettle();

      // Move Ujian Usbu'i up to top of customizable list.
      for (var i = 0; i < 2; i++) {
        final upTooltip = find.byTooltip("Naikkan urutan Ujian Usbu'i");
        await t.scrollUntilVisible(
          upTooltip,
          -200,
          scrollable: find.byType(Scrollable).last,
        );
        await t.tap(upTooltip);
        await t.pumpAndSettle();
      }

      await t.tap(find.text('Simpan'));
      await t.pumpAndSettle();

      // Top 4 remain untouched at indices 0..3; remaining order matches customization.
      expect(gridLabels(), [
        'Daftar Ulang',
        'Artikel',
        'Jadwal Salat',
        'Kiblat',
        "Ujian Usbu'i",
        'Tafsir',
        'Hasil Tes',
      ]);

      // Persisted into SharedPreferences.
      expect(await HomeShortcutService.loadSelectedIds(),
          ['ujian_usbui', 'tafsir', 'hasil_tes']);

      // Tapping custom SIAKAD shortcut opens that exact feature.
      await t.ensureVisible(find.text("Ujian Usbu'i"));
      await t.tap(find.text("Ujian Usbu'i"));
      await t.pump();
      expect(openedFeature, "Ujian Usbu'i");
    });
  });

  group("Ujian Usbu'i naming & numeric token input", () {
    test('catalog labels exam feature clearly as Ujian Usbu\'i', () {
      expect(features.any((f) => f.title == "Ujian Usbu'i"), isTrue);
    });

    testWidgets(
        "FeaturePage displays Ujian Usbu'i and enforces digits-only token input",
        (t) async {
      SharedPreferences.setMockInitialValues({});
      await FeatureGuideService.markAllSeen();
      final api = _UjianTokenApi();
      addTearDown(api.dispose);
      await t.pumpWidget(app(Scaffold(
        body: FeaturePage(
          name: "Ujian Usbu'i",
          me: const {
            'santri': {'id': 's1', 'nama': 'Ahmad'},
          },
          api: api,
          onChanged: () async {},
        ),
      )));
      await t.pumpAndSettle();

      expect(find.text("Ujian Usbu'i"), findsOneWidget);
      await t.tap(find.text('Mulai ujian'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));

      expect(find.text('Kode akses ujian'), findsWidgets);
      final field = t.widget<TextField>(find.byType(TextField));
      expect(field.keyboardType, TextInputType.number);

      // Non-digits should be stripped by FilteringTextInputFormatter.digitsOnly.
      await t.enterText(find.byType(TextField), 'ab12cd34!');
      await t.pump();
      await t.tap(find.text('Lanjutkan'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));

      expect(api.startedPaketId, 'pak-1');
      expect(api.startedKodeAkses, '1234');
    });
  });
}
