import 'package:dokaan_order_app/services/ringing_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('xyz.luan/audioplayers.global'),
          (MethodCall methodCall) async => 1,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('xyz.luan/audioplayers'),
          (MethodCall methodCall) async => 1,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          (MethodCall methodCall) async => true,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async => r'C:\temp',
        );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  RingingEngine createEngine() => RingingEngine.test(
    cancelNotification: (_) async {},
    cancelAllNotifications: () async {},
    startPlayback: () async {},
    stopPlayback: () async {},
  );

  test('duplicate alerts do not extend an existing order deadline', () async {
    final engine = createEngine();
    const first = 'store10_item101';
    const second = 'store10_item102';

    await engine.triggerAlertForItems([first], durationSeconds: 1);
    await Future<void>.delayed(const Duration(milliseconds: 650));
    final newlyRegistered = await engine.triggerAlertForItems([
      first,
      second,
    ], durationSeconds: 1);

    expect(newlyRegistered, {second});
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(engine.activeRingingKeys, {second});

    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(engine.activeRingingKeys, isEmpty);
    expect(engine.isPlaying, isFalse);
    engine.dispose();
  });

  test('restored alerts keep their persisted absolute deadline', () async {
    final original = createEngine();
    const key = 'store20_item201';
    await original.triggerAlertForItems([key], durationSeconds: 1);
    await Future<void>.delayed(const Duration(milliseconds: 550));
    original.dispose();

    await Future<void>.delayed(const Duration(milliseconds: 100));
    final restored = createEngine();
    final newlyRegistered = await restored.triggerAlertForItems([
      key,
    ], durationSeconds: 1);

    expect(newlyRegistered, isEmpty);
    expect(restored.activeRingingKeys, {key});
    expect(restored.isPlaying, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(restored.activeRingingKeys, isEmpty);
    expect(restored.isPlaying, isFalse);
    restored.dispose();
  });

  test('resolving one item leaves another item timer untouched', () async {
    final engine = createEngine();
    const first = 'store30_item301';
    const second = 'store30_item302';
    await engine.triggerAlertForItems([first], durationSeconds: 1);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await engine.triggerAlertForItems([second], durationSeconds: 2);

    await engine.resolveItem(first, orderItemId: 301);

    expect(engine.activeRingingKeys, {second});
    expect(engine.isPlaying, isTrue);
    engine.dispose();
  });
}
