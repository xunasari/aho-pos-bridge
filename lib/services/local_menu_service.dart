import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';

class LocalMenuData {
  const LocalMenuData({required this.categories, required this.menuItems});

  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> menuItems;
}

class LocalMenuService {
  static String? resolveImageUrl(dynamic imageUrl) {
    final value = imageUrl?.toString().trim();
    if (value == null || value.isEmpty) return null;

    final uri = Uri.tryParse(value);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      return value;
    }

    if (value.startsWith('/')) {
      final baseUrl = TestEnvironment.localApiBaseUrl.trim();
      if (baseUrl.isEmpty) return null;
      return '${baseUrl.replaceFirst(RegExp(r'/$'), '')}$value';
    }

    return value;
  }

  static Future<LocalMenuData> loadMenu() async {
    final client = HttpClient();

    try {
      final request = await client.getUrl(TestEnvironment.localApiUri('api/menu'));
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();

      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Local menu request failed (${response.statusCode}).');
      }

      final decoded = jsonDecode(body);

      if (decoded is! Map || decoded['success'] != true) {
        throw const FormatException('Local menu response was unsuccessful.');
      }

      return LocalMenuData(
        categories: _readRows(
          decoded['categories'],
          'categories',
          integerFields: const ['sort_order'],
        ),
        menuItems: _readRows(
          decoded['menuItems'],
          'menuItems',
          numericFields: const [
            'price',
            'price_normal',
            'price_special',
            'price_vip',
          ],
          integerFields: const ['sort_order'],
        ),
      );
    } finally {
      client.close(force: true);
    }
  }

  static List<Map<String, dynamic>> _readRows(
    dynamic value,
    String fieldName, {
    List<String> numericFields = const [],
    List<String> integerFields = const [],
  }) {
    if (value is! List) {
      throw FormatException('Local menu response is missing $fieldName.');
    }

    return value.map((row) {
      if (row is! Map) {
        throw FormatException('Local menu $fieldName contains an invalid row.');
      }

      final normalizedRow = Map<String, dynamic>.from(row);

      for (final field in numericFields) {
        normalizedRow[field] = _readNumber(normalizedRow[field], field);
      }

      for (final field in integerFields) {
        normalizedRow[field] = _readInteger(normalizedRow[field], field);
      }

      return normalizedRow;
    }).toList(growable: false);
  }

  static num _readNumber(dynamic value, String fieldName) {
    if (value is num) return value;

    if (value is String) {
      final parsed = num.tryParse(value);

      if (parsed != null) return parsed;
    }

    throw FormatException('Local menu field $fieldName is not numeric.');
  }

  static int _readInteger(dynamic value, String fieldName) {
    final number = _readNumber(value, fieldName);

    if (number != number.toInt()) {
      throw FormatException('Local menu field $fieldName is not an integer.');
    }

    return number.toInt();
  }
}
