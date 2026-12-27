import 'package:flutter/material.dart';

import '../services/local_tables_service.dart';

class ManageTablesScreen extends StatefulWidget {
  const ManageTablesScreen({super.key});

  @override
  State<ManageTablesScreen> createState() => _ManageTablesScreenState();
}

class _ManageTablesScreenState extends State<ManageTablesScreen> {
  List<Map<String, dynamic>> tables = [];

  @override
  void initState() {
    super.initState();
    loadTables();
  }

  Future<void> loadTables() async {
    final data = await LocalTablesService.loadManagedTables();

    setState(() {
      tables = List<Map<String, dynamic>>.from(data);
    });
  }

  Color getStatusColor(String status) {
    switch (status) {
      case 'occupied':
        return Colors.red;

      case 'reserved':
        return Colors.orange;

      default:
        return Colors.green;
    }
  }

  Future<void> addTable() async {
    await LocalTablesService.addManagedTable();
    await loadTables();
  }

  Future<void> deleteTable(Map<String, dynamic> table) async {
    if (table['status'] != 'empty') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Cannot delete Reserved or Occupied table."),
        ),
      );

      return;
    }

    await LocalTablesService.deactivateManagedTable(
      (table['table_number'] as num).toInt(),
    );

    await loadTables();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("ادارة طولة")),

      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(15),
            color: Colors.grey.shade200,

            child: Text(
              "مجموع الطولات : ${tables.length}",
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),

          Expanded(
            child: ListView.builder(
              itemCount: tables.length,
              padding: EdgeInsets.only(
                bottom: 96 + MediaQuery.paddingOf(context).bottom,
              ),

              itemBuilder: (context, index) {
                final table = tables[index];

                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: getStatusColor(table['status']),
                    ),

                    title: Text("الطوله ${table['table_number']}"),

                    subtitle: Text(table['status']),

                    trailing: IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),

                      onPressed: () {
                        showDialog(
                          context: context,

                          builder: (_) {
                            return AlertDialog(
                              title: const Text("حذف طولة"),

                              content: Text(
                                "حذف طولة ${table['table_number']} ?",
                              ),

                              actions: [
                                TextButton(
                                  onPressed: () {
                                    Navigator.pop(context);
                                  },

                                  child: const Text("الغاء"),
                                ),

                                ElevatedButton(
                                  onPressed: () async {
                                    Navigator.pop(context);

                                    await deleteTable(table);
                                  },

                                  child: const Text("حذف"),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),

        label: const Text("إضافة طوله"),

        onPressed: addTable,
      ),
    );
  }
}
