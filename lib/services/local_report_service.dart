import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';
import '../models/account_summary.dart';

class LocalReportException implements Exception {
  const LocalReportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LocalBusinessReportData {
  const LocalBusinessReportData({
    required this.orders,
    required this.orderItems,
    required this.expenses,
    required this.purchases,
    required this.tables,
    required this.expenseCategories,
  });

  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> orderItems;
  final List<Map<String, dynamic>> expenses;
  final List<Map<String, dynamic>> purchases;
  final List<Map<String, dynamic>> tables;
  final List<Map<String, dynamic>> expenseCategories;
}

class LocalReportService {
  static const _timeout = Duration(seconds: 15);

  static Future<AccountSummary> loadSummaryByDate(DateTime start, DateTime end) async {
    final response = await _getRange('api/accounts/summary-range', start, end);
    return AccountSummary(
      sales: _number(response['sales']),
      expenses: _number(response['expenses']),
      purchases: _number(response['purchases']),
      grossProfit: _number(response['grossProfit']),
      netProfit: _number(response['netProfit']),
      cashBalance: _number(response['cashBalance']),
      supplierDebt: _number(response['supplierDebt']),
    );
  }

  static Future<LocalBusinessReportData> loadBusinessReportData(DateTime start, DateTime end) async {
    final response = await _getRange('api/reports/business-data', start, end);
    final orders = _rows(response['orders'], 'orders');
    final orderItems = _rows(response['orderItems'], 'order items');
    final expenses = _rows(response['expenses'], 'expenses');
    final purchases = _rows(response['purchases'], 'purchases');

    for (final order in orders) {
      order['total'] = _number(order['total']);
    }
    for (final item in orderItems) {
      item['quantity'] = _number(item['quantity']);
      item['unit_price'] = _number(item['unit_price']);
    }
    for (final expense in expenses) {
      expense['amount'] = _number(expense['amount']);
    }
    for (final purchase in purchases) {
      purchase['quantity'] = _number(purchase['quantity']);
      purchase['unit_price'] = _number(purchase['unit_price']);
      purchase['total_price'] = _number(purchase['total_price']);
    }

    return LocalBusinessReportData(
      orders: orders,
      orderItems: orderItems,
      expenses: expenses,
      purchases: purchases,
      tables: _rows(response['tables'], 'tables'),
      expenseCategories: _rows(response['expenseCategories'], 'expense categories'),
    );
  }

  static Future<Map<String, dynamic>> _getRange(String path, DateTime start, DateTime end) async {
    final baseUri = TestEnvironment.localApiUri(path);
    final uri = baseUri.replace(
      queryParameters: {
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
      },
    );
    final client = HttpClient();

    try {
      return await (() async {
        final request = await client.getUrl(uri);
        final response = await request.close();
        final text = await utf8.decoder.bind(response).join();
        final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
        if (decoded is! Map) throw const LocalReportException('The local server returned an invalid report response.');

        final result = Map<String, dynamic>.from(decoded);
        if (response.statusCode < 200 || response.statusCode >= 300 || result['success'] != true) {
          throw LocalReportException(
            result['message'] is String ? result['message'] as String : 'Local report request failed (${response.statusCode}).',
          );
        }

        return result;
      })().timeout(_timeout);
    } on TimeoutException {
      throw const LocalReportException('The local server did not respond in time.');
    } on SocketException catch (error) {
      throw LocalReportException('Could not reach the local server: ${error.message}');
    } on FormatException {
      throw const LocalReportException('The local server returned an invalid report response.');
    } finally {
      client.close(force: true);
    }
  }

  static List<Map<String, dynamic>> _rows(dynamic value, String name) {
    if (value is! List) throw LocalReportException('Local response is missing $name.');
    return value.map((row) {
      if (row is! Map) throw LocalReportException('Local response contains an invalid $name row.');
      return Map<String, dynamic>.from(row);
    }).toList(growable: false);
  }

  static double _number(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }
}
