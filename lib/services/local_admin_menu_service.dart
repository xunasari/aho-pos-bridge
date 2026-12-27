import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';

class LocalAdminMenuException implements Exception {
  const LocalAdminMenuException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LocalAdminMenuData {
  const LocalAdminMenuData({required this.categories, required this.menuItems});

  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> menuItems;
}

class LocalAdminMenuService {
  static const _timeout = Duration(seconds: 15);

  static Future<LocalAdminMenuData> loadMenu() async {
    final response = await _jsonRequest('GET', 'api/admin/menu');
    return LocalAdminMenuData(
      categories: _readRows(response['categories'], 'categories'),
      menuItems: _readRows(response['menuItems'], 'menuItems'),
    );
  }

  static Future<Map<String, dynamic>> addCategory(String name) async {
    final response = await _jsonRequest(
      'POST',
      'api/admin/menu/categories',
      body: {'name': name},
    );
    return _readObject(response['category'], 'category');
  }

  static Future<String> uploadMenuImage(String imagePath) async {
    final bytes = await File(imagePath).readAsBytes();
    final boundary = 'aho-menu-${DateTime.now().microsecondsSinceEpoch}';

    final response = await _withClient((client) async {
      final request = await client.postUrl(TestEnvironment.localApiUri('api/admin/menu/images'));
      request.headers.contentType = ContentType('multipart', 'form-data', parameters: {'boundary': boundary});
      request.add(utf8.encode('--$boundary\r\n'
          'Content-Disposition: form-data; name="image"; filename="menu-image"\r\n'
          'Content-Type: application/octet-stream\r\n\r\n'));
      request.add(bytes);
      request.add(utf8.encode('\r\n--$boundary--\r\n'));
      return _readHttpResponse(await request.close());
    });

    final imageUrl = response['imageUrl'];
    if (imageUrl is! String || !imageUrl.startsWith('/')) {
      throw const LocalAdminMenuException('The local server returned an invalid image path.');
    }
    return imageUrl;
  }

  static Future<Map<String, dynamic>> addItem({
    required String categoryId,
    required String name,
    required double priceNormal,
    required double priceSpecial,
    required double priceVip,
    String? imageUrl,
  }) async {
    final response = await _jsonRequest(
      'POST',
      'api/admin/menu/items',
      body: {
        'category_id': categoryId,
        'name': name,
        'price_normal': priceNormal,
        'price_special': priceSpecial,
        'price_vip': priceVip,
        'image_url': imageUrl,
      },
    );
    return _readObject(response['item'], 'item');
  }

  static Future<Map<String, dynamic>> updateItem({
    required String itemId,
    required String categoryId,
    required String name,
    required double priceNormal,
    required double priceSpecial,
    required double priceVip,
    required String? imageUrl,
  }) async {
    final response = await _jsonRequest(
      'PATCH',
      'api/admin/menu/items/$itemId',
      body: {
        'category_id': categoryId,
        'name': name,
        'price': priceNormal,
        'price_normal': priceNormal,
        'price_special': priceSpecial,
        'price_vip': priceVip,
        'image_url': imageUrl,
      },
    );
    return _readObject(response['item'], 'item');
  }

  static Future<void> disableItem(String itemId) async {
    await _jsonRequest('DELETE', 'api/admin/menu/items/$itemId');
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
      return _readHttpResponse(await request.close());
    });
  }

  static Future<Map<String, dynamic>> _withClient(
    Future<Map<String, dynamic>> Function(HttpClient client) action,
  ) async {
    final client = HttpClient();
    try {
      return await action(client).timeout(_timeout);
    } on TimeoutException {
      throw const LocalAdminMenuException('The local server did not respond in time.');
    } on SocketException catch (error) {
      throw LocalAdminMenuException('Could not reach the local server: ${error.message}');
    } finally {
      client.close(force: true);
    }
  }

  static Future<Map<String, dynamic>> _readHttpResponse(HttpClientResponse response) async {
    final body = await utf8.decoder.bind(response).join();
    dynamic decoded;
    try {
      decoded = body.isEmpty ? <String, dynamic>{} : jsonDecode(body);
    } on FormatException {
      throw LocalAdminMenuException('The local server returned an invalid response (${response.statusCode}).');
    }

    if (decoded is! Map) {
      throw LocalAdminMenuException('The local server returned an invalid response (${response.statusCode}).');
    }

    final result = Map<String, dynamic>.from(decoded);
    if (response.statusCode < 200 || response.statusCode >= 300 || result['success'] != true) {
      final message = result['message'];
      throw LocalAdminMenuException(
        message is String && message.isNotEmpty ? message : 'Local request failed (${response.statusCode}).',
      );
    }
    return result;
  }

  static List<Map<String, dynamic>> _readRows(dynamic value, String name) {
    if (value is! List) throw LocalAdminMenuException('Local response is missing $name.');
    return value.map((row) => _readObject(row, name)).toList(growable: false);
  }

  static Map<String, dynamic> _readObject(dynamic value, String name) {
    if (value is! Map) throw LocalAdminMenuException('Local response contains an invalid $name.');
    return Map<String, dynamic>.from(value);
  }
}
