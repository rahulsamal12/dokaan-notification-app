import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/order_models.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../services/ringing_engine.dart';

class OrderProvider extends ChangeNotifier {
  final ApiService _apiService = ApiService();
  final RingingEngine _ringingEngine = RingingEngine();
  final NotificationService _notificationService = NotificationService();

  List<SellerOrderItemModel> _allOrderItems = [];
  bool _isLoading = false;
  String? _errorMessage;
  DateTime? _lastSyncTime;

  // Selected tab index: 0 = Pending, 1 = Accepted, 2 = Ongoing, 3 = Rejected, 4 = Completed
  int _currentTabIndex = 0;

  Timer? _pollingTimer;
  int? _activeStoreId;

  // Seller store availability state (synced with production API)
  bool _isSellerActive = true;
  bool _isUpdatingStatus = false;

  // Track processing action IDs to prevent duplicate submissions
  final Set<int> _processingActionIds = {};

  List<SellerOrderItemModel> get allOrderItems => _allOrderItems;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  DateTime? get lastSyncTime => _lastSyncTime;
  int get currentTabIndex => _currentTabIndex;
  int? get activeStoreId => _activeStoreId;
  bool get isSellerActive => _isSellerActive;
  bool get isUpdatingStatus => _isUpdatingStatus;

  bool isActionProcessing(int orderItemId) =>
      _processingActionIds.contains(orderItemId);

  // Category subsets
  List<SellerOrderItemModel> get pendingOrders =>
      _allOrderItems.where((i) => i.isPending).toList();

  List<SellerOrderItemModel> get acceptedOrders =>
      _allOrderItems.where((i) => i.isAccepted).toList();

  List<SellerOrderItemModel> get ongoingOrders =>
      _allOrderItems.where((i) => i.isOngoing).toList();

  List<SellerOrderItemModel> get rejectedOrders =>
      _allOrderItems.where((i) => i.isRejected).toList();

  List<SellerOrderItemModel> get completedOrders =>
      _allOrderItems.where((i) => i.isCompleted).toList();

  // Grouped Order Models per Order ID (aggregating multiple ordered products)
  List<OrderGroupModel> get pendingOrderGroups =>
      OrderGroupModel.groupItems(pendingOrders);

  List<OrderGroupModel> get acceptedOrderGroups =>
      OrderGroupModel.groupItems(acceptedOrders);

  List<OrderGroupModel> get ongoingOrderGroups =>
      OrderGroupModel.groupItems(ongoingOrders);

  List<OrderGroupModel> get rejectedOrderGroups =>
      OrderGroupModel.groupItems(rejectedOrders);

  List<OrderGroupModel> get completedOrderGroups =>
      OrderGroupModel.groupItems(completedOrders);

  List<OrderGroupModel> get currentTabOrderGroups {
    switch (_currentTabIndex) {
      case 0:
        return pendingOrderGroups;
      case 1:
        return acceptedOrderGroups;
      case 2:
        return ongoingOrderGroups;
      case 3:
        return rejectedOrderGroups;
      case 4:
        return completedOrderGroups;
      default:
        return OrderGroupModel.groupItems(_allOrderItems);
    }
  }

  List<SellerOrderItemModel> get currentTabOrders {
    switch (_currentTabIndex) {
      case 0:
        return pendingOrders;
      case 1:
        return acceptedOrders;
      case 2:
        return ongoingOrders;
      case 3:
        return rejectedOrders;
      case 4:
        return completedOrders;
      default:
        return _allOrderItems;
    }
  }

  // Ringing Engine proxies
  bool get isRinging => _ringingEngine.isPlaying;
  int get remainingRingSeconds => _ringingEngine.remainingSeconds;
  String? get ringingBannerKey => _ringingEngine.currentBannerKey;

  OrderProvider() {
    _ringingEngine.addListener(_onRingingEngineChange);
    loadStoreAvailabilityStatus();
    startAutoPolling();
  }

  void _onRingingEngineChange() {
    notifyListeners();
  }

  void setTabIndex(int index) {
    if (_currentTabIndex != index) {
      _currentTabIndex = index;
      notifyListeners();
    }
  }

  Future<void> loadStoreAvailabilityStatus({bool? serverStatus}) async {
    try {
      if (serverStatus != null) {
        if (_isSellerActive != serverStatus) {
          _isSellerActive = serverStatus;
          if (!_isSellerActive) {
            _ringingEngine.silenceAll(reason: 'admin_panel_set_offline');
            _notificationService.cancelAllNotifications();
            stopAutoPolling();
          } else {
            startAutoPolling();
          }
          notifyListeners();
        }
      } else {
        final prefs = await SharedPreferences.getInstance();
        final key = _activeStoreId != null
            ? 'seller_monitoring_active_store_$_activeStoreId'
            : 'seller_monitoring_active_general';
        final savedActive = prefs.getBool(key) ?? true;
        if (_isSellerActive != savedActive) {
          _isSellerActive = savedActive;
          if (!_isSellerActive) {
            stopAutoPolling();
          }
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('Error loading seller availability status: $e');
    }
  }

  /// Toggle and synchronize actual Server-Side Store Online/Offline status
  Future<bool> setSellerActive(bool active) async {
    if (_isSellerActive == active && !_isUpdatingStatus) {
      return true;
    }

    _isUpdatingStatus = true;
    notifyListeners();

    try {
      if (_activeStoreId != null && _activeStoreId! > 0) {
        try {
          final res = await _apiService.updateStoreStatus(
            _activeStoreId!,
            active,
          );
          final resData = res.data;
          if (resData['success'] != true) {
            debugPrint(
              'Server rejected store status update: ${resData['message']}',
            );
            _isUpdatingStatus = false;
            notifyListeners();
            return false;
          }
        } catch (apiError) {
          debugPrint('API error updating store status: $apiError');
          _isUpdatingStatus = false;
          notifyListeners();
          return false;
        }
      }

      _isSellerActive = active;

      if (!_isSellerActive) {
        try {
          await _ringingEngine.silenceAll(reason: 'seller_set_inactive');
        } catch (e) {
          debugPrint('Notice stopping audio alert: $e');
        }

        try {
          await _notificationService.cancelAllNotifications();
        } catch (e) {
          debugPrint('Notice cancelling notifications: $e');
        }

        stopAutoPolling();
      } else {
        startAutoPolling();
        unawaited(fetchOrders(showLoadingIndicator: false));
      }

      try {
        final prefs = await SharedPreferences.getInstance();
        final key = _activeStoreId != null
            ? 'seller_monitoring_active_store_$_activeStoreId'
            : 'seller_monitoring_active_general';
        await prefs.setBool(key, _isSellerActive);
      } catch (prefErr) {
        debugPrint('Warning writing to SharedPreferences: $prefErr');
      }

      return true;
    } catch (e) {
      debugPrint('Error in setSellerActive: $e');
      return false;
    } finally {
      _isUpdatingStatus = false;
      notifyListeners();
    }
  }

  void setActiveStore(int? storeId, {bool? initialOnlineStatus}) {
    if (_activeStoreId != storeId) {
      _activeStoreId = storeId;
      _allOrderItems = []; // Clean state for new store
      _ringingEngine.silenceAll(reason: 'store_switched');
      loadStoreAvailabilityStatus(serverStatus: initialOnlineStatus);
      fetchOrders();
    }
  }

  void startAutoPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      fetchOrders(showLoadingIndicator: false);
    });
  }

  void stopAutoPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  /// Fetches orders across pages so older orders (including completed orders) are not excluded
  Future<void> fetchOrders({bool showLoadingIndicator = true}) async {
    if (showLoadingIndicator) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      List<SellerOrderItemModel> allFetched = [];
      int currentPage = 1;
      int lastPage = 1;

      // Page 1 fetch
      final response = await _apiService.getOrderItems(
        storeId: _activeStoreId,
        page: currentPage,
        perPage: 50,
      );

      final data = response.data;
      if (data['success'] == true && data['data'] != null) {
        final List items = data['data']['data'] ?? [];
        allFetched.addAll(
          items.map(
            (e) => SellerOrderItemModel.fromJson(e as Map<String, dynamic>),
          ),
        );

        lastPage = data['data']['last_page'] ?? 1;

        // Fetch remaining pages (up to 5 pages for responsiveness)
        while (currentPage < lastPage && currentPage < 5) {
          currentPage++;
          try {
            final nextRes = await _apiService.getOrderItems(
              storeId: _activeStoreId,
              page: currentPage,
              perPage: 50,
            );
            if (nextRes.data['success'] == true &&
                nextRes.data['data'] != null) {
              final List nextItems = nextRes.data['data']['data'] ?? [];
              allFetched.addAll(
                nextItems.map(
                  (e) =>
                      SellerOrderItemModel.fromJson(e as Map<String, dynamic>),
                ),
              );
            }
          } catch (e) {
            debugPrint('Notice fetching page $currentPage: $e');
            break;
          }
        }

        // Deduplicate order items by orderItemId to guarantee no duplicates
        final Map<int, SellerOrderItemModel> uniqueMap = {};
        for (final item in allFetched) {
          uniqueMap[item.orderItemId] = item;
        }

        _allOrderItems = uniqueMap.values.toList()
          ..sort((a, b) => b.orderItemId.compareTo(a.orderItemId));

        _lastSyncTime = DateTime.now();
        _errorMessage = null;

        // Check and evaluate unique pending order keys
        await _evaluatePendingOrdersAlarm();

        // Two-way synchronization with web Admin Panel store status
        if (items.isNotEmpty && _activeStoreId != null) {
          try {
            final firstItem = items.first as Map<String, dynamic>;
            final storeObj = firstItem['store'] as Map<String, dynamic>?;
            if (storeObj != null && storeObj['status'] != null) {
              final statusMap = storeObj['status'];
              bool? serverOnline;
              if (statusMap is Map<String, dynamic>) {
                serverOnline =
                    statusMap['is_open'] == true ||
                    statusMap['status'] == 'online';
              } else if (statusMap is String) {
                serverOnline = statusMap == 'online';
              }
              if (serverOnline != null &&
                  serverOnline != _isSellerActive &&
                  !_isUpdatingStatus) {
                loadStoreAvailabilityStatus(serverStatus: serverOnline);
              }
            }
          } catch (_) {}
        }
      }
    } catch (e) {
      if (showLoadingIndicator) {
        _errorMessage =
            'Unable to connect to production server. Please check your internet connection.';
      }
    } finally {
      if (showLoadingIndicator) {
        _isLoading = false;
      }
      notifyListeners();
    }
  }

  /// Triggers 60-second alarm for new unique pending orders, or syncs Admin Panel resolutions
  Future<void> _evaluatePendingOrdersAlarm() async {
    if (!_isSellerActive) {
      if (_ringingEngine.isPlaying) {
        await _ringingEngine.silenceAll(reason: 'seller_inactive');
      }
      return;
    }

    final pendingItems = _allOrderItems
        .where((item) => item.isPending)
        .toList();
    final List<String> currentPendingKeys = pendingItems.map((item) {
      final sId = _activeStoreId ?? 0;
      return 'store${sId}_item${item.orderItemId}';
    }).toList();

    // Synchronize keys that were resolved outside the app (e.g. in Admin Panel)
    await _ringingEngine.syncResolvedKeys(currentPendingKeys);

    // Cancel notifications for items that are no longer pending
    for (final item in _allOrderItems) {
      if (!item.isPending) {
        await _notificationService.cancelOrderNotification(item.orderItemId);
      }
    }

    if (currentPendingKeys.isNotEmpty) {
      final newlyRegistered = await _ringingEngine.triggerAlertForItems(
        currentPendingKeys,
        durationSeconds: 60,
      );

      // Only notify once per newly registered alert; polling must not retrigger it.
      for (final item in pendingItems) {
        final sId = _activeStoreId ?? 0;
        final key = 'store${sId}_item${item.orderItemId}';
        if (newlyRegistered.contains(key)) {
          await _notificationService.showOrderAlertNotification(
            item: item,
            storeName: item.storeName,
          );
        }
      }
    }
  }

  /// Manually silence sound
  Future<void> silenceAlarm() async {
    await _ringingEngine.silenceAll(reason: 'seller_silenced');
  }

  /// Vendor accepts order item on production backend
  Future<bool> acceptOrderItem(int orderItemId) async {
    if (_processingActionIds.contains(orderItemId)) return false;
    _processingActionIds.add(orderItemId);
    notifyListeners();
    final key = 'store${_activeStoreId ?? 0}_item$orderItemId';

    try {
      await _ringingEngine.silenceItem(key, orderItemId: orderItemId);
      final response = await _apiService.updateOrderItemStatus(
        orderItemId,
        'accept',
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['success'] == true) {
        await _ringingEngine.resolveItem(key, orderItemId: orderItemId);

        // Immediately update local item status to 'accepted' for instant UI transition
        final index = _allOrderItems.indexWhere(
          (i) => i.orderItemId == orderItemId,
        );
        if (index != -1) {
          final old = _allOrderItems[index];
          _allOrderItems[index] = SellerOrderItemModel(
            orderItemId: old.orderItemId,
            sellerOrderId: old.sellerOrderId,
            orderId: old.orderId,
            uuid: old.uuid,
            buyerName: old.buyerName,
            paymentMethod: old.paymentMethod,
            paymentStatus: old.paymentStatus,
            isRushOrder: old.isRushOrder,
            orderStatus: 'accepted_by_seller',
            productId: old.productId,
            productTitle: old.productTitle,
            variantTitle: old.variantTitle,
            storeName: old.storeName,
            sku: old.sku,
            quantity: old.quantity,
            subtotal: old.subtotal,
            formattedSubtotal: old.formattedSubtotal,
            status: 'accepted',
            rejectionReason: old.rejectionReason,
            createdAt: old.createdAt,
            updatedAt: DateTime.now(),
          );
        }

        // Trigger background order sync to refresh authoritative data from production
        unawaited(fetchOrders(showLoadingIndicator: false));
        notifyListeners();
        return true;
      }
      await _ringingEngine.restoreItem(key);
      return false;
    } catch (e) {
      debugPrint('Error accepting order item: $e');
      await _ringingEngine.restoreItem(key);
      return false;
    } finally {
      _processingActionIds.remove(orderItemId);
      notifyListeners();
    }
  }

  /// Vendor rejects order item on production backend
  Future<bool> rejectOrderItem(int orderItemId) async {
    if (_processingActionIds.contains(orderItemId)) return false;
    _processingActionIds.add(orderItemId);
    notifyListeners();
    final key = 'store${_activeStoreId ?? 0}_item$orderItemId';

    try {
      await _ringingEngine.silenceItem(key, orderItemId: orderItemId);
      final response = await _apiService.updateOrderItemStatus(
        orderItemId,
        'reject',
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['success'] == true) {
        await _ringingEngine.resolveItem(key, orderItemId: orderItemId);

        // Immediately update local item status to 'rejected'
        final index = _allOrderItems.indexWhere(
          (i) => i.orderItemId == orderItemId,
        );
        if (index != -1) {
          final old = _allOrderItems[index];
          _allOrderItems[index] = SellerOrderItemModel(
            orderItemId: old.orderItemId,
            sellerOrderId: old.sellerOrderId,
            orderId: old.orderId,
            uuid: old.uuid,
            buyerName: old.buyerName,
            paymentMethod: old.paymentMethod,
            paymentStatus: old.paymentStatus,
            isRushOrder: old.isRushOrder,
            orderStatus: 'rejected_by_seller',
            productId: old.productId,
            productTitle: old.productTitle,
            variantTitle: old.variantTitle,
            storeName: old.storeName,
            sku: old.sku,
            quantity: old.quantity,
            subtotal: old.subtotal,
            formattedSubtotal: old.formattedSubtotal,
            status: 'rejected',
            rejectionReason: old.rejectionReason,
            createdAt: old.createdAt,
            updatedAt: DateTime.now(),
          );
        }

        unawaited(fetchOrders(showLoadingIndicator: false));
        notifyListeners();
        return true;
      }
      await _ringingEngine.restoreItem(key);
      return false;
    } catch (e) {
      debugPrint('Error rejecting order item: $e');
      await _ringingEngine.restoreItem(key);
      return false;
    } finally {
      _processingActionIds.remove(orderItemId);
      notifyListeners();
    }
  }

  /// Move order item to preparing (ongoing)
  Future<bool> markItemPreparing(int orderItemId) async {
    if (_processingActionIds.contains(orderItemId)) return false;
    _processingActionIds.add(orderItemId);
    notifyListeners();

    try {
      final response = await _apiService.updateOrderItemStatus(
        orderItemId,
        'preparing',
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['success'] == true) {
        final index = _allOrderItems.indexWhere(
          (i) => i.orderItemId == orderItemId,
        );
        if (index != -1) {
          final old = _allOrderItems[index];
          _allOrderItems[index] = SellerOrderItemModel(
            orderItemId: old.orderItemId,
            sellerOrderId: old.sellerOrderId,
            orderId: old.orderId,
            uuid: old.uuid,
            buyerName: old.buyerName,
            paymentMethod: old.paymentMethod,
            paymentStatus: old.paymentStatus,
            isRushOrder: old.isRushOrder,
            orderStatus: 'preparing',
            productId: old.productId,
            productTitle: old.productTitle,
            variantTitle: old.variantTitle,
            storeName: old.storeName,
            sku: old.sku,
            quantity: old.quantity,
            subtotal: old.subtotal,
            formattedSubtotal: old.formattedSubtotal,
            status: 'preparing',
            rejectionReason: old.rejectionReason,
            createdAt: old.createdAt,
            updatedAt: DateTime.now(),
          );
        }

        unawaited(fetchOrders(showLoadingIndicator: false));
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Error marking item preparing: $e');
      return false;
    } finally {
      _processingActionIds.remove(orderItemId);
      notifyListeners();
    }
  }

  @override
  void dispose() {
    stopAutoPolling();
    _ringingEngine.removeListener(_onRingingEngineChange);
    super.dispose();
  }
}
