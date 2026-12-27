import 'package:flutter/material.dart';

import 'expenses_screen.dart';
import 'printer_settings_screen.dart';
import 'user_accounts_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(15),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.print),
            title: const Text("إعدادات الطابعات"),
            subtitle: const Text("إدارة طابعات المطعم"),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const PrinterSettingsScreen()));
            },
          ),
        ),

        const SizedBox(height: 10),

        Card(
          child: ListTile(
            leading: const Icon(Icons.people),
            title: const Text("حساب مستخدم"),
            subtitle: const Text("إدارة مستخدمي المطعم"),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const UserAccountsScreen()),
              );
            },
          ),
        ),

        Card(
          child: ListTile(
            leading: const Icon(Icons.money_off),
            title: const Text("المصاريف"),
            subtitle: const Text("مصاريف المطعم"),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesScreen()));
            },
          ),
        ),
      ],
    );
  }
}
