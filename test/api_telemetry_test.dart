import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/core/network/api_client.dart';
import 'package:my_app/core/util/logger.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> capturedOptions = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    capturedOptions.add(options);
    return handler(options);
  }
}

class _FakeUserApiService {
  _FakeUserApiService(this.client);
  final ApiClient client;

  Future<dynamic> getUserById(String id) {
    return client.get('https://api.example.com/api/users/$id', token: 'secret-jwt');
  }
}

Future<dynamic> _loadChatUser(_FakeUserApiService service, String id) {
  return service.getUserById(id);
}

void main() {
  setUp(() {
    ApiLogContext.instance.setUserId('12345');
    ApiLogContext.instance.setScreen('ChatScreen');
  });

  test('Dio ApiClient supports GET, POST, PATCH, DELETE and logs request/response', () async {
    final logs = <String>[];
    final dio = Dio(BaseOptions(validateStatus: (s) => s != null));
    final adapter = _MockAdapter((options) async {
      return ResponseBody.fromString(
        jsonEncode({'success': true, 'method': options.method}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(ApiLoggerInterceptor(logSink: logs.add));

    final client = ApiClient.forTesting(dio: dio);

    final getRes = await client.get('https://api.example.com/api/users/123', token: 'jwt-abc');
    final postRes = await client.post('https://api.example.com/api/users', {'name': 'Alice'}, token: 'jwt-abc');
    final patchRes = await client.patch('https://api.example.com/api/users/update-profile', {'bio': 'hi', 'token': 'jwt-patch'});
    final deleteRes = await client.delete('https://api.example.com/api/users/123/friend', token: 'jwt-abc');

    expect(getRes['method'], 'GET');
    expect(postRes['method'], 'POST');
    expect(patchRes['method'], 'PATCH');
    expect(deleteRes['method'], 'DELETE');

    expect(adapter.capturedOptions.first.headers['X-Request-Id'], isNotEmpty);
    expect(adapter.capturedOptions.first.headers['X-Client-Screen'], 'ChatScreen');
    expect(adapter.capturedOptions[2].headers['Authorization'], 'Bearer jwt-patch');

    final combined = logs.join('\n');
    expect(combined, contains('[API REQUEST]'));
    expect(combined, contains('[API RESPONSE]'));
    expect(combined, contains('User ID: 12345'));
    expect(combined, contains('Screen: ChatScreen'));
    expect(combined, isNot(contains('jwt-abc')));
    expect(combined, isNot(contains('jwt-patch')));
  });

  test('Preserves 4xx JSON responses and captures Dart caller function', () async {
    final logs = <String>[];
    final dio = Dio(BaseOptions(validateStatus: (s) => s != null));
    dio.httpClientAdapter = _MockAdapter((_) async {
      return ResponseBody.fromString(
        jsonEncode({'success': false, 'message': 'Not found'}),
        404,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });
    dio.interceptors.add(ApiLoggerInterceptor(logSink: logs.add));

    final client = ApiClient.forTesting(dio: dio);
    final res = await _loadChatUser(_FakeUserApiService(client), '123');

    expect(res['success'], isFalse);
    expect(logs.join('\n'), contains('Flutter Function: _loadChatUser'));
    expect(logs.join('\n'), contains('Status: 404'));
  });
}
