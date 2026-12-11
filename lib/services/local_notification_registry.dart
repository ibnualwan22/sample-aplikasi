import 'package:flutter_local_notifications/flutter_local_notifications.dart';

typedef NotificationPayloadHandler = void Function(String payload);

/// Koordinator tunggal inisialisasi [FlutterLocalNotificationsPlugin] agar
/// pengumuman FCM dan pengingat salat tidak saling menimpa callback ketukan.
class LocalNotificationRegistry {
  static final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;
  static String? _pendingLaunchPayload;
  static final List<NotificationPayloadHandler> _handlers = [];

  /// Pastikan plugin notifikasi lokal sudah terinisialisasi pada isolate utama.
  static Future<FlutterLocalNotificationsPlugin> ensureInitialized() async {
    if (_initialized) return plugin;
    _initialized = true;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await plugin.initialize(
      settings: const InitializationSettings(android: android, iOS: darwin),
      onDidReceiveNotificationResponse: (resp) {
        final payload = resp.payload;
        if (payload == null || payload.isEmpty) return;
        for (final handler in List<NotificationPayloadHandler>.from(_handlers)) {
          handler(payload);
        }
      },
    );
    final launch = await plugin.getNotificationAppLaunchDetails();
    final payload = launch?.notificationResponse?.payload;
    if (launch?.didNotificationLaunchApp == true &&
        payload != null &&
        payload.isNotEmpty) {
      _pendingLaunchPayload = payload;
    }
    return plugin;
  }

  /// Daftarkan listener ketukan notifikasi. Jika aplikasi dibuka dari ketukan
  /// notifikasi (cold start), payload awal ikut diteruskan sekali lalu bisa
  /// dikonsumsi oleh handler yang cocok.
  static void addTapHandler(NotificationPayloadHandler handler) {
    if (!_handlers.contains(handler)) {
      _handlers.add(handler);
    }
    final initial = _pendingLaunchPayload;
    if (initial != null) {
      handler(initial);
    }
  }

  /// Tandai payload cold-start sudah ditangani agar tidak diproses ulang.
  static void clearPendingLaunchPayload() {
    _pendingLaunchPayload = null;
  }
}
