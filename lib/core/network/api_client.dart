import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:my_app/core/util/logger.dart';

/// Centralized HTTP client backed by a single shared [Dio] instance.
class ApiClient {
  factory ApiClient() => _instance;

  ApiClient._internal()
      : _dio = _createDio(),
        _externalDio = _createDio();

  /// Creates an isolated [ApiClient] instance (primarily for unit tests).
  ApiClient.forTesting({Dio? dio, Dio? externalDio})
      : _dio = dio ?? _createDio(),
        _externalDio = externalDio ?? _createDio();

  static final ApiClient _instance = ApiClient._internal();

  final Dio _dio;
  final Dio _externalDio;

  Dio get dio => _dio;

  static Dio _createDio() {
    final instance = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
        // Preserve existing `http` behavior: return JSON payloads on 4xx/5xx.
        validateStatus: (status) => status != null,
      ),
    );
    instance.interceptors.add(ApiLoggerInterceptor());
    return instance;
  }

  Map<String, dynamic> _buildExtra(
    String caller, {
    bool isExternal = false,
    Map<String, dynamic>? existingExtra,
  }) {
    return <String, dynamic>{
      if (existingExtra != null) ...existingExtra,
      ApiLoggerInterceptor.extraCallerKey: caller,
      ApiLoggerInterceptor.extraScreenKey: ApiLogContext.instance.currentScreen,
      if (isExternal) ApiLoggerInterceptor.extraIsExternalKey: true,
    };
  }

  Map<String, dynamic> _buildHeaders(
    String? token, {
    Map<String, dynamic>? extraHeaders,
  }) {
    return <String, dynamic>{
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (extraHeaders != null) ...extraHeaders,
    };
  }

  dynamic _decodeResponseData(dynamic data) {
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return null;
      return jsonDecode(trimmed);
    }
    return data;
  }

  Future<dynamic> post(
    String url,
    Map<String, dynamic> body, {
    String? token,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    final caller = ApiLogContext.instance.captureCallerFunction();
    final response = await _dio.post<dynamic>(
      url,
      data: body,
      queryParameters: queryParameters,
      options: (options ?? Options()).copyWith(
        headers: _buildHeaders(token, extraHeaders: options?.headers),
        extra: _buildExtra(caller, existingExtra: options?.extra),
      ),
    );
    return _decodeResponseData(response.data);
  }

  Future<dynamic> get(
    String url, {
    String? token,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    final caller = ApiLogContext.instance.captureCallerFunction();
    final response = await _dio.get<dynamic>(
      url,
      queryParameters: queryParameters,
      options: (options ?? Options()).copyWith(
        headers: _buildHeaders(token, extraHeaders: options?.headers),
        extra: _buildExtra(caller, existingExtra: options?.extra),
      ),
    );
    return _decodeResponseData(response.data);
  }

  Future<dynamic> delete(
    String url, {
    String? token,
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    final caller = ApiLogContext.instance.captureCallerFunction();
    final response = await _dio.delete<dynamic>(
      url,
      data: body,
      queryParameters: queryParameters,
      options: (options ?? Options()).copyWith(
        headers: _buildHeaders(token, extraHeaders: options?.headers),
        extra: _buildExtra(caller, existingExtra: options?.extra),
      ),
    );
    return _decodeResponseData(response.data);
  }

  Future<dynamic> patch(
    String url,
    Map<String, dynamic> body, {
    String? token,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    final caller = ApiLogContext.instance.captureCallerFunction();
    final resolvedToken = token ?? body['token']?.toString();
    final response = await _dio.patch<dynamic>(
      url,
      data: body,
      queryParameters: queryParameters,
      options: (options ?? Options()).copyWith(
        headers: _buildHeaders(resolvedToken, extraHeaders: options?.headers),
        extra: _buildExtra(caller, existingExtra: options?.extra),
      ),
    );
    return _decodeResponseData(response.data);
  }

  /// Uploads raw bytes to an external pre-signed URL without extra headers.
  Future<int> putBytes(
    String url,
    Uint8List bytes, {
    required String contentType,
  }) async {
    final caller = ApiLogContext.instance.captureCallerFunction();
    final response = await _externalDio.put<dynamic>(
      url,
      data: Stream.fromIterable(<Uint8List>[bytes]),
      options: Options(
        headers: <String, dynamic>{
          Headers.contentTypeHeader: contentType,
          Headers.contentLengthHeader: bytes.length,
        },
        extra: _buildExtra(caller, isExternal: true),
      ),
    );
    return response.statusCode ?? 0;
  }

  /// Downloads raw bytes from a URL (e.g. pre-signed media download URL).
  Future<Response<List<int>>> getBytes(String url) async {
    final caller = ApiLogContext.instance.captureCallerFunction();
    return _externalDio.get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        extra: _buildExtra(caller, isExternal: true),
      ),
    );
  }

  /// Opens a streaming binary download from a URL.
  Future<Response<ResponseBody>> getStream(String url) async {
    final caller = ApiLogContext.instance.captureCallerFunction();
    return _externalDio.get<ResponseBody>(
      url,
      options: Options(
        responseType: ResponseType.stream,
        extra: _buildExtra(caller, isExternal: true),
      ),
    );
  }
}
