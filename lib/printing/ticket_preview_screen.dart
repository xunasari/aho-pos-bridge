import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'models/ticket_data.dart';
import 'models/ticket_item.dart';
import 'printer/bitmap_printer.dart';
import 'renderer/ticket_renderer.dart';

class TicketPreviewScreen extends StatefulWidget {
  const TicketPreviewScreen({super.key});

  @override
  State<TicketPreviewScreen> createState() => _TicketPreviewScreenState();
}

class _TicketPreviewScreenState extends State<TicketPreviewScreen> {
  ui.Image? image;

  bool loading = true;
  bool printing = false;

  @override
  void initState() {
    super.initState();
    loadPreview();
  }

  Future<void> loadPreview() async {
    final renderer = TicketRenderer();

    image = await renderer.render(
      TicketData(
        type: TicketType.cashier,
        restaurantName: "برج عنكاوا",

        tableNumber: "12",

        orderNumber: "105",

        cashier: "Admin",

        date: "27/07/2026",

        total: 21000,

        items: [
          TicketItem(name: "كباب", qty: 2, price: 9000),
          TicketItem(name: "بيبسي", qty: 1, price: 2000),
          TicketItem(name: "چاي", qty: 1, price: 1000),
        ],
      ),
    );

    if (!mounted) return;

    setState(() {
      loading = false;
    });
  }

  Future<void> printTicket() async {
    if (image == null || printing) return;

    setState(() {
      printing = true;
    });

    final printer = BitmapPrinter(ip: "192.168.123.100", port: 9100);

    try {
      await printer.printTicket(image!);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Receipt printed successfully"),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Printing failed\n$e"), backgroundColor: Colors.red));
    } finally {
      if (mounted) {
        setState(() {
          printing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Ticket Preview"),
        actions: [
          IconButton(
            onPressed: printing ? null : printTicket,
            icon: printing
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.print),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Container(
              color: Colors.grey.shade300,
              alignment: Alignment.topCenter,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: RawImage(image: image),
              ),
            ),
    );
  }
}
