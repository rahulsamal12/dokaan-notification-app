class ApiConstants {
  // Centralized strict production API base URL
  static const String productionBaseUrl = 'https://admin.dokaan.in/api';
  
  // Centralized active base URL (strictly production)
  static const String activeBaseUrl = productionBaseUrl;

  // Existing Seller Auth endpoints
  static const String sellerLogin = '/seller/login';
  static const String sellerLogout = '/seller/logout';

  // Existing Stores endpoints
  static const String sellerStores = '/seller/stores';
  static String sellerStoreDetails(int storeId) => '/seller/stores/$storeId';
  static String sellerStoreStatus(int storeId) => '/seller/stores/$storeId/status';

  // Existing Seller Orders endpoints
  static const String sellerOrders = '/seller/orders';
  static String sellerOrderDetails(int sellerOrderId) => '/seller/orders/$sellerOrderId';
  
  // Existing Seller Order item decision: /seller/orders/{orderItemId}/{status}
  // status: 'accept', 'reject', 'preparing'
  static String sellerOrderItemDecision(int orderItemId, String status) =>
      '/seller/orders/$orderItemId/$status';
}
