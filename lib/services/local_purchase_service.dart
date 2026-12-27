import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';
import '../models/purchase.dart';

class LocalPurchaseException implements Exception {
  const LocalPurchaseException(this.message);
  final String message;
  @override
  String toString() => message;
}

class LocalPurchaseService {
  static const _timeout = Duration(seconds: 15);

  static Future<List<Purchase>> getPurchases() async {
    final response = await _request('GET', 'api/purchases');
    final rows = response['purchases'];
    if (rows is! List) throw const LocalPurchaseException('Local response is missing purchases.');
    return rows.map((row) {
      if (row is! Map) throw const LocalPurchaseException('Local response contains an invalid purchase.');
      return Purchase.fromMap(Map<String, dynamic>.from(row));
    }).toList(growable: false);
  }

  static Future<void> addPurchase(Purchase purchase) async {
    await _request('POST', 'api/purchases', body: purchase.toMap());
  }

  static Future<void> updatePurchase(Purchase purchase) async {
    if (purchase.id == null) throw const LocalPurchaseException('Purchase id is required.');
    await _request('PATCH', 'api/purchases/${purchase.id}', body: purchase.toMap());
  }

  static Future<void> deletePurchase(String id) async {
    await _request('DELETE', 'api/purchases/$id');
  }

  static Future<Map<String, dynamic>> _request(String method, String path, {Map<String, dynamic>? body}) async {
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
        if (decoded is! Map) throw const LocalPurchaseException('The local server returned an invalid response.');
        final result = Map<String, dynamic>.from(decoded);
        if (response.statusCode < 200 || response.statusCode >= 300 || result['success'] != true) {
          throw LocalPurchaseException(result['message'] is String ? result['message'] as String : 'Local purchase request failed (${response.statusCode}).');
        }
        return result;
      })().timeout(_timeout);
    } on TimeoutException {
      throw const LocalPurchaseException('The local server did not respond in time.');
    } on SocketException catch (error) {
      throw LocalPurchaseException('Could not reach the local server: ${error.message}');
    } on FormatException {
      throw const LocalPurchaseException('The local server returned an invalid response.');
    } finally {
      client.close(force: true);
    }
  }
}
