import 'expense_category.dart';

class Expense {
  final String id;
  String description;
  double amount;
  DateTime date;
  ExpenseCategory category;

  Expense({
    required this.id,
    required this.description,
    required this.amount,
    required this.date,
    required this.category,
  });
}
