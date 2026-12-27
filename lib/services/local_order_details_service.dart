import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';

class LocalOrderDetailsService {
  static Future<Map<String, dynamic>?> loadOpenOrder(int tableNumber) async {
    final client = HttpClient();

    try {
      final request = await client.getUrl(
        TestEnvironment.localApiUri('api/tables/$tableNumber/open-order'),
      );
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(body);

      if (response.statusCode == HttpStatus.notFound) return null;

      if (response.statusCode != HttpStatus.ok) {
        final message = decoded is Map ? decoded['message'] : null;
        throw HttpException(message?.toString() ?? 'Local order request failed.');
      }

      if (decoded is! Map || decoded['success'] != true || decoded['order'] is! Map) {
        throw const FormatException('Local order response was unsuccessful.');
      }

      return _normalizeOrder(decoded['order']);
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> saveChanges({
    required int tableNumber,
    required List<Map<String, dynamic>> items,
    required num discount,
  }) async {
    final client = HttpClient();

    try {
      final request = await client.postUrl(
        TestEnvironment.localApiUri('api/tables/$tableNumber/open-order/save-changes'),
      );
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({
        'items': items
            .map(
              (item) => {
                'menuItemId': item['menuItemId'],
                'priceType': item['priceType']?.toString() ?? 'normal',
                'count': item['count'],
                'price': item['price'],
              },
            )
            .toList(growable: false),
        'discount': discount,
      }));

      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(body);

      if (response.statusCode != HttpStatus.ok) {
        final message = decoded is Map ? decoded['message'] : null;
        throw HttpException(message?.toString() ?? 'Local order save failed.');
      }

      if (decoded is! Map || decoded['success'] != true) {
        throw const FormatException('Local order save response was unsuccessful.');
      }
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> completeOrder({
    required int tableNumber,
    required num subtotal,
    required num discount,
    required num total,
  }) {
    return _post(
      'api/tables/$tableNumber/open-order/complete',
      {'subtotal': subtotal, 'discount': discount, 'total': total},
      'Local order completion failed.',
    );
  }

  static Future<void> cancelOrder({required int tableNumber}) {
    return _post(
      'api/tables/$tableNumber/open-order/cancel',
      const <String, dynamic>{},
      'Local order cancellation failed.',
    );
  }

  static Future<Map<String, dynamic>?> loadPrintData(int tableNumber) async {
    final client = HttpClient();

    try {
      final request = await client.getUrl(
        TestEnvironment.localApiUri('api/tables/$tableNumber/open-order/print-data'),
      );
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(body);

      if (response.statusCode == HttpStatus.notFound) return null;

      if (response.statusCode != HttpStatus.ok) {
        final message = decoded is Map ? decoded['message'] : null;
        throw HttpException(message?.toString() ?? 'Local print data request failed.');
      }

      if (decoded is! Map || decoded['success'] != true || decoded['order'] is! Map) {
        throw const FormatException('Local print data response was unsuccessful.');
      }

      return _normalizePrintOrder(decoded['order']);
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> markPrinted({
    required String orderId,
    required List<Map<String, dynamic>> items,
  }) {
    return _post(
      'api/orders/$orderId/mark-printed',
      {
        'items': items
            .map(
              (item) => {
                'orderItemId': item['order_item_id'],
                'printedQuantity': item['quantity'],
              },
            )
            .toList(growable: false),
      },
      'Local print acknowledgement failed.',
    );
  }

  static Future<void> _post(String path, Map<String, dynamic> body, String fallbackMessage) async {
    final client = HttpClient();

    try {
      final request = await client.postUrl(TestEnvironment.localApiUri(path));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));

      final response = await request.close();
      final responseBody = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(responseBody);

      if (response.statusCode != HttpStatus.ok) {
        final message = decoded is Map ? decoded['message'] : null;
        throw HttpException(message?.toString() ?? fallbackMessage);
      }

      if (decoded is! Map || decoded['success'] != true) {
        throw FormatException(fallbackMessage);
      }
    } finally {
      client.close(force: true);
    }
  }

  static Map<String, dynamic> _normalizeOrder(dynamic value) {
    final order = _readMap(value, 'order');
    order['subtotal'] = _readNumber(order['subtotal'], 'subtotal');
    order['discount'] = _readNumber(order['discount'], 'discount');
    order['total'] = _readNumber(order['total'], 'total');

    final items = order['items'];

    if (items is! List) {
      throw const FormatException('Local order response is missing items.');
    }

    order['items'] = items.map((value) {
      final item = _readMap(value, 'order item');
      item['quantity'] = _readInteger(item['quantity'], 'quantity');
      item['printed_quantity'] = _readInteger(item['printed_quantity'], 'printed_quantity');
      item['unit_price'] = _readNumber(item['unit_price'], 'unit_price');
      return item;
    }).toList(growable: false);

    return order;
  }

  static Map<String, dynamic> _normalizePrintOrder(dynamic value) {
    final order = _readMap(value, 'print order');
    order['subtotal'] = _readNumber(order['subtotal'], 'subtotal');
    order['discount'] = _readNumber(order['discount'], 'discount');
    order['total'] = _readNumber(order['total'], 'total');
    order['table_number'] = _readInteger(order['table_number'], 'table_number');

    final items = order['items'];
    if (items is! List) {
      throw const FormatException('Local print data response is missing items.');
    }

    order['items'] = items.map((value) {
      final item = _readMap(value, 'print order item');
      item['quantity'] = _readInteger(item['quantity'], 'quantity');
      item['printed_quantity'] = _readInteger(item['printed_quantity'], 'printed_quantity');
      item['unit_price'] = _readNumber(item['unit_price'], 'unit_price');
      return item;
    }).toList(growable: false);

    return order;
  }

  static Map<String, dynamic> _readMap(dynamic value, String name) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw FormatException('Local $name is invalid.');
  }

  static num _readNumber(dynamic value, String fieldName) {
    if (value is num) return value;

    if (value is String) {
      final parsed = num.tryParse(value);
      if (parsed != null) return parsed;
    }

    throw FormatException('Local order field $fieldName is not numeric.');
  }

  static int _readInteger(dynamic value, String fieldName) {
    final number = _readNumber(value, fieldName);

    if (number != number.toInt()) {
      throw FormatException('Local order field $fieldName is not an integer.');
    }

    return number.toInt();
  }
}
