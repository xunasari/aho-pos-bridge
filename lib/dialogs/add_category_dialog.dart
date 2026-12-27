import 'package:flutter/material.dart';

import '../services/local_expense_service.dart';

class AddCategoryDialog extends StatefulWidget {
  const AddCategoryDialog({super.key});

  @override
  State<AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<AddCategoryDialog> {
  final TextEditingController controller = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Add Expense Category"),

      content: TextField(
        controller: controller,
        decoration: const InputDecoration(
          labelText: "Category Name",
          border: OutlineInputBorder(),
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
            if (controller.text.trim().isEmpty) return;

            try {
              await LocalExpenseService.addCategory(controller.text.trim());

              if (mounted) {
                Navigator.pop(context, true);
              }
            } catch (error) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not add expense category: $error')),
              );
            }
          },
          child: const Text("Save"),
        ),
      ],
    );
  }
}
