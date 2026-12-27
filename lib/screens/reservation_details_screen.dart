import 'package:flutter/material.dart';

import '../models/table_model.dart';
import '../services/local_tables_service.dart';
import 'menu_screen.dart';

class ReservationDetailsScreen extends StatelessWidget {
  final TableModel table;

  const ReservationDetailsScreen({super.key, required this.table});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Table ${table.tableNumber}")),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Reservation", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),

            const SizedBox(height: 25),

            Text("Customer : ${table.reservedName}"),
            const SizedBox(height: 10),

            Text("Phone : ${table.reservedPhone}"),
            const SizedBox(height: 10),

            Text("Guests : ${table.guests}"),
            const SizedBox(height: 10),

            Text("Reserved Time : ${table.reservedTime}"),

            const Spacer(),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  table.status = TableStatus.occupied;

                  await LocalTablesService.updateTableStatus(
                    tableNumber: table.tableNumber,
                    status: 'occupied',
                  );

                  await Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => MenuScreen(tableNumber: table.tableNumber)),
                  );
                },
                child: const Text("Start Order"),
              ),
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () async {
                  table.status = TableStatus.empty;

                  table.reservedName = "";

                  table.reservedPhone = "";

                  table.guests = 0;

                  table.reservedTime = null;

                  await LocalTablesService.updateTableStatus(
                    tableNumber: table.tableNumber,
                    status: 'empty',
                  );

                  Navigator.pop(context);
                },
                child: const Text("Cancel Reservation"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
