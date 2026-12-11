import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sample_aplikasi/services/app_update_service.dart';
import 'theme_flow_test.dart' show app;

void main() {
  setUp(() {
    AppUpdateService.resetSessionCheckForTest();
  });

  group('AppUpdateService.evaluateVersionPolicy', () {
    test('returns required when installed build is below minVersionCode and forceUpdate is true', () {
      final decision = AppUpdateService.evaluateVersionPolicy(11, {
        'minVersionCode': 12,
        'latestVersionCode': 12,
        'forceUpdate': true,
        'message': 'Wajib update sebelum Ujian Usbu\'i.',
      });

      expect(decision.need, AppUpdateNeed.required);
      expect(decision.message, 'Wajib update sebelum Ujian Usbu\'i.');
      expect(decision.storeUrl, AppUpdateService.defaultPlayStoreUrl);
    });

    test('never loops when user has already updated to minVersionCode or higher', () {
      final exact = AppUpdateService.evaluateVersionPolicy(12, {
        'minVersionCode': 12,
        'latestVersionCode': 12,
        'forceUpdate': true,
      });
      expect(exact.need, AppUpdateNeed.none);

      final newer = AppUpdateService.evaluateVersionPolicy(13, {
        'minVersionCode': 12,
        'latestVersionCode': 12,
        'forceUpdate': true,
      });
      expect(newer.need, AppUpdateNeed.none);
    });

    test('returns optional when installed >= minVersionCode but < latestVersionCode', () {
      final decision = AppUpdateService.evaluateVersionPolicy(12, {
        'minVersionCode': 12,
        'latestVersionCode': 13,
        'forceUpdate': true,
      });

      expect(decision.need, AppUpdateNeed.optional);
    });

    test('handles forceUpdate=false even when below minVersionCode as optional', () {
      final decision = AppUpdateService.evaluateVersionPolicy(11, {
        'minVersionCode': 12,
        'latestVersionCode': 12,
        'forceUpdate': false,
      });

      expect(decision.need, AppUpdateNeed.optional);
    });
  });

  group('AppUpdateService dialogs', () {
    testWidgets('shows non-dismissible dialog for required update and none once updated', (t) async {
      await t.pumpWidget(app(Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              AppUpdateService.checkAndPromptIfNeeded(
                context,
                installedOverride: const InstalledAppInfo(
                  versionCode: 11,
                  versionName: '1.0.8',
                  packageName: 'site.markazarabiyah.siakad',
                ),
                serverPolicyOverride: {
                  'minVersionCode': 12,
                  'latestVersionCode': 12,
                  'forceUpdate': true,
                  'message': 'Update dulu ya.',
                },
                skipPlayStoreCheck: true,
              );
            },
            child: const Text('Cek update'),
          ),
        ),
      )));

      await t.tap(find.text('Cek update'));
      await t.pumpAndSettle();

      expect(find.text('Pembaruan Wajib'), findsOneWidget);
      expect(find.text('Update dulu ya.'), findsOneWidget);
      expect(find.text('Update di Play Store'), findsOneWidget);
      expect(find.text('Nanti'), findsNothing);

      // Verify barrier cannot be dismissed by tapping outside.
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(find.text('Pembaruan Wajib'), findsOneWidget);
    });

    testWidgets('shows dismissible optional dialog with Nanti button', (t) async {
      await t.pumpWidget(app(Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              AppUpdateService.checkAndPromptIfNeeded(
                context,
                installedOverride: const InstalledAppInfo(
                  versionCode: 12,
                  versionName: '1.1.0',
                  packageName: 'site.markazarabiyah.siakad',
                ),
                serverPolicyOverride: {
                  'minVersionCode': 12,
                  'latestVersionCode': 13,
                  'forceUpdate': true,
                },
                skipPlayStoreCheck: true,
              );
            },
            child: const Text('Cek update opsional'),
          ),
        ),
      )));

      await t.tap(find.text('Cek update opsional'));
      await t.pumpAndSettle();

      expect(find.text('Pembaruan Tersedia'), findsOneWidget);
      expect(find.text('Nanti'), findsOneWidget);

      await t.tap(find.text('Nanti'));
      await t.pumpAndSettle();
      expect(find.text('Pembaruan Tersedia'), findsNothing);
    });
  });
}
