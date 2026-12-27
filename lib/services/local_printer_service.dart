import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';
import '../models/printer_config_model.dart';

class LocalPrinterException implements Exception {
  const LocalPrinterException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LocalPrinterService {
  static const _timeout = Duration(seconds: 15);

  static Future<List<PrinterConfigModel>> loadPrinters() async {
    final response = await _request('GET', 'api/printers');
    final printers = response['printers'];
    if (printers is! List) throw const LocalPrinterException('Local response is missing printers.');
    return printers.map((value) {
      if (value is! Map) throw const LocalPrinterException('Local response contains an invalid printer.');
      return PrinterConfigModel.fromJson(Map<String, dynamic>.from(value));
    }).toList(growable: false);
  }

  static Future<PrinterConfigModel> addPrinter({
    required String name,
    required String ipAddress,
    required int port,
    required bool isActive,
    required List<String> responsibilities,
  }) async {
    final response = await _request(
      'POST',
      'api/printers',
      body: _payload(name, ipAddress, port, isActive, responsibilities),
    );
    return _printer(response);
  }

  static Future<PrinterConfigModel> updatePrinter({
    required String id,
    required String name,
    required String ipAddress,
    required int port,
    required bool isActive,
    required List<String> responsibilities,
  }) async {
    final response = await _request(
      'PATCH',
      'api/printers/$id',
      body: _payload(name, ipAddress, port, isActive, responsibilities),
    );
    return _printer(response);
  }

  static Future<void> deletePrinter(String id) async {
    await _request('DELETE', 'api/printers/$id');
  }

  static Map<String, dynamic> _payload(
    String name,
    String ipAddress,
    int port,
    bool isActive,
    List<String> responsibilities,
  ) {
    return {
      'name': name,
      'ip_address': ipAddress,
      'port': port,
      'is_active': isActive,
      'responsibilities': responsibilities,
    };
  }

  static PrinterConfigModel _printer(Map<String, dynamic> response) {
    final printer = response['printer'];
    if (printer is! Map) throw const LocalPrinterException('Local response is missing printer.');
    return PrinterConfigModel.fromJson(Map<String, dynamic>.from(printer));
  }

  static Future<Map<String, dynamic>> _request(String method, String path, {Map<String, dynamic>? body}) async {
    final client = HttpClient()..connectionTimeout = _timeout;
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
        if (decoded is! Map) throw const LocalPrinterException('The local server returned an invalid response.');
        final result = Map<String, dynamic>.from(decoded);
        if (response.statusCode < 200 || response.statusCode >= 300 || result['success'] != true) {
          throw LocalPrinterException(
            result['message'] is String ? result['message'] as String : 'Local printer request failed (${response.statusCode}).',
          );
        }
        return result;
      })().timeout(_timeout);
    } on TimeoutException {
      throw const LocalPrinterException('The local server did not respond in time.');
    } on SocketException catch (error) {
      throw LocalPrinterException('Could not reach the local server: ${error.message}');
    } on FormatException {
      throw const LocalPrinterException('The local server returned an invalid response.');
    } finally {
      client.close(force: true);
    }
  }
}
