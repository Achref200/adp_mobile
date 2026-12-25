import 'package:adp_mobile/core/storage/secure_session_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// What went wrong, in words that can be shown as they are.
class ApiException implements Exception {
  const ApiException(this.message, {this.code = 'unknown', this.status});
  final String message, code;
  final int? status;
  bool get offline => code == 'offline';
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this.store, {Dio? dio}) : _dio = dio ?? Dio(BaseOptions(baseUrl: baseUrl, connectTimeout: const Duration(seconds: 12), receiveTimeout: const Duration(seconds: 25)));

  /// Same address as the page on the web; given at build time for the phones.
  /// The website always talks to the server it came from. Only the phone apps need an address.
  static const baseUrl = kIsWeb ? '' : String.fromEnvironment('ADP_API_URL', defaultValue: 'http://10.0.2.2:8080');
  static String resolve(String url) => url.startsWith('/') ? '$baseUrl$url' : url;

  final SecureSessionStore store;
  final Dio _dio;
  Future<bool>? _refreshing;

  /// Called when the session is really over, not when the network is.
  VoidCallback? onSessionEnded;

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) => _send('GET', path, query: query);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body ?? const <String, dynamic>{});
  Future<dynamic> put(String path, Object body) => _send('PUT', path, body: body);
  Future<dynamic> patch(String path, Object body) => _send('PATCH', path, body: body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(String method, String path, {Object? body, Map<String, dynamic>? query}) async {
    Future<Response<dynamic>> attempt() async {
      final token = await store.readToken();
      return _dio.request<dynamic>(path, data: body, queryParameters: query, options: Options(method: method, headers: {if (token != null) 'Authorization': 'Bearer $token'}));
    }

    try {
      return (await attempt()).data;
    } on DioException catch (error) {
      final canRefresh = error.response?.statusCode == 401 && (!path.startsWith('/v1/auth/') || path == '/v1/auth/change-password') && await store.readRefreshToken() != null;
      if (!canRefresh || !await refresh()) throw _explain(error);
      try {
        return (await attempt()).data;
      } on DioException catch (again) {
        throw _explain(again);
      }
    }
  }

  /// A refresh token works once, so requests that fail together share one renewal.
  Future<bool> refresh() => _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<bool> _refresh() async {
    final token = await store.readRefreshToken();
    if (token == null) return false;
    try {
      final response = await _dio.post<dynamic>('/v1/auth/refresh', data: {'refreshToken': token});
      await store.saveSession(accessToken: response.data['accessToken'] as String, refreshToken: response.data['refreshToken'] as String);
      return true;
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        await store.clear();
        onSessionEnded?.call();
      }
      return false;
    }
  }

  static ApiException _explain(DioException error) {
    final data = error.response?.data;
    if (data is Map && data['error'] is Map) {
      final body = data['error'] as Map;
      return ApiException('${body['message']}', code: '${body['code']}', status: error.response?.statusCode);
    }
    if (error.response == null) return const ApiException('Pas de connexion. Vérifiez votre réseau puis réessayez.', code: 'offline');
    return ApiException('Le service est momentanément indisponible. Réessayez dans un instant.', status: error.response?.statusCode);
  }
}
