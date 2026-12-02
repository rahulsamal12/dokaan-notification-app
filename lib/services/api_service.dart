import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'api_constants.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;

  late final Dio _dio;
  String? _authToken;

  ApiService._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.productionBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (_authToken != null) {
            options.headers['Authorization'] = 'Bearer $_authToken';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) {
          debugPrint('API Error [${e.response?.statusCode}]: ${e.message}');
          return handler.next(e);
        },
      ),
    );
  }

  String get currentBaseUrl => ApiConstants.productionBaseUrl;

  void setAuthToken(String? token) {
    _authToken = token;
  }

  // 1. Existing Seller Authentication on Production
  // Sends email (or mobile if numeric input) and password to /seller/login
  Future<Response> login(String identifier, String password) async {
    final trimmed = identifier.trim();
    final isPhone = RegExp(r'^[0-9+]+$').hasMatch(trimmed);

    final Map<String, dynamic> body = {
      'password': password,
    };

    if (isPhone) {
      body['mobile'] = trimmed;
    } else {
      body['email'] = trimmed;
    }

    return await _dio.post(
      ApiConstants.sellerLogin,
      data: body,
    );
  }

  Future<Response> logout() async {
    return await _dio.post(ApiConstants.sellerLogout);
  }

  // 2. Existing Seller Stores on Production
  Future<Response> getStores({int page = 1, int perPage = 50}) async {
    return await _dio.get(
      ApiConstants.sellerStores,
      queryParameters: {
        'page': page,
        'per_page': perPage,
      },
    );
  }

  /// Fetch single store details from production to verify confirmed status
  Future<Response> getStoreDetails(int storeId) async {
    return await _dio.get(ApiConstants.sellerStoreDetails(storeId));
  }

  /// Update store online/offline status (reusing existing POST /seller/stores/{id}/status)
  Future<Response> updateStoreStatus(int storeId, bool isOnline) async {
    return await _dio.post(
      ApiConstants.sellerStoreStatus(storeId),
      data: {
        'status': isOnline ? 'online' : 'offline',
      },
    );
  }

  // 3. Existing Seller Order Items (with multi-vendor store isolation & status filter)
  Future<Response> getOrderItems({
    int? storeId,
    String? status,
    String? range,
    String? search,
    int page = 1,
    int perPage = 50,
  }) async {
    final Map<String, dynamic> query = {
      'page': page,
      'per_page': perPage,
      'sort_by': 'id',
      'sort_dir': 'desc',
    };
    if (storeId != null && storeId > 0) {
      query['store_id'] = storeId;
    }
    if (status != null && status.isNotEmpty && status != 'all') {
      query['status'] = status;
    }
    if (range != null && range.isNotEmpty) {
      query['range'] = range;
    }
    if (search != null && search.isNotEmpty) {
      query['search'] = search;
    }

    return await _dio.get(
      ApiConstants.sellerOrders,
      queryParameters: query,
    );
  }

  // 4. Existing Order Details
  Future<Response> getOrderDetails(int sellerOrderId) async {
    return await _dio.get(ApiConstants.sellerOrderDetails(sellerOrderId));
  }

  // 5. Existing Order Item Decision: accept / reject / preparing
  Future<Response> updateOrderItemStatus(int orderItemId, String status) async {
    return await _dio.post(
      ApiConstants.sellerOrderItemDecision(orderItemId, status),
    );
  }
}
