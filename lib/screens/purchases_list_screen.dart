import 'package:flutter/material.dart';

import '../models/purchase.dart';
import '../services/local_purchase_service.dart';
import 'purchases_screen.dart';

enum PaymentFilter { all, paid, unpaid }

class PurchasesListScreen extends StatefulWidget {
  const PurchasesListScreen({super.key});

  @override
  State<PurchasesListScreen> createState() => _PurchasesListScreenState();
}

class _PurchasesListScreenState extends State<PurchasesListScreen> {

  late Future<List<Purchase>> purchases;

  DateTime selectedDate = DateTime.now();
  PaymentFilter selectedPaymentFilter = PaymentFilter.all;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    setState(() {
      purchases = LocalPurchaseService.getPurchases();
    });
  }

  Future<void> deletePurchase(String id) async {
    await LocalPurchaseService.deletePurchase(id);

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Purchase Deleted")));

    refresh();
  }

  Future<void> confirmDelete(Purchase purchase) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("حذف عملية الشراء"),
          content: Text("حذف '${purchase.itemName}' ?"),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("Cancel")),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("Delete"),
            ),
          ],
        );
      },
    );

    if (result == true && purchase.id != null) {
      await deletePurchase(purchase.id!);
    }
  }

  List<Purchase> applyFilters(List<Purchase> list) {
    List<Purchase> filtered = List.from(list);

    filtered = filtered.where((purchase) {
      final localDate = purchase.purchaseDate.toLocal();
      return localDate.year == selectedDate.year &&
          localDate.month == selectedDate.month &&
          localDate.day == selectedDate.day;
    }).toList();

    // Payment Filter
    switch (selectedPaymentFilter) {
      case PaymentFilter.paid:
        filtered = filtered.where((p) => p.paid).toList();
        break;

      case PaymentFilter.unpaid:
        filtered = filtered.where((p) => !p.paid).toList();
        break;

      case PaymentFilter.all:
        break;
    }

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Purchases")),
      body: FutureBuilder<List<Purchase>>(
        future: purchases,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text(snapshot.error.toString()));
          }

          final list = applyFilters(snapshot.data ?? []);
          final selectedDateTotal = list.fold<double>(
            0,
            (total, purchase) => total + purchase.totalPrice,
          );

          if (list.isEmpty) {
            return RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  _buildDateSelector(context),
                  const SizedBox(height: 28),
                  const Center(child: Text("No Purchases")),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 10),

                _buildDateSelector(context),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Card(
                    child: ListTile(
                      leading: const Icon(Icons.calculate),
                      title: const Text("إجمالي مشتريات اليوم المحدد"),
                      trailing: Text(
                        "${selectedDateTotal.toStringAsFixed(0)} IQD",
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Payment Filter
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text("كل"),
                        selected: selectedPaymentFilter == PaymentFilter.all,
                        onSelected: (_) {
                          setState(() {
                            selectedPaymentFilter = PaymentFilter.all;
                          });
                        },
                      ),

                      const SizedBox(width: 8),

                      ChoiceChip(
                        label: const Text("مدفوع"),
                        selected: selectedPaymentFilter == PaymentFilter.paid,
                        onSelected: (_) {
                          setState(() {
                            selectedPaymentFilter = PaymentFilter.paid;
                          });
                        },
                      ),

                      const SizedBox(width: 8),

                      ChoiceChip(
                        label: const Text("غير مدفوع"),
                        selected: selectedPaymentFilter == PaymentFilter.unpaid,
                        onSelected: (_) {
                          setState(() {
                            selectedPaymentFilter = PaymentFilter.unpaid;
                          });
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final purchase = list[index];

                    // <<< از اینجا به بعد
                    // هیچ چیز را تغییر نده.
                    // کل Card فعلی خودت را همینجا قرار بده.

                    return Card(
                      elevation: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              purchase.itemName,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),

                            const SizedBox(height: 8),

                            Text("مزود : ${purchase.supplierName ?? "-"}"),

                            Text("فئة : ${purchase.category ?? "-"}"),

                            Text("كمية : ${purchase.quantity} ${purchase.unit ?? ""}"),

                            const SizedBox(height: 6),

                            Text("سعر الوحدة : ${purchase.unitPrice.toStringAsFixed(0)} IQD"),

                            Text(
                              "إجمالي : ${purchase.totalPrice.toStringAsFixed(0)} IQD",
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),

                            const SizedBox(height: 6),

                            Text(
                              "حالة : ${purchase.paid ? "مدفوع" : "غير مدفوع"}",
                              style: TextStyle(color: purchase.paid ? Colors.green : Colors.red),
                            ),

                            const SizedBox(height: 6),

                            Text("تاريخ : ${purchase.purchaseDate.toLocal()}"),

                            if ((purchase.notes ?? "").isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text("ملاحظات : ${purchase.notes}"),
                              ),

                            const Divider(height: 25),

                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    icon: const Icon(Icons.edit),
                                    label: const Text("Edit"),
                                    onPressed: () async {
                                      final result = await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => PurchasesScreen(purchase: purchase),
                                        ),
                                      );

                                      if (result == true) {
                                        refresh();
                                      }
                                    },
                                  ),
                                ),

                                const SizedBox(width: 10),

                                Expanded(
                                  child: ElevatedButton.icon(
                                    icon: const Icon(Icons.delete),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red,
                                      foregroundColor: Colors.white,
                                    ),
                                    label: const Text("حذف"),
                                    onPressed: () {
                                      confirmDelete(purchase);
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PurchasesScreen()),
          );

          if (result == true) {
            refresh();
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildDateSelector(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: ListTile(
        leading: const Icon(Icons.calendar_today),
        title: const Text("التاريخ المحدد"),
        subtitle: Text("${selectedDate.day}/${selectedDate.month}/${selectedDate.year}"),
        trailing: const Icon(Icons.arrow_drop_down),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: selectedDate,
            firstDate: DateTime(2024),
            lastDate: DateTime(2035),
          );
          if (picked != null && mounted) {
            setState(() {
              selectedDate = picked;
            });
          }
        },
      ),
    );
  }
}
