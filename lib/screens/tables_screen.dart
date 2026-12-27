import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/order_model.dart';
import '../models/table_model.dart';
import '../services/local_realtime_service.dart';
import '../services/local_tables_service.dart';
import 'order_details_screen.dart';
import 'reservation_details_screen.dart';
import 'reserve_table_dialog.dart';
import 'table_order_screen.dart';

class TablesScreen extends StatefulWidget {
  const TablesScreen({super.key});

  @override
  State<TablesScreen> createState() => _TablesScreenState();
}

class _TablesScreenState extends State<TablesScreen> {
  String formatIQD(dynamic amount) {
    return NumberFormat('#,###', 'en_US').format((amount as num).toDouble());
  }

  List<TableModel> tables = [];
  Map<int, OrderModel> orders = {};

  late final LocalRealtimeService _localRealtimeService;
  StreamSubscription<void>? _localRealtimeSubscription;
  Timer? _realtimeRefreshTimer;
  bool _isLoadingTables = false;

  @override
  void initState() {
    super.initState();
    loadTables();
    _localRealtimeService = LocalRealtimeService();
    _localRealtimeSubscription = _localRealtimeService.tableChanges.listen((_) {
      _scheduleRealtimeRefresh();
    });
    _localRealtimeService.start();
  }

  void _scheduleRealtimeRefresh() {
    if (!mounted) return;

    _realtimeRefreshTimer?.cancel();
    _realtimeRefreshTimer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        loadTables();
      }
    });
  }

  TableStatus tableStatusFromText(String? status) {
    switch (status) {
      case 'occupied':
        return TableStatus.occupied;
      case 'reserved':
        return TableStatus.reserved;
      default:
        return TableStatus.empty;
    }
  }

  Future<void> loadTables() async {
    if (_isLoadingTables) return;
    _isLoadingTables = true;

    try {
      final overview = await LocalTablesService.loadOverview();
      final tableRows = overview.tables;

      final loadedTables = tableRows.map((row) {
        return TableModel(
          tableNumber: row['table_number'] as int,
          status: tableStatusFromText(row['status']?.toString()),
        );
      }).toList();

      final loadedOrders = <int, OrderModel>{};

      for (var index = 0; index < loadedTables.length; index++) {
        final table = loadedTables[index];
        if (table.status != TableStatus.occupied) continue;

        final order = tableRows[index]['order'] as Map<String, dynamic>?;

        if (order == null) {
          loadedOrders[table.tableNumber] = OrderModel(
            tableNumber: table.tableNumber,
            items: [],
            total: 0,
          );
          continue;
        }

        final orderItems = List<Map<String, dynamic>>.from(order['items'] as List);
        final items = orderItems.map((item) {
          final quantity = (item['quantity'] as num?)?.toInt() ?? 0;
          final price = (item['unit_price'] as num?)?.toDouble() ?? 0;

          return {
            "menuItemId": item['menu_item_id'],
            "priceType": item['price_type']?.toString() ?? 'normal',
            "name": item['name']?.toString() ?? "",
            "price": price,
            "count": quantity,
          };
        }).toList();

        final subtotal = (order['subtotal'] as num?)?.toDouble() ?? 0;

        final discount = (order['discount'] as num?)?.toDouble() ?? 0;

        double discountPercent = 0;

        if (subtotal > 0) {
          discountPercent = (discount / subtotal) * 100;
        }

        loadedOrders[table.tableNumber] = OrderModel(
          tableNumber: table.tableNumber,
          items: items,
          total: subtotal,
          discountPercent: discountPercent,
        );
      }

      if (!mounted) return;

      setState(() {
        tables = loadedTables;
        orders = loadedOrders;
      });
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Failed to load tables: $error")));
    } finally {
      _isLoadingTables = false;
    }
  }

  @override
  void dispose() {
    _realtimeRefreshTimer?.cancel();
    _localRealtimeSubscription?.cancel();
    _localRealtimeService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final availableWidth = MediaQuery.sizeOf(context).width;
    final columns = (availableWidth / 190).floor().clamp(3, 7).toInt();

    return GridView.builder(
      padding: const EdgeInsets.all(16),

      itemCount: tables.length,

      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.16,
      ),

      itemBuilder: (context, index) {
        final table = tables[index];

        final order = orders[table.tableNumber];

        int totalItems = 0;

        if (order != null) {
          for (var item in order.items) {
            totalItems += item["count"] as int;
          }
        }

        late Color statusColor;
        late Color statusBackground;
        late String statusLabel;

        switch (table.status) {
          case TableStatus.empty:
            statusColor = const Color(0xFF278556);
            statusBackground = const Color(0xFFE8F5EE);
            statusLabel = 'متاحة';
            break;

          case TableStatus.reserved:
            statusColor = const Color(0xFFB86509);
            statusBackground = const Color(0xFFFFF3E3);
            statusLabel = 'محجوزة';
            break;

          case TableStatus.occupied:
            statusColor = const Color(0xFFC1433E);
            statusBackground = const Color(0xFFFBEAE9);
            statusLabel = 'مشغولة';
            break;
        }

        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
          onTap: () async {
            if (table.status == TableStatus.empty) {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => TableOrderScreen(tableNumber: table.tableNumber)),
              );

              if (result == true && mounted) {
                await loadTables();
              }
            } else if (table.status == TableStatus.reserved) {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ReservationDetailsScreen(table: table)),
              );

              if (mounted) {
                await loadTables();
              }
            } else {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => OrderDetailsScreen(order: order!)),
              );

              if (mounted) {
                await loadTables();
              }
            }
          },

          onLongPress: () async {
            if (table.status != TableStatus.empty) return;

            final result = await showDialog(
              context: context,
              builder: (_) => ReserveTableDialog(table: table),
            );

            if (result == true && mounted) {
              await loadTables();
            }
          },

            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'طاولة ${table.tableNumber}',
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusBackground,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (table.status == TableStatus.empty)
                    Text('اضغط لفتح طلب', style: TextStyle(color: Colors.grey.shade600)),
                  if (table.status == TableStatus.reserved)
                    Text(table.reservedName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (table.status == TableStatus.occupied) ...[
                    Text('$totalItems أصناف', style: TextStyle(color: Colors.grey.shade700)),
                    const SizedBox(height: 3),
                    Text(
                      '${formatIQD(order?.total ?? 0)} IQD',
                      style: TextStyle(color: statusColor, fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
