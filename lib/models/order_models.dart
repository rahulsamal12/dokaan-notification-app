class StoreModel {
  final int id;
  final String name;
  final String? slug;
  final String? description;
  final String? address;
  final String? city;
  final String? state;
  final String status; // 'online' or 'offline'
  final bool isOnline; // true if store is online and open for customer orders
  final String? visibilityStatus; // visible / draft
  final String? verificationStatus; // approved / not_approved
  final String? logoUrl;

  StoreModel({
    required this.id,
    required this.name,
    this.slug,
    this.description,
    this.address,
    this.city,
    this.state,
    this.status = 'online',
    this.isOnline = true,
    this.visibilityStatus,
    this.verificationStatus,
    this.logoUrl,
  });

  factory StoreModel.fromJson(Map<String, dynamic> json) {
    // Backend returns status as either a string 'online'/'offline' or an object {'is_open': true, 'status': 'online'}
    String statusStr = 'online';
    bool openBool = true;

    if (json['status'] is Map<String, dynamic>) {
      final statusMap = json['status'] as Map<String, dynamic>;
      statusStr = statusMap['status']?.toString() ?? 'online';
      openBool = statusMap['is_open'] == true || statusStr == 'online';
    } else if (json['status'] is String) {
      statusStr = json['status'].toString();
      openBool = statusStr == 'online';
    }

    return StoreModel(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      name: json['name']?.toString() ?? 'Store #${json['id']}',
      slug: json['slug']?.toString(),
      description: json['description']?.toString(),
      address: json['address']?.toString(),
      city: json['city']?.toString(),
      state: json['state']?.toString(),
      status: statusStr,
      isOnline: openBool,
      visibilityStatus: json['visibility_status']?.toString(),
      verificationStatus: json['verification_status']?.toString(),
      logoUrl: json['logo']?.toString(),
    );
  }

  StoreModel copyWith({
    String? status,
    bool? isOnline,
  }) {
    return StoreModel(
      id: id,
      name: name,
      slug: slug,
      description: description,
      address: address,
      city: city,
      state: state,
      status: status ?? this.status,
      isOnline: isOnline ?? this.isOnline,
      visibilityStatus: visibilityStatus,
      verificationStatus: verificationStatus,
      logoUrl: logoUrl,
    );
  }
}

class SellerUser {
  final int id;
  final String name;
  final String email;
  final String? mobile;
  final String? profileImage;

  SellerUser({
    required this.id,
    required this.name,
    required this.email,
    this.mobile,
    this.profileImage,
  });

  factory SellerUser.fromJson(Map<String, dynamic> json) {
    return SellerUser(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      mobile: json['mobile']?.toString(),
      profileImage: json['profile_image']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'mobile': mobile,
    'profile_image': profileImage,
  };
}

class SellerOrderItemModel {
  final int orderItemId;
  final int sellerOrderId;
  final int? orderId;
  final String? uuid;
  final String? buyerName;
  final String? paymentMethod;
  final String? paymentStatus;
  final bool isRushOrder;
  final String? orderStatus;
  final int? productId;
  final String productTitle;
  final String? variantTitle;
  final String storeName;
  final String sku;
  final int quantity;
  final double unitPrice;
  final double subtotal;
  final String formattedSubtotal;
  final String status; // awaiting_store_response, accepted, preparing, collected, delivered, rejected, etc.
  final String? rejectionReason;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  SellerOrderItemModel({
    required this.orderItemId,
    required this.sellerOrderId,
    this.orderId,
    this.uuid,
    this.buyerName,
    this.paymentMethod,
    this.paymentStatus,
    this.isRushOrder = false,
    this.orderStatus,
    this.productId,
    required this.productTitle,
    this.variantTitle,
    required this.storeName,
    required this.sku,
    required this.quantity,
    this.unitPrice = 0.0,
    required this.subtotal,
    required this.formattedSubtotal,
    required this.status,
    this.rejectionReason,
    this.createdAt,
    this.updatedAt,
  });

  // Formatted unit price helper
  String get formattedUnitPrice {
    if (unitPrice > 0) {
      return '₹${unitPrice.toStringAsFixed(2)}';
    } else if (quantity > 0 && subtotal > 0) {
      return '₹${(subtotal / quantity).toStringAsFixed(2)}';
    }
    return '₹0.00';
  }

  // Category mappings aligned with backend OrderItemStatusEnum & Acceptance History:
  // 1. Pending (needs vendor decision)
  bool get isPending =>
      status == 'awaiting_store_response' || status == 'pending';

  // 2. Accepted (acceptance history: items accepted by vendor, including those currently preparing, collected, or delivered)
  bool get isAccepted =>
      status == 'accepted' ||
      status == 'accepted_by_seller' ||
      status == 'preparing' ||
      status == 'ready_for_pickup' ||
      status == 'collected' ||
      status == 'delivered' ||
      status == 'completed' ||
      orderStatus == 'accepted_by_seller';

  // Specific check: is this item currently awaiting preparation (can advance to preparing)
  bool get canPrepare =>
      status == 'accepted' || status == 'accepted_by_seller';

  // 3. Ongoing (in preparation, packaging, or with delivery personnel)
  bool get isOngoing =>
      status == 'preparing' || status == 'collected' || status == 'ready_for_pickup' || status == 'out_for_delivery';

  // 4. Rejected & Cancelled (only if not previously accepted)
  bool get isRejected =>
      (status == 'rejected' ||
       status == 'rejected_by_seller' ||
       status == 'failed' ||
       (status == 'cancelled' && orderStatus != 'accepted_by_seller'));

  // 5. Completed (successfully delivered / completed fulfillment)
  bool get isCompleted =>
      status == 'delivered' || status == 'completed';

  bool get isCancelledByCustomer =>
      status == 'cancelled';

  factory SellerOrderItemModel.fromJson(Map<String, dynamic> json) {
    final orderObj = json['order'] as Map<String, dynamic>? ?? {};
    final prodObj = json['product'] as Map<String, dynamic>? ?? {};
    final storeObj = json['store'] as Map<String, dynamic>? ?? {};
    final subtotalObj = json['subtotal'] as Map<String, dynamic>? ?? {};

    final qty = json['quantity'] is int
        ? json['quantity'] as int
        : int.tryParse(json['quantity']?.toString() ?? '1') ?? 1;

    final subtotalVal = subtotalObj['raw'] != null
        ? double.tryParse(subtotalObj['raw'].toString()) ?? 0.0
        : (json['subtotal'] is num ? (json['subtotal'] as num).toDouble() : 0.0);

    // Calculate or read unit price
    double unitPriceVal = 0.0;
    if (json['price'] != null) {
      unitPriceVal = double.tryParse(json['price'].toString()) ?? 0.0;
    } else if (qty > 0 && subtotalVal > 0) {
      unitPriceVal = subtotalVal / qty;
    }

    return SellerOrderItemModel(
      orderItemId: json['order_item_id'] is int
          ? json['order_item_id']
          : int.tryParse(json['order_item_id']?.toString() ?? '0') ?? 0,
      sellerOrderId: json['seller_order_id'] is int
          ? json['seller_order_id']
          : int.tryParse(json['seller_order_id']?.toString() ?? '0') ?? 0,
      orderId: orderObj['id'] is int ? orderObj['id'] : int.tryParse(orderObj['id']?.toString() ?? ''),
      uuid: orderObj['uuid']?.toString(),
      buyerName: orderObj['buyer_name']?.toString() ?? 'Customer',
      paymentMethod: orderObj['payment_method']?.toString() ?? 'COD',
      paymentStatus: orderObj['payment_status']?.toString() ?? json['payment_status']?.toString(),
      isRushOrder: orderObj['is_rush_order'] == true,
      orderStatus: orderObj['status']?.toString(),
      productId: prodObj['id'] is int ? prodObj['id'] : int.tryParse(prodObj['id']?.toString() ?? ''),
      productTitle: prodObj['title']?.toString() ?? 'Product',
      variantTitle: prodObj['variant']?.toString(),
      storeName: storeObj['name']?.toString() ?? 'Store',
      sku: json['sku']?.toString() ?? '',
      quantity: qty,
      unitPrice: unitPriceVal,
      subtotal: subtotalVal,
      formattedSubtotal: subtotalObj['formatted']?.toString() ?? '₹$subtotalVal',
      status: json['status']?.toString() ?? 'pending',
      rejectionReason: json['cancel_reason']?.toString() ?? json['rejection_reason']?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }
}

/// OrderGroupModel represents a customer order grouping all ordered products
/// belonging to the same order and store.
class OrderGroupModel {
  final int orderId;
  final int sellerOrderId;
  final String? uuid;
  final String buyerName;
  final String storeName;
  final String paymentMethod;
  final String? paymentStatus;
  final bool isRushOrder;
  final String? orderStatus;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<SellerOrderItemModel> items;

  OrderGroupModel({
    required this.orderId,
    required this.sellerOrderId,
    this.uuid,
    required this.buyerName,
    required this.storeName,
    required this.paymentMethod,
    this.paymentStatus,
    this.isRushOrder = false,
    this.orderStatus,
    this.createdAt,
    this.updatedAt,
    required this.items,
  });

  /// Total sum of all items in this order
  double get totalAmount => items.fold(0.0, (sum, item) => sum + item.subtotal);

  String get formattedTotalAmount => '₹${totalAmount.toStringAsFixed(2)}';

  /// Total quantity of all items in this order
  int get totalItemCount => items.fold(0, (count, item) => count + item.quantity);

  /// Representative status of the order group
  String get status {
    if (items.isEmpty) return 'pending';
    // If all are completed
    if (items.every((i) => i.isCompleted)) return 'delivered';
    // If any is pending
    if (items.any((i) => i.isPending)) return 'awaiting_store_response';
    // If any can prepare
    if (items.any((i) => i.canPrepare)) return 'accepted';
    // If any is ongoing
    if (items.any((i) => i.isOngoing)) return 'preparing';
    // If all are rejected
    if (items.every((i) => i.isRejected)) return 'rejected';
    return items.first.status;
  }

  bool get isPending => items.any((i) => i.isPending);
  bool get isAccepted => items.any((i) => i.isAccepted);
  bool get canPrepare => items.any((i) => i.canPrepare);
  bool get isOngoing => items.any((i) => i.isOngoing);
  bool get isRejected => items.every((i) => i.isRejected);
  bool get isCompleted => items.isNotEmpty && items.every((i) => i.isCompleted);

  /// Helper factory to group a flat list of SellerOrderItemModel by order ID
  static List<OrderGroupModel> groupItems(List<SellerOrderItemModel> flatItems) {
    final Map<int, List<SellerOrderItemModel>> grouped = {};

    for (final item in flatItems) {
      final key = item.orderId ?? item.sellerOrderId;
      grouped.putIfAbsent(key, () => []).add(item);
    }

    final List<OrderGroupModel> result = [];
    for (final entry in grouped.entries) {
      final orderItems = entry.value;
      if (orderItems.isEmpty) continue;
      final first = orderItems.first;

      // Find latest updated_at if any item has completed delivery timestamp
      DateTime? latestUpdatedAt = first.updatedAt;
      for (final item in orderItems) {
        if (item.updatedAt != null && (latestUpdatedAt == null || item.updatedAt!.isAfter(latestUpdatedAt))) {
          latestUpdatedAt = item.updatedAt;
        }
      }

      result.add(
        OrderGroupModel(
          orderId: entry.key,
          sellerOrderId: first.sellerOrderId,
          uuid: first.uuid,
          buyerName: first.buyerName ?? 'Customer',
          storeName: first.storeName,
          paymentMethod: first.paymentMethod ?? 'COD',
          paymentStatus: first.paymentStatus,
          isRushOrder: first.isRushOrder,
          orderStatus: first.orderStatus,
          createdAt: first.createdAt,
          updatedAt: latestUpdatedAt,
          items: orderItems,
        ),
      );
    }

    // Sort by order ID desc (latest orders first)
    result.sort((a, b) => b.orderId.compareTo(a.orderId));
    return result;
  }
}
