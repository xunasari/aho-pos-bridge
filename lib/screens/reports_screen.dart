import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/account_summary.dart';
import '../services/local_report_service.dart';
import '../services/pdf_report_service.dart';
import '../services/printer_service.dart';
import 'expenses_screen.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {

  AccountSummary? summary;

  bool isLoading = true;

  String selectedPeriod = 'اليوم';

  String formatIQD(dynamic amount) {
    return NumberFormat('#,###', 'en_US').format((amount as num).toDouble());
  }

  @override
  void initState() {
    super.initState();
    loadReport();
  }

  DateTime _getBusinessDate() {
    final now = DateTime.now();
    return now.hour < 5 ? DateTime(now.year, now.month, now.day - 1) : DateTime(now.year, now.month, now.day);
  }

  DateTime _getBusinessStart() {
    final date = _getBusinessDate();
    return DateTime(date.year, date.month, date.day, 5);
  }

  DateTime _getBusinessEnd() => _getBusinessStart().add(const Duration(days: 1));

  (DateTime, DateTime) _getSelectedPeriodRange() {
    final now = DateTime.now();

    if (selectedPeriod == 'اليوم') {
      return (_getBusinessStart(), _getBusinessEnd());
    }

    if (selectedPeriod == 'هذا الاسبوع') {
      final start = now.subtract(Duration(days: now.weekday - 1));
      return (
        DateTime(start.year, start.month, start.day, 4),
        DateTime(start.year, start.month, start.day, 4).add(const Duration(days: 7)),
      );
    }

    final start = DateTime(now.year, now.month, 1, 4);

    final end = now.month == 12
        ? DateTime(now.year + 1, 1, 1, 4)
        : DateTime(now.year, now.month + 1, 1, 4);

    return (start, end);
  }

  Future<void> loadReport() async {
    setState(() {
      isLoading = true;
    });

    final (start, end) = _getSelectedPeriodRange();

    summary = await LocalReportService.loadSummaryByDate(start, end);

    debugPrint("مبيعات: ${summary!.sales}");
    debugPrint("مصروفات: ${summary!.expenses}");
    debugPrint("مشتريات: ${summary!.purchases}");
    debugPrint("============================");

    if (!mounted) return;

    setState(() {
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("تقارير"), centerTitle: true),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _periodButton("اليوم"),
                _periodButton("هذا الاسبوع"),
                _periodButton("هذا الشهر"),
              ],
            ),

            const SizedBox(height: 20),

            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      children: [
                        _ReportCard(
                          icon: Icons.attach_money,
                          title: "مبيعات",
                          value: "${formatIQD(summary!.sales)} IQD",
                          color: Colors.green,
                        ),

                        const SizedBox(height: 12),

                        _ReportCard(
                          icon: Icons.money_off,
                          title: "مصروفات",
                          value: "${formatIQD(summary!.expenses)} IQD",
                          color: Colors.red,
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const ExpensesScreen()),
                            );

                            if (!context.mounted) return;
                            await loadReport();
                          },
                        ),

                        const SizedBox(height: 12),

                        _ReportCard(
                          icon: Icons.shopping_cart,
                          title: "مشتريات",
                          value: "${formatIQD(summary!.purchases)} IQD",
                          color: Colors.orange,
                        ),

                        const SizedBox(height: 12),

                        _ReportCard(
                          icon: Icons.local_shipping,
                          title: "ديون الموردين",
                          value: "${formatIQD(summary!.supplierDebt)} IQD",
                          color: Colors.deepPurple,
                        ),

                        const SizedBox(height: 12),

                        _ReportCard(
                          icon: Icons.trending_up,
                          title: "الربح الإجمالي",
                          value: "${formatIQD(summary!.grossProfit)} IQD",
                          color: Colors.blue,
                        ),

                        const SizedBox(height: 12),

                        _ReportCard(
                          icon: Icons.account_balance_wallet,
                          title: "الربح الصافي",
                          value: "${formatIQD(summary!.netProfit)} IQD",
                          color: Colors.teal,
                        ),

                        const SizedBox(height: 20),

                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  if (summary == null) return;

                                  final (start, end) = _getSelectedPeriodRange();

                                  await PdfReportService().generateBusinessReport(
                                    period: selectedPeriod,
                                    cashier: "Admin",
                                    start: start,
                                    end: end,
                                  );
                                },
                                icon: const Icon(Icons.picture_as_pdf),
                                label: const Text("PDF"),
                              ),
                            ),

                            const SizedBox(width: 10),

                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {},
                                icon: const Icon(Icons.share),
                                label: const Text("Share"),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 10),

                        //   SizedBox(
                        //   width: double.infinity,
                        // child: ElevatedButton.icon(
                        // onPressed: () {
                        // Navigator.push(
                        // context,
                        //MaterialPageRoute(builder: (_) => const TicketPreviewScreen()),
                        //);
                        //},
                        //icon: const Icon(Icons.remove_red_eye),
                        //label: const Text("Preview"),
                        //),
                        //),
                        const SizedBox(height: 10),

                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              if (summary == null) return;

                              await PrinterService.printReport(
                                period: selectedPeriod,
                                sales: summary!.sales,
                                expenses: summary!.expenses,
                                purchases: summary!.purchases,
                                supplierDebt: summary!.supplierDebt,
                                grossProfit: summary!.grossProfit,
                                netProfit: summary!.netProfit,

                                printerIp: '192.168.123.100',
                                printerPort: 9100,
                              );

                              if (!context.mounted) return;

                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Report printed successfully')),
                              );
                            },
                            icon: const Icon(Icons.print),
                            label: const Text("تقرير مطبوع"),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _periodButton(String title) {
    final selected = selectedPeriod == title;

    return ChoiceChip(
      label: Text(title),
      selected: selected,
      selectedColor: Colors.orange,
      backgroundColor: Colors.white,
      side: const BorderSide(color: Colors.orange),
      showCheckmark: true,
      checkmarkColor: Colors.white,
      labelStyle: TextStyle(
        color: selected ? Colors.white : Colors.orange.shade800,
        fontWeight: FontWeight.bold,
      ),
      onSelected: (_) async {
        setState(() {
          selectedPeriod = title;
        });

        await loadReport();
      },
    );
  }
}

class _ReportCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  const _ReportCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 3,
      child: InkWell(
        onTap: onTap,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: .15),
            child: Icon(icon, color: color),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          trailing: Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }
}
