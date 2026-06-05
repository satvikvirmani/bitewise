import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../services/storage_service.dart';
import '../../config/env.dart';

/// API Service — Dio HTTP client with JWT injection and token refresh.
/// All API calls go through this service.
class ApiService {
  late final Dio _dio;
  final StorageService _storage;

  ApiService(this._storage) {
    _dio = Dio(
      BaseOptions(
        baseUrl: Env.apiBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    // ─── Request Interceptor: JWT injection ─────────────────
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final jwt = await _storage.getJwt();
          if (jwt != null) {
            options.headers['Authorization'] = 'Bearer $jwt';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          // Auto-retry on 401 (token expired)
          if (error.response?.statusCode == 401) {
            // TODO: Implement token refresh when real OAuth is available
            // For now, just pass the error through
            debugPrint('API: 401 Unauthorized — token may be expired');
          }
          handler.next(error);
        },
      ),
    );
  }

  // ─── Auth Endpoints ────────────────────────────────────────────

  Future<Map<String, dynamic>> login() async {
    final response = await _dio.get('/auth/login');
    return response.data;
  }

  Future<Map<String, dynamic>> authCallback({
    required String code,
    required String state,
  }) async {
    final response = await _dio.post('/auth/callback', data: {
      'code': code,
      'state': state,
    });
    return response.data;
  }

  /// Poll the backend for the result of a pending OAuth flow.
  /// Returns { status: 'pending' | 'complete' | 'error', jwt?, user?, message? }
  Future<Map<String, dynamic>> pollAuth(String state) async {
    final response = await _dio.get('/auth/poll/$state');
    return response.data;
  }

  Future<void> logout() async {
    await _dio.post('/auth/logout');
  }

  Future<Map<String, dynamic>> getMe() async {
    final response = await _dio.get('/auth/me');
    return response.data;
  }

  // ─── User Endpoints ────────────────────────────────────────────

  Future<Map<String, dynamic>> getProfile() async {
    final response = await _dio.get('/user/profile');
    return response.data;
  }

  /// Trigger a Swiggy MCP get_addresses sync and return the address list.
  /// Called after login so the user's Swiggy addresses are available immediately.
  Future<Map<String, dynamic>> syncAddresses() async {
    final response = await _dio.get('/user/addresses/sync');
    return response.data;
  }

  Future<Map<String, dynamic>> updateProfile({
    String? name,
    String? dietPref,
  }) async {
    final data = <String, dynamic>{};
    if (name != null) data['name'] = name;
    if (dietPref != null) data['dietPref'] = dietPref;

    final response = await _dio.patch('/user/profile', data: data);
    return response.data;
  }

  Future<Map<String, dynamic>> addAddress({
    required String fullAddress,
    String? label,
    bool isDefault = false,
  }) async {
    final response = await _dio.post('/user/addresses', data: {
      'fullAddress': fullAddress,
      'label': label,
      'isDefault': isDefault,
    });
    return response.data;
  }

  // ─── Agent Endpoints ───────────────────────────────────────────

  Future<Map<String, dynamic>> submitPrompt(String prompt) async {
    final response = await _dio.post('/agent/prompt', data: {
      'prompt': prompt,
    });
    return response.data;
  }

  Future<Map<String, dynamic>> submitClarification({
    required String sessionId,
    required String response,
  }) async {
    final resp = await _dio.post('/agent/clarify', data: {
      'session_id': sessionId,
      'response': response,
    });
    return resp.data;
  }

  Future<Map<String, dynamic>> confirmOrder({
    required String sessionId,
    required String restaurantId,
    String? itemId,
  }) async {
    final response = await _dio.post('/agent/confirm', data: {
      'session_id': sessionId,
      'restaurant_id': restaurantId,
      'item_id': itemId,
    });
    return response.data;
  }

  // ─── Order Endpoints ───────────────────────────────────────────

  Future<Map<String, dynamic>> getOrders() async {
    final response = await _dio.get('/orders');
    return response.data;
  }

  Future<Map<String, dynamic>> getOrderStatus(String orderId) async {
    final response = await _dio.get('/orders/$orderId/status');
    return response.data;
  }

  Future<Map<String, dynamic>> getOrderDetails(String orderId) async {
    final response = await _dio.get('/orders/$orderId');
    return response.data;
  }

  Future<Map<String, dynamic>> reorder(String orderId) async {
    final response = await _dio.post('/orders/$orderId/reorder');
    return response.data;
  }

  Future<void> submitFeedback(String orderId, int rating) async {
    await _dio.post('/orders/$orderId/feedback', data: {
      'rating': rating,
    });
  }
}
