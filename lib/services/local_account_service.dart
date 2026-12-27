import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';
import '../models/account_summary.dart';

class LocalAccountService {
  static Future<AccountSummary> loadSummary() async {
    return _loadSummary(TestEnvironment.localApiUri('api/accounts/summary'));
  }

  static Future<AccountSummary> loadSummaryByDate(DateTime start, DateTime end) async {
    final uri = TestEnvironment.localApiUri('api/accounts/summary-range').replace(
      queryParameters: {
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
      },
    );
    return _loadSummary(uri);
  }

  static Future<AccountSummary> _loadSummary(Uri uri) async {
    final client = HttpClient();
    try {
      final result = await (() async {
        final request = await client.getUrl(uri);
        final response = await request.close();
        final text = await utf8.decoder.bind(response).join();
        final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
        if (decoded is! Map || response.statusCode != HttpStatus.ok || decoded['success'] != true) {
          final message = decoded is Map ? decoded['message'] : null;
          throw StateError(message is String ? message : 'Failed to load local account summary.');
        }
        return Map<String, dynamic>.from(decoded);
      })().timeout(const Duration(seconds: 15));

      return AccountSummary(
        sales: _number(result['sales']),
        expenses: _number(result['expenses']),
        purchases: _number(result['purchases']),
        grossProfit: _number(result['grossProfit']),
        netProfit: _number(result['netProfit']),
        cashBalance: _number(result['cashBalance']),
        supplierDebt: _number(result['supplierDebt']),
      );
    } on TimeoutException {
      throw StateError('The local server did not respond in time.');
    } finally {
      client.close(force: true);
    }
  }

  static double _number(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }
}
