import 'package:flutter/material.dart';

import '../data/expense_storage.dart';
import '../models/expense.dart';
import '../models/expense_category.dart';

class EditExpenseDialog extends StatefulWidget {
  final Expense expense;
  final int index;

  const EditExpenseDialog({
    super.key,
    required this.expense,
    required this.index,
  });

  @override
  State<EditExpenseDialog> createState() => _EditExpenseDialogState();
}

class _EditExpenseDialogState extends State<EditExpenseDialog> {
  late TextEditingController descriptionController;
  late TextEditingController amountController;

  ExpenseCategory? selectedCategory;

  @override
  void initState() {
    super.initState();

    descriptionController =
        TextEditingController(text: widget.expense.description);

    amountController =
        TextEditingController(text: widget.expense.amount.toString());

    selectedCategory = widget.expense.category;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Edit Expense"),

      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [

            DropdownButtonFormField<ExpenseCategory>(
              initialValue: selectedCategory,
              decoration: const InputDecoration(
                labelText: "Category",
              ),
              items: ExpenseStorage.categories.map((category) {
                return DropdownMenuItem(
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
          onPressed: () {

            ExpenseStorage.updateExpense(
              widget.index,
              Expense(
                id: widget.expense.id,
                description: descriptionController.text,
                amount: double.tryParse(amountController.text) ?? 0,
                date: widget.expense.date,
                category: selectedCategory!,
              ),
            );

            Navigator.pop(context);

          },
          child: const Text("Save"),
        ),
      ],
    );
  }
}