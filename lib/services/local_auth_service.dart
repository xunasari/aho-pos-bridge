import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';

enum LocalAuthFailure {
  invalidCredentials,
  serverUnavailable,
  serverError,
  configurationError,
}

class LocalAuthResult {
  const LocalAuthResult._success({
    required this.username,
    required this.role,
  }) : failure = null;

  const LocalAuthResult._failure(this.failure)
    : username = null,
      role = null;

  final String? username;
  final String? role;
  final LocalAuthFailure? failure;

  bool get isSuccess => failure == null;
}

class LocalAuthService {
  static const _requestTimeout = Duration(seconds: 10);

  static Future<LocalAuthResult> login({
    required String username,
    required String password,
  }) async {
    final client = HttpClient()..connectionTimeout = _requestTimeout;

    try {
      final request = await client
          .postUrl(TestEnvironment.localApiUri('api/auth/login'))
          .timeout(_requestTimeout);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({
        'username': username.trim(),
        'password': password.trim(),
      }));

      final response = await request.close().timeout(_requestTimeout);
      final body = await utf8.decoder.bind(response).join().timeout(
        _requestTimeout,
      );
      final decoded = jsonDecode(body);

      if (response.statusCode == HttpStatus.ok) {
        return _readSuccess(decoded);
      }

      if (response.statusCode == HttpStatus.badRequest ||
          response.statusCode == HttpStatus.unauthorized) {
        return const LocalAuthResult._failure(
          LocalAuthFailure.invalidCredentials,
        );
      }

      if (response.statusCode == HttpStatus.notFound) {
        return const LocalAuthResult._failure(
          LocalAuthFailure.configurationError,
        );
      }

      return const LocalAuthResult._failure(LocalAuthFailure.serverError);
    } on SocketException {
      return const LocalAuthResult._failure(
        LocalAuthFailure.serverUnavailable,
      );
    } on TimeoutException {
      return const LocalAuthResult._failure(
        LocalAuthFailure.serverUnavailable,
      );
    } on StateError {
      return const LocalAuthResult._failure(
        LocalAuthFailure.configurationError,
      );
    } on HttpException {
      return const LocalAuthResult._failure(LocalAuthFailure.serverUnavailable);
    } on FormatException {
      return const LocalAuthResult._failure(LocalAuthFailure.serverError);
    } finally {
      client.close(force: true);
    }
  }

  static LocalAuthResult _readSuccess(dynamic decoded) {
    if (decoded is! Map || decoded['success'] != true) {
      return const LocalAuthResult._failure(LocalAuthFailure.serverError);
    }

    final user = decoded['user'];

    if (user is! Map || user['username'] is! String || user['role'] is! String) {
      return const LocalAuthResult._failure(LocalAuthFailure.serverError);
    }

    return LocalAuthResult._success(
      username: user['username'] as String,
      role: user['role'] as String,
    );
  }
}
