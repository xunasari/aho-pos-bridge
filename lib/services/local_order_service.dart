import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';

class LocalOrderService {
  static Future<void> saveOrder({
    required int tableNumber,
    required bool addToExistingOrder,
    required List<Map<String, dynamic>> selectedItems,
  }) async {
    final client = HttpClient();

    try {
      final request = await client.postUrl(TestEnvironment.localApiUri('api/orders/save'));
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'tableNumber': tableNumber,
          'addToExistingOrder': addToExistingOrder,
          'items': selectedItems,
        }),
      );

      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(body);

      if (response.statusCode != HttpStatus.ok) {
        final message = decoded is Map ? decoded['message'] : null;
        throw HttpException(message?.toString() ?? 'Local order request failed.');
      }

      if (decoded is! Map || decoded['success'] != true) {
        throw const FormatException('Local order response was unsuccessful.');
      }
    } finally {
      client.close(force: true);
    }
  }
}
