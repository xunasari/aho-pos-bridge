import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/order_model.dart';
import '../services/local_order_details_service.dart';
import '../services/printer_service.dart';
import '../widgets/responsive_content.dart';
import 'menu_screen.dart';

class OrderDetailsScreen extends StatefulWidget {
  final OrderModel order;

  const OrderDetailsScreen({super.key, required this.order});

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen> {
  @override
  void initState() {
    super.initState();
    refreshOrderItemsFromLocalApi();
  }

  String formatIQD(dynamic amount) {
    final value = (amount as num).toDouble();
    return NumberFormat('#,###', 'en_US').format(value);
  }

  String priceTypeLabel(dynamic priceType) {
    switch (priceType?.toString()) {
      case 'special':
        return 'مخصوص';
      case 'vip':
        return 'VIP';
      default:
        return 'عادي';
    }
  }

  List<Map<String, dynamic>> getNewItemsToPrint() {
    final List<Map<String, dynamic>> result = [];

    for (final item in widget.order.items) {
      final current = (item["count"] as num?)?.toInt() ?? 0;

      final printed = (item["printedCount"] as num?)?.toInt() ?? 0;

      final difference = current - printed;

      if (difference <= 0) continue;

      result.add({...item, "count": difference});
    }

    return result;
  }

  List<Map<String, dynamic>> getPrintDeltas(List<Map<String, dynamic>> items) {
    final result = <Map<String, dynamic>>[];

    for (final item in items) {
      final quantity = (item['quantity'] as num?)?.toInt() ?? 0;
      final printedQuantity = (item['printed_quantity'] as num?)?.toInt() ?? 0;
      final delta = quantity - printedQuantity;

      if (delta <= 0) continue;

      result.add({
        'id': item['order_item_id'],
        'order_item_id': item['order_item_id'],
        'menuItemId': item['menu_item_id'],
        'priceType': item['price_type']?.toString() ?? 'normal',
        'name': item['name']?.toString() ?? '',
        'category': item['category']?.toString() ?? '',
        'price': (item['unit_price'] as num?)?.toDouble() ?? 0,
        'count': delta,
        'quantity': quantity,
      });
    }

    return result;
  }

  Future<void> acknowledgePrintedItems(String orderId, List<Map<String, dynamic>> items) async {
    try {
      await LocalOrderDetailsService.markPrinted(orderId: orderId, items: items);
    } catch (error) {
      throw StateError('Ticket printed, but its print state could not be recorded: $error');
    }
  }

  double get total {
    double t = 0;

    for (var item in widget.order.items) {
      t += (item["price"] as num) * (item["count"] as int);
    }

    return t;
  }

  Future<void> refreshOrderItemsFromLocalApi() async {
    final order = await LocalOrderDetailsService.loadOpenOrder(widget.order.tableNumber);

    if (order == null) return;

    final items = List<Map<String, dynamic>>.from(order['items'] as List).map((item) {
      return {
        'id': item['id'],
        'menuItemId': item['menu_item_id'],
        'priceType': item['price_type']?.toString() ?? 'normal',
        'name': item['item_name']?.toString() ?? '',
        'price': (item['unit_price'] as num).toDouble(),
        'count': (item['quantity'] as num).toInt(),
        'printedCount': (item['printed_quantity'] as num).toInt(),
        'category': item['category_name']?.toString() ?? '',
      };
    }).toList();

    if (!mounted) return;

    setState(() {
      widget.order.items = items;
      widget.order.total = total;

      final subtotal = (order['subtotal'] as num).toDouble();
      final discount = (order['discount'] as num).toDouble();
      widget.order.discountPercent = subtotal > 0 ? (discount / subtotal) * 100 : 0;
    });
  }

  Future<void> saveChangesToLocalApi() async {
    await LocalOrderDetailsService.saveChanges(
      tableNumber: widget.order.tableNumber,
      items: widget.order.items,
      discount: widget.order.discountAmount,
    );

    widget.order.total = total;
  }

  Future<void> completeOrderLocally() {
    return LocalOrderDetailsService.completeOrder(
      tableNumber: widget.order.tableNumber,
      subtotal: total,
      discount: widget.order.discountAmount,
      total: widget.order.finalTotal,
    );
  }

  /// Cancels an unserved order. Cancelled orders are not counted as sales.
  Future<void> cancelOrderLocally() {
    return LocalOrderDetailsService.cancelOrder(tableNumber: widget.order.tableNumber);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Table ${widget.order.tableNumber}")),

      body: ResponsiveContent(
        maxWidth: 1200,
        padding: const EdgeInsets.all(16),

        child: Column(
          children: [
            Expanded(
              child: ListView.separated(
                itemCount: widget.order.items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),

                itemBuilder: (context, index) {
                  final item = widget.order.items[index];

                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      title: Text(item["name"]),

                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                priceTypeLabel(item['priceType']),
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(formatIQD(item["price"])),
                          ],
                        ),
                      ),

                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,

                        children: [
                          IconButton.filledTonal(
                            icon: const Icon(Icons.remove),
                            onPressed: () {
                              setState(() {
                                if (item["count"] > 1) {
                                  item["count"]--;
                                } else {
                                  if (widget.order.items.length == 1) {
                                    showDialog(
                                      context: context,
                                      builder: (context) {
                                        return AlertDialog(
                                          title: const Text("إلغاء الطلب"),
                                          content: const Text(
                                            "لم يبقَ أي عنصر. هل تريد إلغاء الطلب؟ لن يُسجَّل أي مبلغ في الحسابات.",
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
                                                try {
                                                  await cancelOrderLocally();

                                                  if (!context.mounted) return;

                                                  Navigator.pop(context);

                                                  Navigator.pop(context, true);
                                                } catch (error) {
                                                  if (!context.mounted) return;

                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        "Failed to cancel order: $error",
                                                      ),
                                                    ),
                                                  );
                                                }
                                              },
                                              child: const Text("إلغاء الطلب"),
                                            ),
                                          ],
                                        );
                                      },
                                    );
                                  } else {
                                    widget.order.items.removeAt(index);
                                  }
                                }
                              });
                            },
                          ),

                          SizedBox(
                            width: 38,
                            child: Text(
                              item["count"].toString(),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                            ),
                          ),

                          IconButton.filled(
                            icon: const Icon(Icons.add),
                            onPressed: () {
                              setState(() {
                                item["count"]++;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            Column(
              children: [
                Text(
                  "Total: IQD ${formatIQD(total)}",
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),

                if (widget.order.discountPercent > 0) ...[
                  const SizedBox(height: 6),

                  Text(
                    "Discount: ${widget.order.discountPercent.toStringAsFixed(0)}%",
                    style: const TextStyle(
                      color: Colors.green,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  Text(
                    "Final Total: IQD ${formatIQD(widget.order.finalTotal)}",
                    style: const TextStyle(
                      color: Colors.red,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.discount),
                label: const Text("خصم"),
                onPressed: () async {
                  final result = await showDialog<double>(
                    context: context,
                    builder: (context) {
                      double selected = widget.order.discountPercent;

                      return AlertDialog(
                        title: const Text("اختر نسبة الخصم"),
                        content: StatefulBuilder(
                          builder: (context, setDialogState) {
                            final discountAmount = total * (selected / 100);

                            final finalTotal = total - discountAmount;

                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                DropdownButton<double>(
                                  value: selected,
                                  isExpanded: true,
                                  items: List.generate(11, (index) {
                                    final value = (index * 5).toDouble();

                                    return DropdownMenuItem(
                                      value: value,
                                      child: Text("${value.toInt()}%"),
                                    );
                                  }),
                                  onChanged: (value) {
                                    if (value == null) return;

                                    setDialogState(() {
                                      selected = value;
                                    });
                                  },
                                ),

                                const SizedBox(height: 25),

                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text("المجموع"),
                                    Text("${formatIQD(total)} IQD"),
                                  ],
                                ),

                                const SizedBox(height: 8),

                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text("قيمة الخصم"),
                                    Text("${formatIQD(discountAmount)} IQD"),
                                  ],
                                ),

                                const Divider(),

                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      "الإجمالي",
                                      style: TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                    Text(
                                      "${formatIQD(finalTotal)} IQD",
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.red,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text("إلغاء"),
                          ),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(context, selected);
                            },
                            child: const Text("حفظ"),
                          ),
                        ],
                      );
                    },
                  );

                  if (result != null) {
                    setState(() {
                      widget.order.discountPercent = result;
                    });
                  }
                },
              ),
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text("إضافة عناصر"),
                onPressed: () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MenuScreen(
                        tableNumber: widget.order.tableNumber,
                        addToExistingOrder: true,
                      ),
                    ),
                  );

                  if (result == true) {
                    await refreshOrderItemsFromLocalApi();
                  }

                  if (mounted) {
                    setState(() {
                      widget.order.total = total;
                    });
                  }
                },
              ),
            ),

            const SizedBox(height: 10),

            // SEND ORDER
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.restaurant),
                label: const Text("إرسال الطلب"),

                onPressed: () async {
                  try {
                    await saveChangesToLocalApi();
                    var printData = await LocalOrderDetailsService.loadPrintData(
                      widget.order.tableNumber,
                    );

                    if (printData == null) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(const SnackBar(content: Text("لا يوجد طلب مفتوح للإرسال")));
                      return;
                    }

                    final kitchenItems = getPrintDeltas(
                      List<Map<String, dynamic>>.from(printData['items'] as List),
                    ).where((item) => item['category'] != 'Shisha').toList();

                    if (kitchenItems.isNotEmpty) {
                      await PrinterService.printKitchenOrder(
                        tableName: "Table ${widget.order.tableNumber}",
                        items: kitchenItems,
                      );
                      await acknowledgePrintedItems(printData['id'].toString(), kitchenItems);
                    }

                    printData = await LocalOrderDetailsService.loadPrintData(widget.order.tableNumber);
                    if (printData == null) return;

                    final shishaItems = getPrintDeltas(
                      List<Map<String, dynamic>>.from(printData['items'] as List),
                    ).where((item) => item['category'] == 'Shisha').toList();

                    if (shishaItems.isNotEmpty) {
                      await PrinterService.printHookahOrder(
                        tableName: "Table ${widget.order.tableNumber}",
                        items: shishaItems,
                      );
                      await acknowledgePrintedItems(printData['id'].toString(), shishaItems);
                    }

                    if (kitchenItems.isEmpty && shishaItems.isEmpty) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(const SnackBar(content: Text("لا توجد عناصر جديدة للإرسال")));
                      return;
                    }

                    await refreshOrderItemsFromLocalApi();

                    if (!context.mounted) return;

                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text("Order Sent")));
                  } catch (error) {
                    if (!context.mounted) return;

                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text("Printer Error: $error")));
                  }
                },
              ),
            ),

            const SizedBox(height: 10),

            // CASHIER RECEIPT
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.print),
                label: const Text("طباعة الفاتورة"),

                onPressed: () async {
                  try {
                    await saveChangesToLocalApi();
                    final printData = await LocalOrderDetailsService.loadPrintData(
                      widget.order.tableNumber,
                    );

                    if (printData == null) return;

                    final receiptItems = List<Map<String, dynamic>>.from(printData['items'] as List)
                        .map(
                          (item) => {
                            'name': item['name'],
                            'count': item['quantity'],
                            'price': item['unit_price'],
                          },
                        )
                        .toList();
                    final subtotal = (printData['subtotal'] as num).toDouble();
                    final discount = (printData['discount'] as num).toDouble();

                    await PrinterService.printReceipt(
                      tableName: "Table ${widget.order.tableNumber}",
                      orderNumber: printData['order_number'].toString(),
                      items: receiptItems,
                      subtotal: subtotal,
                      discount: discount,
                      discountPercent: subtotal > 0 ? (discount / subtotal) * 100 : 0,
                      total: (printData['total'] as num).toDouble(),
                    );

                    if (!context.mounted) return;

                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text("Receipt Printed")));
                  } catch (error) {
                    if (!context.mounted) return;

                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text("Printer Error: $error")));
                  }
                },
              ),
            ),
            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,

              child: ElevatedButton(
                onPressed: () async {
                  try {
                    await saveChangesToLocalApi();

                    if (!context.mounted) return;

                    Navigator.pop(context, true);
                  } catch (error) {
                    if (!context.mounted) return;

                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text("Failed to save changes: $error")));
                  }
                },

                child: const Text("حفظ التغييرات"),
              ),
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,

              child: ElevatedButton(
                onPressed: () async {
                  try {
                    await completeOrderLocally();

                    if (!context.mounted) return;

                    Navigator.pop(context, true);
                  } catch (error) {
                    if (!context.mounted) return;

                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text("Failed to complete order: $error")));
                  }
                },

                child: const Text("إغلاق الطاولة"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
