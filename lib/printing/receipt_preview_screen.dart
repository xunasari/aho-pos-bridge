import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'renderer/ticket_renderer.dart';
import 'models/ticket_data.dart';
import 'models/ticket_item.dart';

class ReceiptPreviewScreen extends StatefulWidget {
  const ReceiptPreviewScreen({super.key});

  @override
  State<ReceiptPreviewScreen> createState() => _ReceiptPreviewScreenState();
}

class _ReceiptPreviewScreenState extends State<ReceiptPreviewScreen> {
  ui.Image? image;

  @override
  void initState() {
    super.initState();
    loadImage();
  }

  Future<void> loadImage() async {
    final renderer = TicketRenderer();

    image = await  renderer.render(
      TicketData(
        type: TicketType.cashier,
        
        restaurantName: "برج عنكاوا",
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
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Receipt Preview")),

      body: Center(
        child: image == null ? const CircularProgressIndicator() : RawImage(image: image),
      ),
    );
  }
}
