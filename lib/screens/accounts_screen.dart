import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/account_summary.dart';
import '../services/local_account_service.dart';
import 'expenses_screen.dart';
import 'purchases_list_screen.dart';
import 'reports_screen.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  String formatIQD(dynamic amount) {
    return NumberFormat('#,###', 'en_US').format((amount as num).toDouble());
  }

  Timer? _timer;
  late DateTime selectedBusinessDate;

  DateTime getBusinessDate() {
    final now = DateTime.now();

    if (now.hour < 5) {
      return DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1));
    }

    return DateTime(now.year, now.month, now.day);
  }

  AccountSummary? summary;

  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    selectedBusinessDate = getBusinessDate();

    loadData();

    _timer = Timer.periodic(const Duration(seconds: 30), (_) async {
      if (!mounted) return;

      await loadData();

    });
  }

  (DateTime, DateTime) _selectedBusinessRange() {
    final start = DateTime(
      selectedBusinessDate.year,
      selectedBusinessDate.month,
      selectedBusinessDate.day,
      5,
    );
    return (start, start.add(const Duration(days: 1)));
  }

  Future<void> loadData() async {
    setState(() {
      isLoading = true;
    });

    final (start, end) = _selectedBusinessRange();
    summary = await LocalAccountService.loadSummaryByDate(start, end);

    if (!mounted) return;

    setState(() {
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            children: [
              const SizedBox(height: 20),

              Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_today),
                  title: const Text("تاريخ يوم العمل"),
                  subtitle: Text(DateFormat('dd/MM/yyyy').format(selectedBusinessDate)),
                  trailing: const Icon(Icons.arrow_drop_down),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: selectedBusinessDate,
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null && mounted) {
                      setState(() {
                        selectedBusinessDate = picked;
                      });
                      await loadData();
                    }
                  },
                ),
              ),

              const SizedBox(height: 8),

              if (isLoading)
                const Center(child: CircularProgressIndicator())
              else ...[
                _buildCard(
                  icon: Icons.attach_money,
                  color: Colors.green,
                  title: "إجمالي المبيعات",
                  value: summary!.sales,
                ),

                _buildCard(
                  icon: Icons.money_off,
                  color: Colors.red,
                  title: "المصاريف",
                  value: summary!.expenses,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ExpensesScreen()),
                    );

                    loadData();
                  },
                ),

                _buildCard(
                  icon: Icons.shopping_cart,
                  color: Colors.orange,
                  title: "المشتريات",
                  value: summary!.purchases,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PurchasesListScreen()),
                    );

                    loadData();
                  },
                ),

                _buildCard(
                  icon: Icons.trending_up,
                  color: Colors.blue,
                  title: "الربح الإجمالي",
                  value: summary!.grossProfit,
                ),

                _buildCard(
                  icon: Icons.account_balance_wallet,
                  color: Colors.purple,
                  title: "الربح الصافي",
                  value: summary!.netProfit,
                ),

                _buildCard(
                  icon: Icons.local_shipping,
                  color: Colors.redAccent,
                  title: "ديون الموردين",
                  value: summary!.supplierDebt,
                ),
                _buildCard(
                  icon: Icons.bar_chart,
                  color: Colors.indigo,
                  title: "التقارير",
                  value: 0,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ReportsScreen()),
                    );

                    loadData();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCard({
    required IconData icon,
    required Color color,
    required String title,
    required double value,
    VoidCallback? onTap,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      elevation: 3,
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: .15),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        trailing: Text(
          "${formatIQD(value)} IQD",
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
