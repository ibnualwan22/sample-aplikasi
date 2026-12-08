import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sample_aplikasi/screens/kiblat_screen.dart';
import 'package:sample_aplikasi/theme/markaz_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const geolocatorChannel = MethodChannel('flutter.baseflow.com/geolocator');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(geolocatorChannel, (call) async {
      switch (call.method) {
        case 'isLocationServiceEnabled':
          return true;
        case 'checkPermission':
        case 'requestPermission':
          return 3; // LocationPermission.always
        case 'getCurrentPosition':
          return <String, dynamic>{
            'latitude': -7.7613,
            'longitude': 112.1818,
            'timestamp': DateTime.now().millisecondsSinceEpoch,
            'accuracy': 10.0,
            'altitude': 0.0,
            'heading': 0.0,
            'speed': 0.0,
            'speed_accuracy': 0.0,
          };
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(geolocatorChannel, null);
  });

  testWidgets(
      'KiblatScreen displays static angle and fallback message when compass sensor is unavailable',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: markazTheme(),
        home: KiblatScreen(sensorSupportChecker: () async => false),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Perangkat tidak memiliki sensor kompas'),
      findsOneWidget,
    );
    expect(find.textContaining('°'), findsOneWidget);
    expect(find.text('0.00°'), findsNothing);
  });
}
