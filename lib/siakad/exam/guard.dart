import 'package:flutter/services.dart';

enum ExamGuardMode { locked, monitored }

class ExamGuard {
  static const channel = MethodChannel('markaz/exam');

  static Future<ExamGuardMode> begin() async {
    try {
      final result = await channel.invokeMethod<dynamic>('begin');
      if (result == true || result == 'locked') {
        return ExamGuardMode.locked;
      }
      if (result == 'monitored') {
        return ExamGuardMode.monitored;
      }
      throw PlatformException(
          code: 'unavailable', message: 'Mode ujian terkunci belum aktif.');
    } on MissingPluginException {
      throw PlatformException(
          code: 'unsupported',
          message:
              'Mode ujian terkunci hanya tersedia pada Android/iOS yang telah dikonfigurasi.');
    }
  }

  static Future<void> end() async {
    await channel.invokeMethod<void>('end');
  }

  static Future<bool> active() async =>
      await channel.invokeMethod<bool>('active') ?? false;

  /// Menjaga layar tetap hidup saat berada di halaman ujian atau tasmi'.
  static Future<void> setKeepScreenOn(bool enabled) async {
    try {
      await channel
          .invokeMethod<void>('keepScreenOn', {'enabled': enabled});
    } on MissingPluginException {
      // Abaikan pada environment tes / platform tanpa implementasi channel.
    } catch (_) {
      // Jangan gagalkan halaman bila channel mengabaikan flag layar.
    }
  }
}
