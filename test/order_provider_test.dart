import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dokaan_order_app/providers/order_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    // Intercept audioplayers platform channel methods in unit test environment
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global'), (MethodCall methodCall) async {
      return 1;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'), (MethodCall methodCall) async {
      return 1;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('dexterous.com/flutter/local_notifications'), (MethodCall methodCall) async {
      return true;
    });
  });

  group('OrderProvider Monitoring State Transitions', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('Initial monitoring state defaults to active (true)', () {
      final provider = OrderProvider();
      expect(provider.isSellerActive, isTrue);
      expect(provider.isUpdatingStatus, isFalse);
    });

    test('Transitions from Active to Inactive and stops alerts', () async {
      final provider = OrderProvider();

      await provider.loadStoreAvailabilityStatus(serverStatus: false);
      expect(provider.isSellerActive, isFalse);
      expect(provider.isRinging, isFalse);
      expect(provider.isUpdatingStatus, isFalse);
    });

    test('Transitions from Inactive to Active and persists state', () async {
      final provider = OrderProvider();

      await provider.loadStoreAvailabilityStatus(serverStatus: false);
      expect(provider.isSellerActive, isFalse);

      await provider.loadStoreAvailabilityStatus(serverStatus: true);
      expect(provider.isSellerActive, isTrue);
    });

    test('No-op when toggled to the same active state returns true immediately', () async {
      final provider = OrderProvider();
      expect(provider.isSellerActive, isTrue);

      final result = await provider.setSellerActive(true);
      expect(result, isTrue);
      expect(provider.isSellerActive, isTrue);
    });

    test('Store switching scopes monitoring preference to that store', () async {
      SharedPreferences.setMockInitialValues({
        'seller_monitoring_active_store_10': false,
        'seller_monitoring_active_store_20': true,
      });

      final provider = OrderProvider();
      provider.setActiveStore(10);
      await pumpEventQueue();

      expect(provider.isSellerActive, isFalse);

      provider.setActiveStore(20);
      await pumpEventQueue();

      expect(provider.isSellerActive, isTrue);
    });
  });
}
