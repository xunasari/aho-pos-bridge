import 'package:flutter/material.dart';

//import '../data/table_storage.dart';
import '../models/table_model.dart';
import '../services/local_tables_service.dart';

class ReserveTableDialog extends StatefulWidget {
  final TableModel table;

  const ReserveTableDialog({super.key, required this.table});

  @override
  State<ReserveTableDialog> createState() => _ReserveTableDialogState();
}

class _ReserveTableDialogState extends State<ReserveTableDialog> {
  final nameController = TextEditingController();

  final phoneController = TextEditingController();

  final guestController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text("حجز طاوله ${widget.table.tableNumber}"),

      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameController,
            decoration: const InputDecoration(labelText: "اسم الزبون"),
          ),

          TextField(
            controller: phoneController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: "رقم الهاتف"),
          ),

          TextField(
            controller: guestController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: "عدد الضيوف"),
          ),
        ],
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
            widget.table.status = TableStatus.reserved;

            widget.table.reservedName = nameController.text;

            widget.table.reservedPhone = phoneController.text;

            widget.table.guests = int.tryParse(guestController.text) ?? 0;

            widget.table.reservedTime = DateTime.now();

            await LocalTablesService.updateTableStatus(
              tableNumber: widget.table.tableNumber,
              status: 'reserved',
            );

            Navigator.pop(context, true);
          },
          child: const Text("حجز"),
        ),
      ],
    );
  }
}
