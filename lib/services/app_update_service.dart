import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../theme/markaz_theme.dart';
import '../widgets/markaz_components.dart';

enum AppUpdateNeed { none, optional, required }

class AppUpdateDecision {
  const AppUpdateDecision({
    required this.need,
    required this.installedVersionCode,
    required this.minVersionCode,
    required this.latestVersionCode,
    required this.message,
    required this.storeUrl,
  });

  final AppUpdateNeed need;
  final int installedVersionCode;
  final int minVersionCode;
  final int latestVersionCode;
  final String message;
  final String storeUrl;
}

class InstalledAppInfo {
  const InstalledAppInfo({
    required this.versionCode,
    required this.versionName,
    required this.packageName,
  });

  final int versionCode;
  final String versionName;
  final String packageName;
}

class AppUpdateService {
  AppUpdateService._();

  static const String defaultPlayStoreUrl =
      'https://play.google.com/store/apps/details?id=site.markazarabiyah.siakad';
  static const MethodChannel _appInfoChannel = MethodChannel('markaz/app_info');

  static bool _checkedOptionalThisSession = false;

  static void resetSessionCheckForTest() {
    _checkedOptionalThisSession = false;
  }

  static int _asInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim()) ?? 0;
    return 0;
  }

  /// Evaluasi kebijakan versi server terhadap [installedVersionCode] asli APK.
  /// Menggunakan perbandingan integer `versionCode` agar tidak pernah terjadi
  /// kesalahan urutan string atau loop setelah pengguna memperbarui aplikasi.
  static AppUpdateDecision evaluateVersionPolicy(
    int installedVersionCode,
    Map<String, dynamic> serverJson,
  ) {
    final storeUrlRaw = serverJson['storeUrl']?.toString().trim() ?? '';
    final storeUrl =
        storeUrlRaw.isNotEmpty ? storeUrlRaw : defaultPlayStoreUrl;
    final messageRaw = serverJson['message']?.toString().trim() ?? '';
    final minCode = _asInt(serverJson['minVersionCode']);
    final latestCode = _asInt(serverJson['latestVersionCode']);
    final forceFlag = serverJson['forceUpdate'];
    final forceUpdate = forceFlag is bool ? forceFlag : true;

    if (installedVersionCode <= 0) {
      return AppUpdateDecision(
        need: AppUpdateNeed.none,
        installedVersionCode: installedVersionCode,
        minVersionCode: minCode,
        latestVersionCode: latestCode,
        message: messageRaw,
        storeUrl: storeUrl,
      );
    }

    if (minCode > 0 && installedVersionCode < minCode) {
      return AppUpdateDecision(
        need: forceUpdate ? AppUpdateNeed.required : AppUpdateNeed.optional,
        installedVersionCode: installedVersionCode,
        minVersionCode: minCode,
        latestVersionCode: latestCode,
        message: messageRaw.isNotEmpty
            ? messageRaw
            : 'Versi aplikasi Anda sudah usang. Mohon perbarui melalui Play Store untuk melanjutkan.',
        storeUrl: storeUrl,
      );
    }

    if (latestCode > 0 && installedVersionCode < latestCode) {
      return AppUpdateDecision(
        need: AppUpdateNeed.optional,
        installedVersionCode: installedVersionCode,
        minVersionCode: minCode,
        latestVersionCode: latestCode,
        message: messageRaw.isNotEmpty
            ? messageRaw
            : 'Versi terbaru aplikasi sudah tersedia di Play Store.',
        storeUrl: storeUrl,
      );
    }

    return AppUpdateDecision(
      need: AppUpdateNeed.none,
      installedVersionCode: installedVersionCode,
      minVersionCode: minCode,
      latestVersionCode: latestCode,
      message: messageRaw,
      storeUrl: storeUrl,
    );
  }

  static Future<InstalledAppInfo?> getInstalledAppInfo() async {
    try {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        return null;
      }
      final raw = await _appInfoChannel.invokeMapMethod<String, dynamic>(
        'getInfo',
      );
      if (raw == null) return null;
      final code = _asInt(raw['versionCode']);
      if (code <= 0) return null;
      return InstalledAppInfo(
        versionCode: code,
        versionName: raw['versionName']?.toString() ?? '',
        packageName: raw['packageName']?.toString() ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> fetchServerVersionPolicy({
    http.Client? client,
  }) async {
    try {
      final base = AppConfig.siakadApiBaseUrl.replaceAll(RegExp(r'/+$'), '');
      final uri = Uri.parse('$base/mobile/app-version');
      final httpClient = client ?? http.Client();
      try {
        final response = await httpClient.get(
          uri,
          headers: const {
            'Accept': 'application/json',
            'Cache-Control': 'no-cache, no-store',
          },
        ).timeout(const Duration(seconds: 4));
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) {
            return decoded;
          }
        }
      } finally {
        if (client == null) httpClient.close();
      }
    } catch (_) {
      // Aman diabaikan bila endpoint backend belum dibuat atau offline.
    }
    return null;
  }

  /// Jalankan pengecekan Play Store In-App Update + endpoint versi SIAKAD.
  /// Mengembalikan `true` jika dialog update ditampilkan agar dialog pengantar
  /// lain tidak menumpuk.
  static Future<bool> checkAndPromptIfNeeded(
    BuildContext context, {
    InstalledAppInfo? installedOverride,
    Map<String, dynamic>? serverPolicyOverride,
    bool skipPlayStoreCheck = false,
  }) async {
    final installed = installedOverride ?? await getInstalledAppInfo();
    if (!context.mounted) return false;
    if (installed == null && serverPolicyOverride == null) {
      return false;
    }
    final serverJson = serverPolicyOverride ??
        (installed != null ? await fetchServerVersionPolicy() : null);

    if (!context.mounted) return false;

    if (installed != null && serverJson != null) {
      final decision = evaluateVersionPolicy(installed.versionCode, serverJson);
      if (decision.need == AppUpdateNeed.required) {
        if (!skipPlayStoreCheck) {
          final updatedViaPlay = await _tryPlayStoreUpdate(immediate: true);
          if (updatedViaPlay || !context.mounted) return true;
        }
        if (context.mounted) {
          await showUpdatePromptDialog(
            context,
            decision: decision,
            required: true,
          );
          return true;
        }
      } else if (decision.need == AppUpdateNeed.optional &&
          !_checkedOptionalThisSession) {
        _checkedOptionalThisSession = true;
        if (!skipPlayStoreCheck) {
          final updatedViaPlay = await _tryPlayStoreUpdate(immediate: false);
          if (updatedViaPlay || !context.mounted) return false;
        }
        if (context.mounted) {
          await showUpdatePromptDialog(
            context,
            decision: decision,
            required: false,
          );
          return true;
        }
      }
    }

    // Jika server tidak mewajibkan atau belum ada endpoint versi di server,
    // tetap periksa Play Store In-App Update secara senyap di perangkat rilis.
    if (!skipPlayStoreCheck &&
        !_checkedOptionalThisSession &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      _checkedOptionalThisSession = true;
      await _tryPlayStoreUpdate(immediate: false);
    }

    return false;
  }

  static Future<bool> _tryPlayStoreUpdate({required bool immediate}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        return false;
      }
      if ((immediate || info.updatePriority >= 4) &&
          info.immediateUpdateAllowed) {
        final result = await InAppUpdate.performImmediateUpdate();
        return result == AppUpdateResult.success;
      }
      if (!immediate && info.flexibleUpdateAllowed) {
        final result = await InAppUpdate.startFlexibleUpdate();
        if (result == AppUpdateResult.success) {
          await InAppUpdate.completeFlexibleUpdate();
          return true;
        }
      }
    } catch (_) {
      // Aman untuk build debug / perangkat tanpa Play Store aktif.
    }
    return false;
  }

  static Future<void> _openStoreUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<void> showUpdatePromptDialog(
    BuildContext context, {
    required AppUpdateDecision decision,
    required bool required,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: !required,
      builder: (dialogContext) => PopScope(
        canPop: !required,
        child: AlertDialog(
          title: MarkazDialogTitle(
            required ? 'Pembaruan Wajib' : 'Pembaruan Tersedia',
            icon: Icons.system_update_alt_rounded,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(decision.message),
              const SizedBox(height: 10),
              Text(
                'Versi terpasang: build ${decision.installedVersionCode}'
                '${decision.latestVersionCode > 0 ? ' · Terbaru: build ${decision.latestVersionCode}' : ''}',
                style: const TextStyle(
                  fontSize: 12,
                  color: MarkazColors.muted,
                ),
              ),
            ],
          ),
          actions: [
            if (!required)
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Nanti'),
              ),
            FilledButton.icon(
              onPressed: () {
                if (!required) Navigator.pop(dialogContext);
                unawaited(_openStoreUrl(decision.storeUrl));
              },
              icon: const Icon(Icons.shop_rounded, size: 18),
              label: const Text('Update di Play Store'),
            ),
          ],
        ),
      ),
    );
  }
}
