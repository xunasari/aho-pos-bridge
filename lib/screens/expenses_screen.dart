import 'package:flutter/material.dart';

import '../dialogs/add_category_dialog.dart';
import '../dialogs/add_expense_dialog.dart';
import '../models/expense.dart';
import '../models/expense_category.dart';
import '../services/local_expense_service.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  String formatIQD(num amount) {
    return amount
        .toStringAsFixed(0)
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => ',');
  }

  List<ExpenseCategory> categories = [];
  List<Expense> expenses = [];

  double totalToday = 0;
  double totalMonth = 0;
  DateTime selectedDate = DateTime.now();
  bool loading = true;
  Map<String, bool> expandedCategories = {};

  @override
  void initState() {
    super.initState();
    loadCategories();
    loadExpenses();
  }

  Future<void> loadExpenses() async {
    try {
      final data = await LocalExpenseService.loadExpenses();

      final categoriesMap = <String, ExpenseCategory>{};

      categories.clear();

      for (final row in data.categories) {
        final category = ExpenseCategory(id: row['id']?.toString(), name: row['name']);

        categories.add(category);
        categoriesMap[row['id'].toString()] = category;
      }

      expenses.clear();

      totalToday = 0;
      totalMonth = 0;

      final now = DateTime.now();

      for (final row in data.expenses) {
        final date = DateTime.parse(row['expense_date']).toLocal();

        debugPrint("Expense category id = ${row['category_id']}");
        debugPrint("Categories = ${categoriesMap.keys}");

        final category = categoriesMap[row['category_id']?.toString()];

        if (category == null) continue;

        final expense = Expense(
          id: row['id'],
          description: row['description'] ?? "",
          amount: (row['amount'] as num).toDouble(),
          date: date,
          category: category,
        );

        expenses.add(expense);

        if (date.year == now.year && date.month == now.month && date.day == now.day) {
          totalToday += expense.amount;
        }

        if (date.year == now.year && date.month == now.month) {
          totalMonth += expense.amount;
        }
      }
    } catch (e) {
      debugPrint(e.toString());
    }

    if (mounted) {
      setState(() {
        loading = false;
      });
    }
  }

  Future<void> loadCategories() async {
    await loadExpenses();
  }

  @override
  Widget build(BuildContext context) {
    debugPrint("Total expenses: ${expenses.length}");
    debugPrint("Selected Date: $selectedDate");
    double totalToday = 0;
    double totalMonth = 0;

    DateTime now = selectedDate;

    for (var expense in expenses) {
      if (expense.date.year == now.year &&
          expense.date.month == now.month &&
          expense.date.day == now.day) {
        totalToday += expense.amount;
      }

      if (expense.date.year == now.year && expense.date.month == now.month) {
        totalMonth += expense.amount;
      }
    }

    double categoryTotal(String categoryName) {
      double total = 0;

      for (var expense in expenses) {
        if (expense.category.name == categoryName) {
          total += expense.amount;
        }
      }

      return total;
    }

    return Scaffold(
      appBar: AppBar(title: const Text("مصاريف")),

      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: "فئة",
            onPressed: () async {
              await showDialog(context: context, builder: (_) => const AddCategoryDialog());

              setState(() {});
            },
            icon: const Icon(Icons.category),
            label: const Text("فئة"),
          ),

          const SizedBox(height: 10),

          FloatingActionButton.extended(
            heroTag: "مصروفات",
            onPressed: () async {
              final result = await showDialog(
                context: context,
                builder: (_) => const AddExpenseDialog(),
              );

              if (result == true) {
                await loadExpenses();
              }
            },
            icon: const Icon(Icons.add),
            label: const Text("مصروفات"),
          ),
        ],
      ),

      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            child: ListTile(
              leading: const Icon(Icons.today),
              title: const Text("مصاريف اليوم"),
              trailing: Text("${formatIQD(totalToday)} IQD"),
            ),
          ),

          Card(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            child: ListTile(
              leading: const Icon(Icons.calendar_today),

              title: const Text("التاريخ المحدد"),

              subtitle: Text("${selectedDate.day}/${selectedDate.month}/${selectedDate.year}"),

              trailing: const Icon(Icons.arrow_drop_down),

              onTap: () async {
                DateTime? picked = await showDatePicker(
                  context: context,
                  initialDate: selectedDate,
                  firstDate: DateTime(2024),
                  lastDate: DateTime(2035),
                );

                if (picked != null) {
                  setState(() {
                    selectedDate = picked;
                  });
                }
              },
            ),
          ),

          Card(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            child: ListTile(
              leading: const Icon(Icons.calendar_month),
              title: const Text("هذا الشهر"),
              trailing: Text("${formatIQD(totalMonth)} IQD"),
            ),
          ),

          const SizedBox(height: 10),

          Expanded(
            child: ListView(
              children: [
                ...categories.map((category) {
                  final categoryExpenses = expenses
                      .where(
                        (e) =>
                            e.category.name == category.name &&
                            e.date.year == selectedDate.year &&
                            e.date.month == selectedDate.month &&
                            e.date.day == selectedDate.day,
                      )
                      .toList();

                  if (categoryExpenses.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: ExpansionTile(
                      initiallyExpanded: true,

                      title: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            category.name,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                          ),
                          Text(
                            "${formatIQD(categoryTotal(category.name))} IQD",
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.green,
                            ),
                          ),
                        ],
                      ),

                      children: categoryExpenses.map((expense) {
                        return ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.payments)),

                          title: Text(expense.description),

                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                "${formatIQD(expense.amount)} IQD",
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),

                              IconButton(
                                icon: const Icon(Icons.delete, color: Colors.red),

                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (context) {
                                      return AlertDialog(
                                        title: const Text("حذف المصروفات"),

                                        content: Text("حذف ${expense.description} ?"),

                                        actions: [
                                          TextButton(
                                            onPressed: () {
                                              Navigator.pop(context);
                                            },
                                            child: const Text("الغاء"),
                                          ),

                                          ElevatedButton(
                                            onPressed: () async {
                                              try {
                                                await LocalExpenseService.deleteExpense(expense.id);
                                                if (!context.mounted) return;
                                                Navigator.pop(context);
                                                await loadExpenses();
                                              } catch (error) {
                                                if (!context.mounted) return;
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(content: Text('Could not delete expense: $error')),
                                                );
                                              }
                                            },
                                            child: const Text("حذف"),
                                          ),
                                        ],
                                      );
                                    },
                                  );
                                },
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
