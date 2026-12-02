import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../models/order_models.dart';
import 'ringing_engine.dart';

/// NotificationService handles high-priority lock-screen notifications and action buttons
/// ('View Order' & 'Silence Sound') using flutter_local_notifications.
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  bool _isInitialized = false;

  static const String orderAlertChannelId = 'dokaan_order_alerts_channel_v2';
  static const String orderAlertChannelName = 'Dokaan New Order Alerts';
  static const String orderAlertChannelDescription =
      'High-priority notifications with lock-screen visibility for new incoming store orders';

  static const String backgroundMonitorChannelId =
      'dokaan_background_monitor_channel';
  static const String backgroundMonitorChannelName = 'Order Monitoring Status';
  static const String backgroundMonitorChannelDescription =
      'Maintains background order synchronization and connectivity for sellers';

  NotificationService._internal();

  Future<void> initialize({Function(int orderId)? onSelectOrder}) async {
    if (_isInitialized) return;

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const initSettings = InitializationSettings(android: androidSettings);

    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) async {
        final payload = response.payload;
        final actionId = response.actionId;

        debugPrint(
          '🔔 Notification response: action=$actionId, payload=$payload',
        );

        final payloadParts = payload?.split('|') ?? const <String>[];
        if (actionId == 'silence_sound') {
          final itemId = payloadParts.length > 1
              ? int.tryParse(payloadParts.last)
              : null;
          if (itemId != null) {
            await RingingEngine().silenceItemById(itemId);
          }
        } else if (payload != null && payload.isNotEmpty) {
          final orderId = int.tryParse(payloadParts.first);
          if (orderId != null && onSelectOrder != null) {
            onSelectOrder(orderId);
          }
        }
      },
    );

    // Create high-importance Android Notification Channel
    const androidChannel = AndroidNotificationChannel(
      orderAlertChannelId,
      orderAlertChannelName,
      description: orderAlertChannelDescription,
      importance: Importance.max,
      playSound:
          false, // Audio is driven continuously by RingingEngine to prevent double-audio
      enableVibration: true,
      showBadge: true,
    );

    const monitorChannel = AndroidNotificationChannel(
      backgroundMonitorChannelId,
      backgroundMonitorChannelName,
      description: backgroundMonitorChannelDescription,
      importance: Importance.low,
      playSound: false,
      enableVibration: false,
      showBadge: false,
    );

    final androidImplementation = _notificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (androidImplementation != null) {
      await androidImplementation.createNotificationChannel(androidChannel);
      await androidImplementation.createNotificationChannel(monitorChannel);
      await androidImplementation.requestNotificationsPermission();
    }

    _isInitialized = true;
  }

  /// Show high-priority lock-screen notification for incoming order
  Future<void> showOrderAlertNotification({
    required SellerOrderItemModel item,
    required String storeName,
  }) async {
    final orderId = item.orderId ?? item.sellerOrderId;
    final formattedAmount = item.formattedSubtotal.isNotEmpty
        ? item.formattedSubtotal
        : '₹${item.subtotal.toStringAsFixed(2)}';

    final androidDetails = AndroidNotificationDetails(
      orderAlertChannelId,
      orderAlertChannelName,
      channelDescription: orderAlertChannelDescription,
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public, // Visible on Lock-Screen
      fullScreenIntent: true,
      color: const Color(0xFF1B5E20), // AppTheme.primaryGreen
      ongoing: false,
      autoCancel: true,
      playSound: false, // RingingEngine loops custom AAC without double audio
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 500, 250, 500]),
      styleInformation: BigTextStyleInformation(
        'Store: $storeName\n'
        'Amount: $formattedAmount\n'
        'Item: ${item.productTitle} (Qty: ${item.quantity})\n'
        'Status: Action Required (Ringing)',
        contentTitle: '🚨 New Order Received (#$orderId)',
        summaryText: storeName,
      ),
      actions: const [
        AndroidNotificationAction(
          'view_order',
          'View Order',
          showsUserInterface: true,
        ),
        AndroidNotificationAction(
          'silence_sound',
          'Silence Sound',
          showsUserInterface: false,
          cancelNotification: false,
        ),
      ],
    );

    final notificationDetails = NotificationDetails(android: androidDetails);

    await _notificationsPlugin.show(
      item.orderItemId,
      '🚨 New Order Received (#$orderId)',
      '$storeName: $formattedAmount - ${item.productTitle}',
      notificationDetails,
      payload: '${item.orderId ?? item.sellerOrderId}|${item.orderItemId}',
    );
  }

  /// Cancel specific order notification when resolved
  Future<void> cancelOrderNotification(int orderItemId) async {
    await _notificationsPlugin.cancel(orderItemId);
  }

  /// Cancel all active notifications
  Future<void> cancelAllNotifications() async {
    try {
      await _notificationsPlugin.cancelAll();
    } catch (e) {
      debugPrint('Notice cancelling all notifications: $e');
    }
  }
}
