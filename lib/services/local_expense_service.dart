import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';

class LocalExpenseException implements Exception {
  const LocalExpenseException(this.message);
  final String message;
  @override
  String toString() => message;
}

class LocalExpenseData {
  const LocalExpenseData({required this.categories, required this.expenses});
  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> expenses;
}

class LocalExpenseService {
  static const _timeout = Duration(seconds: 15);

  static Future<LocalExpenseData> loadExpenses() async {
    final response = await _request('GET', 'api/expenses');
    return LocalExpenseData(
      categories: _rows(response['categories'], 'categories'),
      expenses: _rows(response['expenses'], 'expenses').map((row) {
        row['amount'] = _amount(row['amount']);
        return row;
      }).toList(growable: false),
    );
  }

  static Future<Map<String, dynamic>> addCategory(String name) async {
    final response = await _request('POST', 'api/expense-categories', body: {'name': name});
    return _object(response['category'], 'category');
  }

  static Future<Map<String, dynamic>> addExpense({
    required String categoryId,
    required String description,
    required double amount,
    required String expenseDate,
  }) async {
    final response = await _request(
      'POST',
      'api/expenses',
      body: {
        'category_id': categoryId,
        'description': description,
        'amount': amount,
        'expense_date': expenseDate,
      },
    );
    final expense = _object(response['expense'], 'expense');
    expense['amount'] = _amount(expense['amount']);
    return expense;
  }

  static Future<void> deleteExpense(String expenseId) async {
    await _request('DELETE', 'api/expenses/$expenseId');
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
        final responseBody = await utf8.decoder.bind(response).join();
        final decoded = responseBody.isEmpty ? <String, dynamic>{} : jsonDecode(responseBody);
        if (decoded is! Map) throw const LocalExpenseException('The local server returned an invalid response.');
        final result = Map<String, dynamic>.from(decoded);
        if (response.statusCode < 200 || response.statusCode >= 300 || result['success'] != true) {
          throw LocalExpenseException(result['message'] is String ? result['message'] as String : 'Local expense request failed (${response.statusCode}).');
        }
        return result;
      })().timeout(_timeout);
    } on TimeoutException {
      throw const LocalExpenseException('The local server did not respond in time.');
    } on SocketException catch (error) {
      throw LocalExpenseException('Could not reach the local server: ${error.message}');
    } on FormatException {
      throw const LocalExpenseException('The local server returned an invalid response.');
    } finally {
      client.close(force: true);
    }
  }

  static List<Map<String, dynamic>> _rows(dynamic value, String name) {
    if (value is! List) throw LocalExpenseException('Local response is missing $name.');
    return value.map((row) => _object(row, name)).toList(growable: false);
  }

  static Map<String, dynamic> _object(dynamic value, String name) {
    if (value is! Map) throw LocalExpenseException('Local response contains an invalid $name.');
    return Map<String, dynamic>.from(value);
  }

  static double _amount(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      if (parsed != null) return parsed;
    }
    throw const LocalExpenseException('Local expense amount is not numeric.');
  }
}
