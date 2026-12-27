import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';

class LocalUserException implements Exception {
  const LocalUserException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LocalUserService {
  static const _timeout = Duration(seconds: 15);

  static Future<List<Map<String, dynamic>>> loadUsers() async {
    final response = await _request('GET', 'api/users');
    return _rows(response['users'], 'users');
  }

  static Future<Map<String, dynamic>> addUser({
    required String fullName,
    required String username,
    required String password,
    required String phone,
    required String role,
  }) async {
    final response = await _request(
      'POST',
      'api/users',
      body: {
        'full_name': fullName,
        'username': username,
        'password': password,
        'phone': phone,
        'role': role,
      },
    );
    return _object(response['user'], 'user');
  }

  static Future<void> deleteUser(String userId) async {
    await _request('DELETE', 'api/users/$userId');
  }

  static Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final client = HttpClient();
    try {
      return await (() async {
        final request = await client.openUrl(method, TestEnvironment.localApiUri(path));
        if (body != null) {
          request.headers.contentType = ContentType.json;
          request.add(utf8.encode(jsonEncode(body)));
        }
        final response = await request.close();
        final text = await utf8.decoder.bind(response).join();
        final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
        if (decoded is! Map) throw const LocalUserException('The local server returned an invalid user response.');

        final result = Map<String, dynamic>.from(decoded);
        if (response.statusCode < 200 || response.statusCode >= 300 || result['success'] != true) {
          throw LocalUserException(
            result['message'] is String ? result['message'] as String : 'Local user request failed (${response.statusCode}).',
          );
        }
        return result;
      })().timeout(_timeout);
    } on TimeoutException {
      throw const LocalUserException('The local server did not respond in time.');
    } on SocketException catch (error) {
      throw LocalUserException('Could not reach the local server: ${error.message}');
    } on FormatException {
      throw const LocalUserException('The local server returned an invalid user response.');
    } finally {
      client.close(force: true);
    }
  }

  static List<Map<String, dynamic>> _rows(dynamic value, String name) {
    if (value is! List) throw LocalUserException('Local response is missing $name.');
    return value.map((row) => _object(row, name)).toList(growable: false);
  }

  static Map<String, dynamic> _object(dynamic value, String name) {
    if (value is! Map) throw LocalUserException('Local response contains an invalid $name.');
    return Map<String, dynamic>.from(value);
  }
}
