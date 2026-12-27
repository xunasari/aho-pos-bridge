import 'package:flutter/material.dart';

import '../services/local_admin_menu_service.dart';

class AddMenuCategoryDialog extends StatefulWidget {
  const AddMenuCategoryDialog({super.key});

  @override
  State<AddMenuCategoryDialog> createState() =>
      _AddMenuCategoryDialogState();
}

class _AddMenuCategoryDialogState
    extends State<AddMenuCategoryDialog> {

  final TextEditingController controller =
      TextEditingController();

  bool loading = false;

  Future<void> saveCategory() async {

    if (controller.text.trim().isEmpty) return;

    setState(() {
      loading = true;
    });

    try {
      await LocalAdminMenuService.addCategory(controller.text.trim());
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        loading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add category: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {

    return AlertDialog(

      title: const Text("Add Category"),

      content: TextField(
        controller: controller,
        decoration: const InputDecoration(
          labelText: "Category Name",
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

          onPressed: loading ? null : saveCategory,

          child: loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Text("Save"),
        ),

      ],
    );
  }
}
