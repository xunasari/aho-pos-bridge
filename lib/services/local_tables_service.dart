import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';

class LocalTablesOverview {
  const LocalTablesOverview({required this.tables});

  final List<Map<String, dynamic>> tables;
}

class LocalTablesService {
  static const _requestTimeout = Duration(seconds: 10);

  static Future<List<Map<String, dynamic>>> loadManagedTables() async {
    final decoded = await _managementRequest('GET', 'api/tables');
    final tables = decoded['tables'];

    if (tables is! List) {
      throw const FormatException('Local table list response is missing tables.');
    }

    return tables.map(_readTable).toList(growable: false);
  }

  static Future<void> addManagedTable() async {
    await _managementRequest('POST', 'api/manage-tables');
  }

  static Future<void> deactivateManagedTable(int tableNumber) async {
    await _managementRequest('DELETE', 'api/manage-tables/$tableNumber');
  }

  static Future<LocalTablesOverview> loadOverview() async {
    final client = HttpClient();

    try {
      final request = await client.getUrl(TestEnvironment.localApiUri('api/tables/overview'));
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();

      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Local tables request failed (${response.statusCode}).');
      }

      final decoded = jsonDecode(body);

      if (decoded is! Map || decoded['success'] != true) {
        throw const FormatException('Local tables response was unsuccessful.');
      }

      final tables = decoded['tables'];

      if (tables is! List) {
        throw const FormatException('Local tables response is missing tables.');
      }

      return LocalTablesOverview(
        tables: tables.map(_normalizeTable).toList(growable: false),
      );
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> updateTableStatus({
    required int tableNumber,
    required String status,
  }) async {
    final client = HttpClient()..connectionTimeout = _requestTimeout;

    try {
      final request = await client
          .patchUrl(TestEnvironment.localApiUri('api/tables/$tableNumber/status'))
          .timeout(_requestTimeout);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'status': status}));

      final response = await request.close().timeout(_requestTimeout);
      final body = await utf8.decoder.bind(response).join().timeout(
        _requestTimeout,
      );
      final decoded = jsonDecode(body);

      if (response.statusCode != HttpStatus.ok) {
        final message = decoded is Map ? decoded['message'] : null;
        throw HttpException(
          message?.toString() ?? 'Local table status update failed.',
        );
      }

      if (decoded is! Map || decoded['success'] != true) {
        throw const FormatException('Local table status update was unsuccessful.');
      }
    } on TimeoutException {
      throw HttpException('Local table status update timed out.');
    } finally {
      client.close(force: true);
    }
  }

  static Future<Map<String, dynamic>> _managementRequest(
    String method,
    String path,
  ) async {
    final client = HttpClient()..connectionTimeout = _requestTimeout;

    try {
      final request = await client
          .openUrl(method, TestEnvironment.localApiUri(path))
          .timeout(_requestTimeout);
      final response = await request.close().timeout(_requestTimeout);
      final body = await utf8.decoder.bind(response).join().timeout(
        _requestTimeout,
      );
      final decoded = jsonDecode(body);

      if (response.statusCode != HttpStatus.ok) {
        final message = decoded is Map ? decoded['message'] : null;
        throw HttpException(
          message?.toString() ?? 'Local table management request failed.',
        );
      }

      if (decoded is! Map || decoded['success'] != true) {
        throw const FormatException('Local table management response was unsuccessful.');
      }

      return Map<String, dynamic>.from(decoded);
    } on TimeoutException {
      throw HttpException('Local table management request timed out.');
    } finally {
      client.close(force: true);
    }
  }

  static Map<String, dynamic> _readTable(dynamic value) {
    if (value is! Map) {
      throw const FormatException('Local table list response contains an invalid table.');
    }

    return Map<String, dynamic>.from(value);
  }

  static Map<String, dynamic> _normalizeTable(dynamic value) {
    if (value is! Map) {
      throw const FormatException('Local tables response contains an invalid table.');
    }

    final table = Map<String, dynamic>.from(value);
    table['table_number'] = _readInteger(table['table_number'], 'table_number');

    final orderValue = table['order'];

    if (orderValue == null) return table;

    if (orderValue is! Map) {
      throw const FormatException('Local tables response contains an invalid order.');
    }

    final order = Map<String, dynamic>.from(orderValue);
    order['subtotal'] = _readNumber(order['subtotal'], 'subtotal');
    order['discount'] = _readNumber(order['discount'], 'discount');
    order['total'] = _readNumber(order['total'], 'total');

    final itemsValue = order['items'];

    if (itemsValue is! List) {
      throw const FormatException('Local tables response contains invalid order items.');
    }

    order['items'] = itemsValue.map((itemValue) {
      if (itemValue is! Map) {
        throw const FormatException('Local tables response contains an invalid order item.');
      }

      final item = Map<String, dynamic>.from(itemValue);
      item['quantity'] = _readInteger(item['quantity'], 'quantity');
      item['unit_price'] = _readNumber(item['unit_price'], 'unit_price');
      return item;
    }).toList(growable: false);
    table['order'] = order;

    return table;
  }

  static num _readNumber(dynamic value, String fieldName) {
    if (value is num) return value;

    if (value is String) {
      final parsed = num.tryParse(value);

      if (parsed != null) return parsed;
    }

    throw FormatException('Local tables field $fieldName is not numeric.');
  }

  static int _readInteger(dynamic value, String fieldName) {
    final number = _readNumber(value, fieldName);

    if (number != number.toInt()) {
      throw FormatException('Local tables field $fieldName is not an integer.');
    }

    return number.toInt();
  }
}
