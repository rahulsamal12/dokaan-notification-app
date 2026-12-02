import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/order_models.dart';
import '../services/api_constants.dart';
import '../services/api_service.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService _apiService = ApiService();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  bool _isLoading = false;
  String? _token;
  SellerUser? _currentUser;
  List<StoreModel> _stores = [];
  StoreModel? _selectedStore;
  String? _errorMessage;
  String? _rememberedEmail;

  bool get isLoading => _isLoading;
  bool get isAuthenticated => _token != null && _token!.isNotEmpty;
  SellerUser? get currentUser => _currentUser;
  List<StoreModel> get stores => _stores;
  StoreModel? get selectedStore => _selectedStore;
  String? get errorMessage => _errorMessage;
  String? get rememberedEmail => _rememberedEmail;
  String get serverBaseUrl => ApiConstants.productionBaseUrl;

  AuthProvider() {
    loadSavedSession();
  }

  Future<void> loadSavedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _rememberedEmail = prefs.getString('remembered_email');
      final rememberMe = prefs.getBool('remember_me') ?? false;

      // If Remember Me was enabled, restore token and user data
      if (rememberMe) {
        _token = await _secureStorage.read(key: 'auth_token');
        final userData = prefs.getString('user_data');
        final storeId = prefs.getInt('selected_store_id');

        if (_token != null && _token!.isNotEmpty) {
          _apiService.setAuthToken(_token);
          if (userData != null) {
            try {
              _currentUser = SellerUser.fromJson(jsonDecode(userData));
            } catch (_) {}
          }
          notifyListeners();
          await fetchSellerStores(savedStoreId: storeId);
        }
      } else {
        // If Remember Me was disabled, clear any token from secure storage
        await _secureStorage.delete(key: 'auth_token');
        _token = null;
        _currentUser = null;
        _apiService.setAuthToken(null);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error loading saved session: $e');
    }
  }

  Future<bool> login(String identifier, String password, {bool rememberMe = true}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiService.login(identifier, password);
      final data = response.data;

      if (data is Map<String, dynamic> && data['success'] == true) {
        _token = data['access_token'];
        _apiService.setAuthToken(_token);

        if (data['data'] != null) {
          _currentUser = SellerUser.fromJson(data['data']);
        }

        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('remember_me', rememberMe);

        if (rememberMe) {
          // Store token in encrypted hardware storage
          if (_token != null) {
            await _secureStorage.write(key: 'auth_token', value: _token);
          }
          await prefs.setString('remembered_email', identifier);
          _rememberedEmail = identifier;

          if (_currentUser != null) {
            await prefs.setString('user_data', jsonEncode(_currentUser!.toJson()));
          }
        } else {
          // Do not retain session across restarts
          await _secureStorage.delete(key: 'auth_token');
          await prefs.remove('user_data');
          await prefs.remove('remembered_email');
          _rememberedEmail = null;
        }

        // Fetch authorized stores immediately upon successful login
        await fetchSellerStores();

        _isLoading = false;
        notifyListeners();
        return true;
      } else {
        final message = (data is Map<String, dynamic>)
            ? (data['message']?.toString() ?? 'Invalid credentials')
            : 'Authentication failed. Please check credentials.';
        _errorMessage = message;
        _isLoading = false;
        notifyListeners();
        return false;
      }
    } on DioException catch (dioErr) {
      if (dioErr.response != null && dioErr.response?.data != null) {
        final resData = dioErr.response!.data;
        if (resData is Map<String, dynamic> && resData['message'] != null) {
          _errorMessage = resData['message'].toString();
        } else {
          _errorMessage = 'Invalid credentials or access denied (${dioErr.response?.statusCode}).';
        }
      } else if (dioErr.type == DioExceptionType.connectionTimeout ||
          dioErr.type == DioExceptionType.receiveTimeout) {
        _errorMessage = 'Connection timed out. Please check your network connection.';
      } else {
        _errorMessage = 'Unable to connect to production server. Please check your internet connection.';
      }
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Login error: ${e.toString()}';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> fetchSellerStores({int? savedStoreId}) async {
    try {
      final res = await _apiService.getStores();
      if (res.data['success'] == true && res.data['data'] != null) {
        final List storeList = res.data['data']['data'] ?? [];
        _stores = storeList.map((s) => StoreModel.fromJson(s as Map<String, dynamic>)).toList();

        if (_stores.isNotEmpty) {
          if (savedStoreId != null) {
            _selectedStore = _stores.firstWhere(
              (s) => s.id == savedStoreId,
              orElse: () => _stores.first,
            );
          } else if (_selectedStore != null) {
            // Keep selected store reference updated with fresh server status
            _selectedStore = _stores.firstWhere(
              (s) => s.id == _selectedStore!.id,
              orElse: () => _stores.first,
            );
          } else {
            // Automatically select first store
            _selectedStore = _stores.first;
          }
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error loading seller stores: $e');
    }
  }

  void updateSelectedStoreStatus(bool isOnline) {
    if (_selectedStore != null) {
      _selectedStore = _selectedStore!.copyWith(
        status: isOnline ? 'online' : 'offline',
        isOnline: isOnline,
      );
      // Update in stores list too
      final index = _stores.indexWhere((s) => s.id == _selectedStore!.id);
      if (index != -1) {
        _stores[index] = _selectedStore!;
      }
      notifyListeners();
    }
  }

  Future<void> selectStore(StoreModel store) async {
    _selectedStore = store;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('selected_store_id', store.id);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await _apiService.logout();
    } catch (_) {}

    _token = null;
    _currentUser = null;
    _stores = [];
    _selectedStore = null;
    _apiService.setAuthToken(null);

    await _secureStorage.delete(key: 'auth_token');

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user_data');
    await prefs.remove('selected_store_id');

    notifyListeners();
  }
}
