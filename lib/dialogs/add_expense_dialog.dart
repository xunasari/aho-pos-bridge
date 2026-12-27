import 'package:flutter/material.dart';

import '../models/expense_category.dart';
import '../services/local_expense_service.dart';

class AddExpenseDialog extends StatefulWidget {
  const AddExpenseDialog({super.key});

  @override
  State<AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends State<AddExpenseDialog> {
  final TextEditingController descriptionController =
      TextEditingController();

  final TextEditingController amountController =
      TextEditingController();

  List<ExpenseCategory> categories = [];

  ExpenseCategory? selectedCategory;

  bool loading = true;

  @override
  void initState() {
    super.initState();
    loadCategories();
  }

  Future<void> loadCategories() async {
    try {
      final data = await LocalExpenseService.loadExpenses();

      categories = data.categories
          .map(
            (e) => ExpenseCategory(
              id: e['id']?.toString(),
              name: e['name'],
            ),
          )
          .toList();

      if (categories.isNotEmpty) {
        selectedCategory = categories.first;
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

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const AlertDialog(
        content: SizedBox(
          height: 80,
          child: Center(
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }

    return AlertDialog(
      title: const Text("Add Expense"),

      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [

            DropdownButtonFormField<ExpenseCategory>(
              initialValue: selectedCategory,

              decoration: const InputDecoration(
                labelText: "Category",
              ),

              items: categories.map((category) {
                return DropdownMenuItem<ExpenseCategory>(
                  value: category,
                  child: Text(category.name),
                );
              }).toList(),

              onChanged: (value) {
                setState(() {
                  selectedCategory = value;
                });
              },
            ),

            const SizedBox(height: 15),

            TextField(
              controller: descriptionController,

              decoration: const InputDecoration(
                labelText: "Description",
              ),
            ),

            const SizedBox(height: 15),

            TextField(
              controller: amountController,

              keyboardType: TextInputType.number,

              decoration: const InputDecoration(
                labelText: "Amount",
              ),
            ),
                      ],
        ),
      ),

      actions: [

        TextButton(
          onPressed: () {
            Navigator.pop(context);
          },
          child: const Text("Cancel"),
        ),

        ElevatedButton(
          onPressed: () async {

            if (selectedCategory == null) return;

            try {
              await LocalExpenseService.addExpense(
                categoryId: selectedCategory!.id ?? '',
                description: descriptionController.text.trim(),
                amount: double.tryParse(amountController.text.trim()) ?? 0,
                expenseDate: DateTime.now().toIso8601String(),
              );

              if (!mounted) return;
              Navigator.pop(context, true);
            } catch (error) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not save expense: $error')),
              );
            }
          },
          child: const Text("Save"),
        ),
      ],
    );
  }

  @override
  void dispose() {
    descriptionController.dispose();
    amountController.dispose();
    super.dispose();
  }
}
