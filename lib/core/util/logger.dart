import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

/// Holds lightweight runtime context (active screen and user ID) and extracts
/// the calling Dart function in debug/profile builds.
class ApiLogContext {
  ApiLogContext._();

  static final ApiLogContext instance = ApiLogContext._();

  String _currentScreen = 'AppStartup';
  String? _currentUserId;

  String get currentScreen => _currentScreen;
  String? get currentUserId => _currentUserId;

  void setUserId(String? userId) {
    final trimmed = userId?.trim();
    _currentUserId = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
  }

  void clearUserId() {
    _currentUserId = null;
  }

  void setScreen(String screenName) {
    final trimmed = screenName.trim();
    if (trimmed.isNotEmpty) {
      _currentScreen = trimmed;
    }
  }

  void setMainTab(String tabLabel) {
    final trimmed = tabLabel.trim();
    if (trimmed.isNotEmpty) {
      _currentScreen = 'MainScreen/$trimmed';
    }
  }

  /// Synchronously inspects [StackTrace.current] in non-release builds to
  /// identify the Dart function initiating an API request.
  String captureCallerFunction([StackTrace? stackTrace]) {
    if (kReleaseMode) return 'release';

    final lines = (stackTrace ?? StackTrace.current).toString().split('\n');
    final frameRegex = RegExp(r'^#\d+\s+(.+?)\s+\((.+?)\)\s*$');
    final candidates = <String>[];

    for (final raw in lines) {
      final match = frameRegex.firstMatch(raw.trim());
      if (match == null) continue;

      var symbol = match.group(1)!.trim();
      final location = match.group(2)!.trim();

      if (location.startsWith('dart:') ||
          location.startsWith('package:flutter/') ||
          location.startsWith('package:flutter_test/') ||
          location.startsWith('package:dio/') ||
          location.startsWith('package:riverpod/') ||
          location.startsWith('package:flutter_riverpod/') ||
          location.contains('core/network/api_client.dart') ||
          location.contains('core/util/logger.dart')) {
        continue;
      }

      symbol = symbol
          .replaceAll('.<anonymous closure>', '')
          .replaceAll('<anonymous closure>', '')
          .replaceAll(RegExp(r'\.+$'), '');
      if (symbol.isEmpty) continue;

      candidates.add(symbol);
      // Prefer the caller right above the service/repository layer when present.
      final isService = location.contains('/data/services/') ||
          symbol.contains('Service.') ||
          symbol.contains('Repository.');
      if (!isService) {
        return symbol;
      }
      if (candidates.length >= 4) break;
    }

    return candidates.isNotEmpty ? candidates.last : 'unknown';
  }
}

/// Simple Dio interceptor that assigns a unique Request ID and logs
/// HTTP method, endpoint, screen, caller function, status code, duration,
/// and errors without logging sensitive tokens or request bodies.
class ApiLoggerInterceptor extends Interceptor {
  ApiLoggerInterceptor({void Function(String message)? logSink})
      : _logSink = logSink ?? _defaultLogSink;

  static const String extraCallerKey = 'caller';
  static const String extraScreenKey = 'screen';
  static const String extraRequestIdKey = 'requestId';
  static const String extraStopwatchKey = 'stopwatch';
  static const String extraIsExternalKey = 'isExternal';

  static const Uuid _uuid = Uuid();
  final void Function(String message) _logSink;

  static void _defaultLogSink(String message) {
    if (kDebugMode) {
      debugPrint(message);
    }
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final ctx = ApiLogContext.instance;
    final requestId =
        (options.extra[extraRequestIdKey] as String?) ?? _uuid.v4();
    final screen =
        (options.extra[extraScreenKey] as String?) ?? ctx.currentScreen;
    final caller = (options.extra[extraCallerKey] as String?) ?? 'unknown';
    final isExternal = options.extra[extraIsExternalKey] == true;

    options.extra[extraRequestIdKey] = requestId;
    options.extra[extraScreenKey] = screen;
    options.extra[extraCallerKey] = caller;
    options.extra[extraStopwatchKey] = Stopwatch()..start();

    if (!isExternal) {
      options.headers['X-Request-Id'] = requestId;
      options.headers['X-Client-Screen'] = screen;
      options.headers['X-Client-Function'] = caller;
    }

    _logSink(
      '[API REQUEST]\n'
      'Request ID: $requestId\n'
      'User ID: ${ctx.currentUserId ?? 'anonymous'}\n'
      'Screen: $screen\n'
      'Flutter Function: $caller\n'
      'Method: ${options.method.toUpperCase()}\n'
      'Endpoint: ${_safeEndpoint(options.uri)}',
    );

    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final opts = response.requestOptions;
    final sw = opts.extra[extraStopwatchKey] as Stopwatch?;
    sw?.stop();

    _logSink(
      '[API RESPONSE]\n'
      'Request ID: ${opts.extra[extraRequestIdKey] ?? '-'}\n'
      'Method: ${opts.method.toUpperCase()}\n'
      'Endpoint: ${_safeEndpoint(opts.uri)}\n'
      'Status: ${response.statusCode ?? 0}\n'
      'Duration: ${sw?.elapsedMilliseconds ?? 0}ms',
    );

    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final opts = err.requestOptions;
    final sw = opts.extra[extraStopwatchKey] as Stopwatch?;
    sw?.stop();

    _logSink(
      '[API ERROR]\n'
      'Request ID: ${opts.extra[extraRequestIdKey] ?? '-'}\n'
      'Method: ${opts.method.toUpperCase()}\n'
      'Endpoint: ${_safeEndpoint(opts.uri)}\n'
      'Status: ${err.response?.statusCode ?? err.type.name}\n'
      'Duration: ${sw?.elapsedMilliseconds ?? 0}ms\n'
      'Error: ${err.message ?? err.error}',
    );

    handler.next(err);
  }

  static String _safeEndpoint(Uri uri) => uri.path.isEmpty ? '/' : uri.path;
}
