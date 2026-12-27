import 'dart:io';
import 'dart:ui' as ui;

import 'package:esc_pos_utils/esc_pos_utils.dart' as esc;
import 'package:intl/intl.dart';

import '../printing/models/ticket_data.dart';
import '../printing/models/ticket_item.dart';
import '../printing/printer/bitmap_printer.dart';
import '../printing/renderer/ticket_renderer.dart';
import 'printer_config.dart';

class PrinterService {
  static String formatIQD(double amount) {
    return NumberFormat('#,###', 'en_US').format(amount);
  }
  // =========================
  // TEST PRINTER
  // =========================

  static Future<void> testPrint() async {
    final socket = await Socket.connect(
      PrinterConfig.cashierIp,
      PrinterConfig.cashierPort,
      timeout: const Duration(seconds: 5),
    );

    final profile = await esc.CapabilityProfile.load(name: 'XP-N160I');

    final generator = esc.Generator(esc.PaperSize.mm80, profile);

    List<int> bytes = [];

    bytes += generator.text(
      'مطعم برج عنكاوا',
      styles: const esc.PosStyles(
        align: esc.PosAlign.center,
        bold: true,
        height: esc.PosTextSize.size2,
        width: esc.PosTextSize.size2,
      ),
    );

    bytes += generator.hr();

    bytes += generator.text(
      'مطعم برج عنكاوا',
      styles: const esc.PosStyles(align: esc.PosAlign.center),
    );

    bytes += generator.feed(3);

    bytes += generator.cut();

    socket.add(bytes);

    await socket.flush();

    await socket.close();
  }

  static Future<void> testPrintForPrinter({
    required String ipAddress,
    required int port,
    required String printerName,
  }) async {
    final socket = await Socket.connect(
      ipAddress,
      port,
      timeout: const Duration(seconds: 5),
    );

    try {
      final profile = await esc.CapabilityProfile.load(name: 'XP-N160I');
      final generator = esc.Generator(esc.PaperSize.mm80, profile);
      final bytes = <int>[
        ...generator.text(
          'AHO REST',
          styles: const esc.PosStyles(
            align: esc.PosAlign.center,
            bold: true,
            height: esc.PosTextSize.size2,
            width: esc.PosTextSize.size2,
          ),
        ),
        ...generator.text('Printer Test', styles: const esc.PosStyles(align: esc.PosAlign.center, bold: true)),
        ...generator.hr(),
        ...generator.text('Printer: $printerName'),
        ...generator.text('IP: $ipAddress:$port'),
        ...generator.text('Connection OK', styles: const esc.PosStyles(align: esc.PosAlign.center, bold: true)),
        ...generator.feed(3),
        ...generator.cut(),
      ];

      socket.add(bytes);
      await socket.flush();
    } finally {
      await socket.close();
    }
  }

  // =========================
  // ORDER RECEIPT
  // =========================
static Future<void> printReceipt({
    required String tableName,
    required String orderNumber,
    required List<Map<String, dynamic>> items,
    required double total,
    required double subtotal,
    required double discount,
    required double discountPercent,
  }) async {
    final ticket = TicketData(
      type: TicketType.cashier,
      restaurantName: "برج عنكاوا",

      tableNumber: tableName.replaceAll("Table ", ""),

      orderNumber: orderNumber,

      cashier: "Admin",

      date: DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now()),

      items: items.map((e) {
        return TicketItem(
          name: e['name'].toString(),
          qty: (e['count'] as num).toInt(),
          price: (e['price'] as num).toDouble(),
        );
      }).toList(),

      total: total,
      subtotal: subtotal,
      discount: discount,
      discountPercent: discountPercent,
    );

    try {
      print("Before render");

      final renderer = TicketRenderer();

      final ui.Image image = await renderer.render(ticket);

      print("Bitmap generated: ${image.width} x ${image.height}");

      final bitmapPrinter = BitmapPrinter(
        ip: PrinterConfig.cashierIp,
        port: PrinterConfig.cashierPort,
      );

      await bitmapPrinter.printTicket(image);

      return;
    } catch (e, s) {
      print("RENDER ERROR:");
      print(e);
      print(s);

      rethrow;
    }
  }

  static Future<void> printKitchenOrder({
    required String tableName,
    required List<Map<String, dynamic>> items,
  }) async {
    final kitchenItems = items.where((item) => item['category'] != 'Shisha').toList();

    if (kitchenItems.isEmpty) {
      return;
    }

    final ticket = TicketData(
      type: TicketType.kitchen,
      restaurantName: "برج عنكاوا",

      tableNumber: tableName.replaceAll("Table ", ""),

      orderNumber: null,

      cashier: null,

      date: DateFormat('HH:mm').format(DateTime.now()),

      items: kitchenItems.map((e) {
        return TicketItem(
          name: e['name'].toString(),
          qty: (e['count'] as num).toInt(),
          price: 0, // برای آشپزخانه قیمت چاپ نمی‌شود
        );
      }).toList(),

      total: 0,
    );

    try {
      final renderer = TicketRenderer();

      final ui.Image image = await renderer.render(ticket);

      final bitmapPrinter = BitmapPrinter(
        ip: PrinterConfig.kitchenIp,
        port: PrinterConfig.kitchenPort,
      );

      await bitmapPrinter.printTicket(image);
    } catch (e, s) {
      print("KITCHEN PRINT ERROR:");
      print(e);
      print(s);

      rethrow;
    }
  }
  // =========================
  // HOOKAH ORDER
  // =========================

  static Future<void> printHookahOrder({
    required String tableName,
    required List<Map<String, dynamic>> items,
  }) async {
    final shishaItems = items.where((item) => item['category'] == 'Shisha').toList();

    if (shishaItems.isEmpty) {
      return;
    }

    final ticket = TicketData(
      type: TicketType.hookah,
      restaurantName: "برج عنكاوا",

      tableNumber: tableName.replaceAll("Table ", ""),

      orderNumber: null,

      cashier: null,

      date: DateFormat('HH:mm').format(DateTime.now()),

      items: shishaItems.map((e) {
        return TicketItem(name: e['name'].toString(), qty: (e['count'] as num).toInt(), price: 0);
      }).toList(),

      total: 0,
    );

    try {
      final renderer = TicketRenderer();

      final ui.Image image = await renderer.render(ticket);

      final bitmapPrinter = BitmapPrinter(
        ip: PrinterConfig.hookahIp,
        port: PrinterConfig.hookahPort,
      );

      await bitmapPrinter.printTicket(image);
    } catch (e, s) {
      print("HOOKAH PRINT ERROR:");
      print(e);
      print(s);

      rethrow;
    }
  }

  static Future<void> printReport({
    required String period,
    required double sales,
    required double expenses,
    required double purchases,
    required double supplierDebt,
    required double grossProfit,
    required double netProfit,
    String? printerIp,
    int? printerPort,
  }) async {
    final ticket = TicketData(
      type: TicketType.report,

      restaurantName: "برج عنكاوا",

      tableNumber: null,
      orderNumber: null,
      cashier: null,

      date: DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now()),

      items: [
        TicketItem(name: "المبیعات", qty: 1, price: sales),
        TicketItem(name: "المصاريف", qty: 1, price: expenses),
        TicketItem(name: "المشتريات", qty: 1, price: purchases),
        TicketItem(name: "ديون الموردين", qty: 1, price: supplierDebt),
        TicketItem(name: "الربح الإجمالي", qty: 1, price: grossProfit),
        TicketItem(name: "الربح الصافي", qty: 1, price: netProfit),
      ],

      total: netProfit,
    );

    try {
      final renderer = TicketRenderer();

      final ui.Image image = await renderer.render(ticket);

      final bitmapPrinter = BitmapPrinter(
        ip: printerIp ?? PrinterConfig.cashierIp,
        port: printerPort ?? PrinterConfig.cashierPort,
      );

      await bitmapPrinter.printTicket(image);
    } catch (e, s) {
      print("REPORT PRINT ERROR:");
      print(e);
      print(s);

      rethrow;
    }
  }
}
