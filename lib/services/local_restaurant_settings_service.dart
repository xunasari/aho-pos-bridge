import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';

class LocalRestaurantSettingsException implements Exception {
  const LocalRestaurantSettingsException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LocalRestaurantSettingsService {
  static const _timeout = Duration(seconds: 15);

  static Future<String?> loadLogoPath() async {
    final response = await _jsonRequest('GET', 'api/restaurant/settings');
    final settings = _object(response['settings'], 'settings');
    final logoPath = settings['logo_url'];
    return logoPath is String && logoPath.isNotEmpty ? logoPath : null;
  }

  static Future<String> uploadLogo(String imagePath) async {
    final bytes = await File(imagePath).readAsBytes();
    final boundary = 'aho-restaurant-logo-${DateTime.now().microsecondsSinceEpoch}';
    final response = await _withClient((client) async {
      final request = await client.postUrl(TestEnvironment.localApiUri('api/restaurant/logo'));
      request.headers.contentType = ContentType('multipart', 'form-data', parameters: {'boundary': boundary});
      request.add(utf8.encode('--$boundary\r\n'
          'Content-Disposition: form-data; name="image"; filename="restaurant-logo"\r\n'
          'Content-Type: application/octet-stream\r\n\r\n'));
      request.add(bytes);
      request.add(utf8.encode('\r\n--$boundary--\r\n'));
      return _readResponse(await request.close());
    });

    final imagePathResult = response['imageUrl'];
    if (imagePathResult is! String || !imagePathResult.startsWith('/uploads/restaurant/')) {
      throw const LocalRestaurantSettingsException('The local server returned an invalid restaurant logo path.');
    }
    return imagePathResult;
  }

  static Future<String> updateLogoPath(String logoPath) async {
    final response = await _jsonRequest(
      'PATCH',
      'api/restaurant/settings/logo',
      body: {'logo_url': logoPath},
    );
    final settings = _object(response['settings'], 'settings');
    final updatedPath = settings['logo_url'];
    if (updatedPath is! String || !updatedPath.startsWith('/uploads/restaurant/')) {
      throw const LocalRestaurantSettingsException('The local server returned an invalid restaurant logo path.');
    }
    return updatedPath;
  }

  static String resolveLogoUrl(String logoPath) {
    final pathUri = Uri.tryParse(logoPath);
    if (pathUri != null && pathUri.hasScheme) return logoPath;

    final baseUrl = TestEnvironment.localApiBaseUrl.trim().replaceFirst(RegExp(r'/$'), '');
    if (baseUrl.isEmpty) {
      throw StateError('LOCAL_API_BASE_URL is not configured. Set it to the restaurant server address.');
    }
    if (!logoPath.startsWith('/')) {
      throw const LocalRestaurantSettingsException('Restaurant logo path must be relative to the local server.');
    }
    return '$baseUrl$logoPath';
  }

  static Future<Map<String, dynamic>> _jsonRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) {
    return _withClient((client) async {
      final request = await client.openUrl(method, TestEnvironment.localApiUri(path));
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      return _readResponse(await request.close());
    });
  }

  static Future<Map<String, dynamic>> _withClient(
    Future<Map<String, dynamic>> Function(HttpClient client) action,
  ) async {
    final client = HttpClient();
    try {
      return await action(client).timeout(_timeout);
    } on TimeoutException {
      throw const LocalRestaurantSettingsException('The local server did not respond in time.');
    } on SocketException catch (error) {
      throw LocalRestaurantSettingsException('Could not reach the local server: ${error.message}');
    } finally {
      client.close(force: true);
    }
  }

  static Future<Map<String, dynamic>> _readResponse(HttpClientResponse response) async {
    final text = await utf8.decoder.bind(response).join();
    dynamic decoded;
    try {
      decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
    } on FormatException {
      throw LocalRestaurantSettingsException('The local server returned an invalid response (${response.statusCode}).');
    }
    if (decoded is! Map) {
      throw LocalRestaurantSettingsException('The local server returned an invalid response (${response.statusCode}).');
    }
    final result = Map<String, dynamic>.from(decoded);
    if (response.statusCode < 200 || response.statusCode >= 300 || result['success'] != true) {
      throw LocalRestaurantSettingsException(
        result['message'] is String ? result['message'] as String : 'Local restaurant settings request failed (${response.statusCode}).',
      );
    }
    return result;
  }

  static Map<String, dynamic> _object(dynamic value, String name) {
    if (value is! Map) throw LocalRestaurantSettingsException('Local response contains an invalid $name.');
    return Map<String, dynamic>.from(value);
  }
}
