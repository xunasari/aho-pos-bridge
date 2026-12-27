import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../renderer/text_painter.dart';

class _RenderedPage {
  _RenderedPage({required this.recorder, required this.canvas});

  ui.PictureRecorder recorder;

  Canvas canvas;

  double y = 0;

  final List<ui.Image> completedPages = [];

  Future<void> finish({required double width, required double height}) async {
    final picture = recorder.endRecording();

    final image = await picture.toImage(width.toInt(), height.toInt());

    completedPages.add(image);
  }
}

enum _ReportTableType { sales, purchases, expenses }

class ReportImageRenderer {
  const ReportImageRenderer._();

  static const double a4Width = 1240;
  static const double a4Height = 1754;
  static const double pagePadding = 70;
  static const double pageTop = 70;

  static const double pageBottom = 1650;
  static const double safeBottom = 1500;

  static _RenderedPage createPage() {
    final recorder = ui.PictureRecorder();

    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, a4Width, a4Height));

    canvas.drawRect(Rect.fromLTWH(0, 0, a4Width, a4Height), Paint()..color = Colors.white);

    return _RenderedPage(recorder: recorder, canvas: canvas)..y = pageTop;
  }

  static Future<ui.Image> renderTestPage({
    required String period,
    required String cashier,

    required String totalSales,
    required String totalPurchases,
    required String totalExpenses,
    required String netProfit,

    required String orders,
    required String invoices,
    required String foods,
    required String drinks,
    required String hookahs,

    required List<Map<String, dynamic>> salesRows,
    required Map<String, String> tablesById,
    required List<Map<String, dynamic>> purchaseRows,
    required List<Map<String, dynamic>> expenseRows,
  }) async {
    final recorder = ui.PictureRecorder();

    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, a4Width, a4Height));

    canvas.drawRect(Rect.fromLTWH(0, 0, a4Width, a4Height), Paint()..color = Colors.white);

    double y = drawHeader(canvas: canvas, period: period, cashier: cashier);

    y = drawSummary(
      canvas: canvas,
      y: y,
      totalSales: totalSales,
      totalPurchases: totalPurchases,
      totalExpenses: totalExpenses,
      netProfit: netProfit,
    );

    y = drawStatistics(
      canvas: canvas,
      y: y,
      orders: orders,
      invoices: invoices,
      foods: foods,
      drinks: drinks,
      hookahs: hookahs,
    );

    y = drawSalesTable(canvas: canvas, y: y, salesRows: salesRows, tablesById: tablesById);
    y = drawPurchasesTable(canvas: canvas, y: y, purchaseRows: purchaseRows);
    y = drawExpensesTable(canvas: canvas, y: y, expenseRows: expenseRows);

    final picture = recorder.endRecording();

    return picture.toImage(a4Width.toInt(), a4Height.toInt());
  }

  static Future<Uint8List> renderTestPagePng({
    required String period,
    required String cashier,

    required String totalSales,
    required String totalPurchases,
    required String totalExpenses,
    required String netProfit,

    required String orders,
    required String invoices,
    required String foods,
    required String drinks,
    required String hookahs,

    required List<Map<String, dynamic>> salesRows,
    required Map<String, String> tablesById,
    required List<Map<String, dynamic>> purchaseRows,
    required List<Map<String, dynamic>> expenseRows,
  }) async {
    final image = await renderTestPage(
      period: period,
      cashier: cashier,

      totalSales: totalSales,
      totalPurchases: totalPurchases,
      totalExpenses: totalExpenses,
      netProfit: netProfit,

      orders: orders,
      invoices: invoices,
      foods: foods,
      drinks: drinks,
      hookahs: hookahs,

      salesRows: salesRows,
      tablesById: tablesById,
      purchaseRows: purchaseRows,
      expenseRows: expenseRows,
    );

    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);

    image.dispose();

    return bytes!.buffer.asUint8List();
  }

  /// Renders the financial report into one or more fixed-size A4 page images.
  /// The first page follows the original drawing order exactly; continuation
  /// pages repeat the existing report header and the active table heading.
  static Future<List<Uint8List>> renderReportPagesPng({
    required String period,
    required String cashier,
    required String totalSales,
    required String totalPurchases,
    required String totalExpenses,
    required String netProfit,
    required String orders,
    required String invoices,
    required String foods,
    required String drinks,
    required String hookahs,
    required List<Map<String, dynamic>> salesRows,
    required Map<String, String> tablesById,
    required List<Map<String, dynamic>> purchaseRows,
    required List<Map<String, dynamic>> expenseRows,
  }) async {
    final pages = <ui.Image>[];
    var page = createPage();
    var y = drawHeader(canvas: page.canvas, period: period, cashier: cashier);

    y = drawSummary(
      canvas: page.canvas,
      y: y,
      totalSales: totalSales,
      totalPurchases: totalPurchases,
      totalExpenses: totalExpenses,
      netProfit: netProfit,
    );
    y = drawStatistics(
      canvas: page.canvas,
      y: y,
      orders: orders,
      invoices: invoices,
      foods: foods,
      drinks: drinks,
      hookahs: hookahs,
    );

    final sales = salesRows
        .map((row) => [
              row['item']?.toString() ?? '',
              row['quantity']?.toString() ?? '0',
              row['price']?.toString() ?? '0',
            ])
        .toList();
    (page, y) = await _drawPagedTable(
      page: page,
      y: y,
      pages: pages,
      period: period,
      cashier: cashier,
      title: 'جدول المبيعات',
      headers: const ['الصنف', 'الكمية', 'السعر'],
      rows: sales,
      total: totalSales,
      type: _ReportTableType.sales,
    );

    final purchases = purchaseRows
        .map((row) => [
              row['supplier']?.toString() ?? '',
              row['item']?.toString() ?? '',
              row['quantity']?.toString() ?? '0',
              row['price']?.toString() ?? '0',
              row['status']?.toString() ?? '',
            ])
        .toList();
    (page, y) = await _drawPagedTable(
      page: page,
      y: y,
      pages: pages,
      period: period,
      cashier: cashier,
      title: 'جدول المشتريات',
      headers: const ['المورد', 'الصنف', 'الكمية', 'الإجمالي', 'الحالة'],
      rows: purchases,
      total: totalPurchases,
      type: _ReportTableType.purchases,
    );

    final expenses = expenseRows
        .map((row) => [
              row['category']?.toString() ?? '',
              row['description']?.toString() ?? '',
              row['amount']?.toString() ?? '0',
            ])
        .toList();
    (page, y) = await _drawPagedTable(
      page: page,
      y: y,
      pages: pages,
      period: period,
      cashier: cashier,
      title: 'جدول المصروفات',
      headers: const ['الفئة', 'الوصف', 'المبلغ'],
      rows: expenses,
      total: totalExpenses,
      type: _ReportTableType.expenses,
    );

    await page.finish(width: a4Width, height: a4Height);
    pages.addAll(page.completedPages);

    final pngPages = <Uint8List>[];
    for (final image in pages) {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      pngPages.add(bytes!.buffer.asUint8List());
    }
    return pngPages;
  }

  static Future<(_RenderedPage, double)> _drawPagedTable({
    required _RenderedPage page,
    required double y,
    required List<ui.Image> pages,
    required String period,
    required String cashier,
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    required String total,
    required _ReportTableType type,
  }) async {
    final rowHeight = type == _ReportTableType.sales ? 44.0 : 42.0;
    final headerHeight = type == _ReportTableType.sales ? 56.0 : 52.0;
    const sectionHeight = 45.0;

    Future<void> nextPage() async {
      await page.finish(width: a4Width, height: a4Height);
      pages.addAll(page.completedPages);
      page = createPage();
      y = drawHeader(canvas: page.canvas, period: period, cashier: cashier);
    }

    Future<void> drawTableStart() async {
      if (y + sectionHeight + headerHeight + rowHeight > safeBottom) {
        await nextPage();
      }
      TicketTextPainter.drawCenter(
        canvas: page.canvas,
        paperWidth: a4Width,
        y: y,
        text: title,
        fontSize: 30,
      );
      y += sectionHeight;
      y = _drawPagedTableHeader(
        canvas: page.canvas,
        y: y,
        headers: headers,
        type: type,
      );
    }

    await drawTableStart();
    for (final row in rows) {
      if (y + rowHeight > safeBottom) {
        await nextPage();
        await drawTableStart();
      }
      y = _drawPagedTableRow(canvas: page.canvas, y: y, row: row, type: type);
    }

    const totalTopSpacing = 18.0;
    const totalHeight = 36.0;
    if (y + totalTopSpacing + totalHeight > safeBottom) {
      await nextPage();
      await drawTableStart();
    }

    _drawTableDivider(page.canvas, y, 1.5);
    y += totalTopSpacing;
    TicketTextPainter.drawRight(
      canvas: page.canvas,
      paperWidth: a4Width,
      y: y,
      text: 'المجموع: $total',
      fontSize: 22,
    );
    return (page, y + totalHeight);
  }

  static double _drawPagedTableHeader({
    required Canvas canvas,
    required double y,
    required List<String> headers,
    required _ReportTableType type,
  }) {
    if (type == _ReportTableType.sales) {
      TicketTextPainter.drawAt(canvas: canvas, x: 70, y: y, text: headers[2], fontSize: 22);
      TicketTextPainter.drawAt(canvas: canvas, x: 330, y: y, text: headers[1], fontSize: 22);
      TicketTextPainter.drawAt(canvas: canvas, x: 650, y: y, text: headers[0], fontSize: 22);
      y += 44;
      _drawTableDivider(canvas, y, 1.2);
      return y + 12;
    }
    if (type == _ReportTableType.purchases) {
      TicketTextPainter.drawAt(canvas: canvas, x: 930, y: y, text: headers[0], fontSize: 20);
      TicketTextPainter.drawAt(canvas: canvas, x: 640, y: y, text: headers[1], fontSize: 20);
      TicketTextPainter.drawAt(canvas: canvas, x: 420, y: y, text: headers[2], fontSize: 20);
      TicketTextPainter.drawAt(canvas: canvas, x: 240, y: y, text: headers[3], fontSize: 20);
      TicketTextPainter.drawAt(canvas: canvas, x: 60, y: y, text: headers[4], fontSize: 20);
    } else {
      TicketTextPainter.drawAt(canvas: canvas, x: 880, y: y, text: headers[0], fontSize: 20);
      TicketTextPainter.drawAt(canvas: canvas, x: 420, y: y, text: headers[1], fontSize: 20);
      TicketTextPainter.drawAt(canvas: canvas, x: 80, y: y, text: headers[2], fontSize: 20);
    }
    y += 42;
    _drawTableDivider(canvas, y, 1.2);
    return y + 10;
  }

  static double _drawPagedTableRow({
    required Canvas canvas,
    required double y,
    required List<String> row,
    required _ReportTableType type,
  }) {
    if (type == _ReportTableType.sales) {
      TicketTextPainter.drawAt(canvas: canvas, x: 70, y: y, text: row[2], fontSize: 22);
      TicketTextPainter.drawAt(canvas: canvas, x: 330, y: y, text: row[1], fontSize: 22);
      TicketTextPainter.drawAt(canvas: canvas, x: 650, y: y, text: row[0], fontSize: 22);
      return y + 44;
    }
    if (type == _ReportTableType.purchases) {
      TicketTextPainter.drawAt(canvas: canvas, x: 930, y: y, text: row[0], fontSize: 18);
      TicketTextPainter.drawAt(canvas: canvas, x: 640, y: y, text: row[1], fontSize: 18);
      TicketTextPainter.drawAt(canvas: canvas, x: 420, y: y, text: row[2], fontSize: 18);
      TicketTextPainter.drawAt(canvas: canvas, x: 240, y: y, text: row[3], fontSize: 18);
      TicketTextPainter.drawAt(canvas: canvas, x: 60, y: y, text: row[4], fontSize: 18);
    } else {
      TicketTextPainter.drawAt(canvas: canvas, x: 880, y: y, text: row[0], fontSize: 18);
      TicketTextPainter.drawAt(canvas: canvas, x: 420, y: y, text: row[1], fontSize: 18);
      TicketTextPainter.drawAt(canvas: canvas, x: 80, y: y, text: row[2], fontSize: 18);
    }
    return y + 42;
  }

  static void _drawTableDivider(Canvas canvas, double y, double width) {
    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = width,
    );
  }

  static double drawHeader({
    required Canvas canvas,
    required String period,
    required String cashier,
  }) {
    double y = 60;

    TicketTextPainter.drawCenter(
      canvas: canvas,
      paperWidth: a4Width,
      y: y,
      text: "BURJ ANKAWA",
      fontSize: 36,
    );

    y += 50;

    TicketTextPainter.drawCenter(
      canvas: canvas,
      paperWidth: a4Width,
      y: y,
      text: "Business Report",
      fontSize: 24,
    );

    y += 55;

    TicketTextPainter.drawCenter(
      canvas: canvas,
      paperWidth: a4Width,
      y: y,
      text: "التقرير المالي",
      fontSize: 38,
    );

    y += 55;

    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 2,
    );

    y += 30;

    TicketTextPainter.drawRight(
      canvas: canvas,
      paperWidth: a4Width,
      y: y,
      text: "الفترة : $period",
      fontSize: 26,
    );

    TicketTextPainter.drawLeft(
      canvas: canvas,
      y: y,
      text: DateTime.now().toString().substring(0, 19),
      fontSize: 22,
    );

    y += 40;

    TicketTextPainter.drawRight(
      canvas: canvas,
      paperWidth: a4Width,
      y: y,
      text: "الكاشير : $cashier",
      fontSize: 26,
    );

    y += 35;

    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.5,
    );

    return y + 25;
  }

  static double drawSummary({
    required Canvas canvas,
    required double y,
    required String totalSales,
    required String totalPurchases,
    required String totalExpenses,
    required String netProfit,
  }) {
    const rowHeight = 42.0;

    final rows = <List<String>>[
      ["المبيعات", totalSales],
      ["المشتريات", totalPurchases],
      ["المصروفات", totalExpenses],
      ["صافي الربح", netProfit],
    ];

    for (final row in rows) {
      TicketTextPainter.drawRight(
        canvas: canvas,
        paperWidth: a4Width,
        y: y,
        text: row[0],
        fontSize: 26,
      );

      TicketTextPainter.drawLeft(canvas: canvas, y: y, text: row[1], fontSize: 26);

      y += rowHeight;
    }

    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.5,
    );

    return y + 25;
  }

  static double drawStatistics({
    required Canvas canvas,
    required double y,
    required String orders,
    required String invoices,
    required String foods,
    required String drinks,
    required String hookahs,
  }) {
    TicketTextPainter.drawCenter(
      canvas: canvas,
      paperWidth: a4Width,
      y: y,
      text: "إحصائيات التقرير",
      fontSize: 30,
    );

    y += 45;

    final rows = <List<String>>[
      ["عدد الطلبات", orders],
      ["عدد الفواتير", invoices],
      ["عدد الوجبات", foods],
      ["عدد المشروبات", drinks],
      ["عدد الأراكيل", hookahs],
    ];

    for (final row in rows) {
      TicketTextPainter.drawRight(
        canvas: canvas,
        paperWidth: a4Width,
        y: y,
        text: row[0],
        fontSize: 24,
      );

      TicketTextPainter.drawLeft(canvas: canvas, y: y, text: row[1], fontSize: 24);

      y += 36;
    }

    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.5,
    );

    return y + 25;
  }

  static double drawSalesTable({
    required Canvas canvas,
    required double y,
    required List<Map<String, dynamic>> salesRows,
    required Map<String, String> tablesById,
  }) {
    TicketTextPainter.drawCenter(
      canvas: canvas,
      paperWidth: a4Width,
      y: y,
      text: "جدول المبيعات",
      fontSize: 30,
    );

    y += 45;

    final rows = <List<String>>[];

    for (final sale in salesRows) {
      rows.add([
        sale["item"]?.toString() ?? "",
        sale["quantity"]?.toString() ?? "0",
        sale["price"]?.toString() ?? "0",
      ]);
    }

    return drawTable(canvas: canvas, y: y, headers: const ["الصنف", "الكمية", "السعر"], rows: rows);
  }

  static double drawPurchaseTable({
    required Canvas canvas,
    required double y,
    required List<String> headers,
    required List<List<String>> rows,
  }) {
    const double rowHeight = 42;

    const double statusX = 60;
    const double totalX = 240;
    const double qtyX = 420;
    const double itemX = 640;
    const double supplierX = 930;

    // Header
    TicketTextPainter.drawAt(canvas: canvas, x: supplierX, y: y, text: headers[0], fontSize: 20);

    TicketTextPainter.drawAt(canvas: canvas, x: itemX, y: y, text: headers[1], fontSize: 20);

    TicketTextPainter.drawAt(canvas: canvas, x: qtyX, y: y, text: headers[2], fontSize: 20);

    TicketTextPainter.drawAt(canvas: canvas, x: totalX, y: y, text: headers[3], fontSize: 20);

    TicketTextPainter.drawAt(canvas: canvas, x: statusX, y: y, text: headers[4], fontSize: 20);

    y += rowHeight;

    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.2,
    );

    y += 10;

    for (final row in rows) {
      TicketTextPainter.drawAt(canvas: canvas, x: supplierX, y: y, text: row[0], fontSize: 18);

      TicketTextPainter.drawAt(canvas: canvas, x: itemX, y: y, text: row[1], fontSize: 18);

      TicketTextPainter.drawAt(canvas: canvas, x: qtyX, y: y, text: row[2], fontSize: 18);

      TicketTextPainter.drawAt(canvas: canvas, x: totalX, y: y, text: row[3], fontSize: 18);

      TicketTextPainter.drawAt(canvas: canvas, x: statusX, y: y, text: row[4], fontSize: 18);

      y += rowHeight;
    }

    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.5,
    );

    return y + 25;
  }

  static double drawPurchasesTable({
    required Canvas canvas,
    required double y,
    required List<Map<String, dynamic>> purchaseRows,
  }) {
    TicketTextPainter.drawCenter(
      canvas: canvas,
      paperWidth: a4Width,
      y: y,
      text: "جدول المشتريات",
      fontSize: 30,
    );

    y += 45;

    final rows = <List<String>>[];

    for (final purchase in purchaseRows) {
      rows.add([
        purchase["supplier"]?.toString() ?? "",

        purchase["item"]?.toString() ?? "",

        purchase["quantity"]?.toString() ?? "0",

        purchase["price"]?.toString() ?? "0",

        purchase["status"]?.toString() ?? "",
      ]);
    }

    return drawPurchaseTable(
      canvas: canvas,
      y: y,
      headers: const ["المورد", "الصنف", "الكمية", "الإجمالي", "الحالة"],
      rows: rows,
    );
  }

  static double drawExpenseTable({
    required Canvas canvas,
    required double y,
    required List<String> headers,
    required List<List<String>> rows,
  }) {
    const double rowHeight = 42;

    const double amountX = 80;
    const double descriptionX = 420;
    const double categoryX = 880;

    TicketTextPainter.drawAt(canvas: canvas, x: categoryX, y: y, text: headers[0], fontSize: 20);

    TicketTextPainter.drawAt(canvas: canvas, x: descriptionX, y: y, text: headers[1], fontSize: 20);

    TicketTextPainter.drawAt(canvas: canvas, x: amountX, y: y, text: headers[2], fontSize: 20);

    y += rowHeight;

    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.2,
    );

    y += 10;

    for (final row in rows) {
      TicketTextPainter.drawAt(canvas: canvas, x: categoryX, y: y, text: row[0], fontSize: 18);

      TicketTextPainter.drawAt(canvas: canvas, x: descriptionX, y: y, text: row[1], fontSize: 18);

      TicketTextPainter.drawAt(canvas: canvas, x: amountX, y: y, text: row[2], fontSize: 18);

      y += rowHeight;
    }

    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.5,
    );

    return y + 25;
  }

  static double drawExpensesTable({
    required Canvas canvas,
    required double y,
    required List<Map<String, dynamic>> expenseRows,
  }) {
    TicketTextPainter.drawCenter(
      canvas: canvas,
      paperWidth: a4Width,
      y: y,
      text: "جدول المصروفات",
      fontSize: 30,
    );

    y += 45;

    final rows = <List<String>>[];

    for (final expense in expenseRows) {
      rows.add([
        expense["category"]?.toString() ?? "",
        expense["description"]?.toString() ?? "",
        expense["amount"]?.toString() ?? "0",
      ]);
    }

    return drawExpenseTable(
      canvas: canvas,
      y: y,
      headers: const ["الفئة", "الوصف", "المبلغ"],
      rows: rows,
    );
  }

  static double drawTable({
    required Canvas canvas,
    required double y,
    required List<String> headers,
    required List<List<String>> rows,
  }) {
    const double rowHeight = 44;

    const double priceX = 70;
    const double qtyX = 330;
    const double itemX = 650;

    // ---------- Header ----------

    TicketTextPainter.drawAt(canvas: canvas, x: priceX, y: y, text: headers[2], fontSize: 22);

    TicketTextPainter.drawAt(canvas: canvas, x: qtyX, y: y, text: headers[1], fontSize: 22);

    TicketTextPainter.drawAt(canvas: canvas, x: itemX, y: y, text: headers[0], fontSize: 22);

    y += rowHeight;

    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.2,
    );

    y += 12;

    // ---------- Rows ----------

    for (final row in rows) {
      TicketTextPainter.drawAt(canvas: canvas, x: priceX, y: y, text: row[2], fontSize: 22);

      TicketTextPainter.drawAt(canvas: canvas, x: qtyX, y: y, text: row[1], fontSize: 22);

      TicketTextPainter.drawAt(canvas: canvas, x: itemX, y: y, text: row[0], fontSize: 22);

      y += rowHeight;
    }

    canvas.drawLine(
      Offset(pagePadding, y),
      Offset(a4Width - pagePadding, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.5,
    );

    return y + 25;
  }
}
