import 'package:flutter/material.dart';

import '../models/user_account.dart';
import '../models/user_role.dart';
import '../services/local_user_service.dart';

class AddUserDialog extends StatefulWidget {
  final Function(UserAccount) onSave;

  const AddUserDialog({super.key, required this.onSave});

  @override
  State<AddUserDialog> createState() => _AddUserDialogState();
}

class _AddUserDialogState extends State<AddUserDialog> {
  final fullNameController = TextEditingController();
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();
  final phoneController = TextEditingController();

  UserRole role = UserRole.waiter;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("إضافة مستخدم جديد"),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: fullNameController,
              decoration: const InputDecoration(labelText: "الاسم الكامل"),
            ),

            TextField(
              controller: usernameController,
              decoration: const InputDecoration(labelText: "الاسم المستخدم"),
            ),

            TextField(
              controller: passwordController,
              decoration: const InputDecoration(labelText: "الکلمة السر"),
            ),

            TextField(
              controller: phoneController,
              decoration: const InputDecoration(labelText: "هاتف"),
            ),

            const SizedBox(height: 15),

            DropdownButtonFormField<UserRole>(
              initialValue: role,
              items: const [
                DropdownMenuItem(value: UserRole.manager, child: Text("صاحب")),
                DropdownMenuItem(value: UserRole.cashier, child: Text("مدیر")),
                DropdownMenuItem(value: UserRole.waiter, child: Text("کابتن")),
              ],
              onChanged: (UserRole? value) {
                setState(() {
                  role = value!;
                });
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
          },
          child: const Text("إلغاء"),
        ),

        ElevatedButton(
          onPressed: () async {
            await LocalUserService.addUser(
              fullName: fullNameController.text,
              username: usernameController.text,
              password: passwordController.text,
              phone: phoneController.text,
              role: role.name,
            );

            Navigator.pop(context);
          },

          child: const Text("حفظ"),
        ),
      ],
    );
  }
}
