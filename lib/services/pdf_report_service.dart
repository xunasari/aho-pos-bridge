import 'dart:io';

import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/account_summary.dart';
import '../printing/pdf/report_image_renderer.dart';
import 'local_report_service.dart';

class PdfReportService {
  static const String _restaurantName = 'BURJ ANKAWA';
  static const String _applicationName = 'AHO REST POS';
  static const String _currency = 'IQD';
  static final NumberFormat _moneyFormatter = NumberFormat('#,##0', 'en_US');
  static final DateFormat _dateFormatter = DateFormat('dd MMM yyyy');
  static final DateFormat _dateTimeFormatter = DateFormat('dd MMM yyyy HH:mm');
  static final DateFormat _timeFormatter = DateFormat('HH:mm');
  static const PdfColor _ink = PdfColors.grey900;
  static const PdfColor _darkGrey = PdfColors.grey800;
  static const PdfColor _mediumGrey = PdfColors.grey600;
  static const PdfColor _lightGrey = PdfColors.grey200;
  static const PdfColor _rowGrey = PdfColors.grey100;
  static const PdfColor _white = PdfColors.white;
  static String formatIQD(double value) {
    return '${_moneyFormatter.format(value.round())} $_currency';
  }

  List<Map<String, dynamic>> _loadSalesRows(
    List<Map<String, dynamic>> orders,
    List<Map<String, dynamic>> orderItems,
  ) {
    final grouped = <String, Map<String, dynamic>>{};
    final itemsByOrderId = <String, List<Map<String, dynamic>>>{};

    for (final item in orderItems) {
      final orderId = item['order_id']?.toString();
      if (orderId == null) continue;
      (itemsByOrderId[orderId] ??= []).add(item);
    }

    for (final order in orders) {
      final items = itemsByOrderId[order['id']?.toString()] ?? const [];

      for (final item in items) {
        final itemName = item['item_name']?.toString() ?? '';

        final quantity = _asDouble(item['quantity']).toInt();

        final price = _asDouble(item['unit_price']);

        if (!grouped.containsKey(itemName)) {
          grouped[itemName] = {"item": itemName, "quantity": 0, "price": 0.0};
        }

        grouped[itemName]!["quantity"] += quantity;
        grouped[itemName]!["price"] += price * quantity;
      }
    }

    return grouped.values.toList();
  }

  List<Map<String, dynamic>> _buildPurchaseRows(List<Map<String, dynamic>> purchases) {
    final grouped = <String, Map<String, dynamic>>{};

    for (final purchase in purchases) {
      final item = purchase['item_name']?.toString() ?? '';

      final supplier = purchase['supplier_name']?.toString() ?? '';

      final quantity = _asDouble(purchase['quantity']);

      final total = _asDouble(purchase['total_price']);

      final paid = purchase['paid'] == true ? "مدفوع" : "غير مدفوع";

      if (!grouped.containsKey(item)) {
        grouped[item] = {
          "supplier": supplier,
          "item": item,
          "quantity": 0.0,
          "price": 0.0,
          "status": paid,
        };
      }

      grouped[item]!["quantity"] += quantity;

      grouped[item]!["price"] += total;
    }

    return grouped.values.toList();
  }

  List<Map<String, dynamic>> _buildExpenseRows(
    List<Map<String, dynamic>> expenses,
    Map<String, String> expenseCategoriesById,
  ) {
    final rows = <Map<String, dynamic>>[];

    for (final expense in expenses) {
      final categoryId = expense['category_id']?.toString() ?? '';

      rows.add({
        "category": expenseCategoriesById[categoryId] ?? "غير محدد",

        "description": expense['description']?.toString() ?? "",

        "amount": _asDouble(expense['amount']),
      });
    }

    return rows;
  }

  Future<void> generateBusinessReport({
    required String period,
    required String cashier,
    required DateTime start,
    required DateTime end,
  }) async {
    final generatedAt = DateTime.now();
    final results = await Future.wait<dynamic>([
      LocalReportService.loadSummaryByDate(start, end),
      LocalReportService.loadBusinessReportData(start, end),
    ]);

    final summary = results[0] as AccountSummary;
    final businessData = results[1] as LocalBusinessReportData;
    final orders = businessData.orders;
    final expenses = businessData.expenses;
    final purchases = businessData.purchases;
    final tablesById = {
      for (final table in businessData.tables)
        if (table['id'] != null) table['id'].toString(): 'Table ${table['table_number'] ?? '—'}',
    };
    final expenseCategoriesById = {
      for (final category in businessData.expenseCategories)
        if (category['id'] != null) category['id'].toString(): _displayText(category['name']),
    };

    final statistics = _loadBusinessStatistics(businessData.orderItems);
    final supplierDebts = _buildSupplierDebts(purchases);

    final reportData = <String, dynamic>{
      'summary': summary,
      'orders': orders,
      'expenses': expenses,
      'purchases': purchases,
      'supplierDebts': supplierDebts,
      'statistics': statistics,
      'tablesById': tablesById,
      'expenseCategoriesById': expenseCategoriesById,
      'period': period,
      'cashier': cashier,
      'start': start,
      'end': end,
      'generatedAt': generatedAt,
    };

    final pdf = pw.Document(
      title: '$_restaurantName Business Report',
      author: _applicationName,
      subject: 'Business report for $period',
      creator: _applicationName,
    );

    final salesRows = _loadSalesRows(orders, businessData.orderItems);
    final purchaseRows = _buildPurchaseRows(purchases);
    final expenseRows = _buildExpenseRows(expenses, expenseCategoriesById);

    final pngPages = await ReportImageRenderer.renderReportPagesPng(
      period: period,
      cashier: cashier,
      totalSales: formatIQD(summary.sales),
      totalPurchases: formatIQD(summary.purchases),
      totalExpenses: formatIQD(summary.expenses),
      netProfit: formatIQD(summary.netProfit),
      orders: "${orders.length}",
      invoices: "${orders.length}",
      foods: "${statistics['food'] ?? 0}",
      drinks: "${statistics['drink'] ?? 0}",
      hookahs: "${statistics['hookah'] ?? 0}",
      salesRows: salesRows,
      tablesById: tablesById,
      purchaseRows: purchaseRows,
      expenseRows: expenseRows,
    );

    for (final pngBytes in pngPages) {
      final image = pw.MemoryImage(pngBytes);
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (context) {
            return pw.Center(child: pw.Image(image));
          },
        ),
      );
    }
    // return;
    // ===== OLD PDF ENGINE =====
    // pdf.addPage(
    // pw.MultiPage(
    // pageFormat: PdfPageFormat.a4,
    //margin: const pw.EdgeInsets.fromLTRB(30, 26, 30, 34),
    //header: (context) => buildHeader(
    //period: period,
    //cashier: cashier,
    //start: start,
    //end: end,
    //generatedAt: generatedAt,
    //),
    //footer: buildFooter,
    //build: (context) => _buildReportPages(reportData),
    //),
    //);
    // ===== END OLD PDF ENGINE =====

    final directory = await getApplicationDocumentsDirectory();
    final fileName = 'business_report_${DateFormat('yyyyMMdd_HHmm').format(generatedAt)}.pdf';
    final file = File('${directory.path}/$fileName');

    await file.writeAsBytes(await pdf.save(), flush: true);
    await OpenFilex.open(file.path);
  }

  List<pw.Widget> _buildReportPages(Map<String, dynamic> reportData) {
    final summary = reportData['summary'] as AccountSummary;
    final orders = reportData['orders'] as List<Map<String, dynamic>>;
    final expenses = reportData['expenses'] as List<Map<String, dynamic>>;
    final purchases = reportData['purchases'] as List<Map<String, dynamic>>;
    final supplierDebts = reportData['supplierDebts'] as List<Map<String, dynamic>>;
    final statistics = reportData['statistics'] as Map<String, int>;
    final tablesById = reportData['tablesById'] as Map<String, String>;
    final expenseCategoriesById = reportData['expenseCategoriesById'] as Map<String, String>;
    final period = reportData['period'] as String;
    final cashier = reportData['cashier'] as String;
    final start = reportData['start'] as DateTime;
    final end = reportData['end'] as DateTime;
    final generatedAt = reportData['generatedAt'] as DateTime;

    return [
      buildSectionTitle('Executive Summary'),
      _buildReportInformation(
        period: period,
        cashier: cashier,
        start: start,
        end: end,
        generatedAt: generatedAt,
      ),
      pw.SizedBox(height: 16),
      buildSummaryTable(summary: summary, invoiceCount: orders.length),
      pw.SizedBox(height: 22),
      buildSectionTitle('Business Statistics'),
      _buildStatisticsTable(statistics),
      pw.NewPage(),
      buildSectionTitle('Sales Details'),
      buildSalesTable(orders: orders, tablesById: tablesById, cashier: cashier),
      _buildTotalBar(
        label: 'Total Sales',
        value: formatIQD(summary.sales),
        secondaryLabel: 'Number of Invoices',
        secondaryValue: '${orders.length}',
      ),
      pw.NewPage(),
      buildSectionTitle('Expenses'),
      buildExpensesTable(expenses: expenses, categoriesById: expenseCategoriesById),
      _buildTotalBar(label: 'Total Expenses', value: formatIQD(summary.expenses)),
      pw.NewPage(),
      buildSectionTitle('Purchases'),
      buildPurchasesTable(purchases: purchases),
      _buildTotalBar(label: 'Total Purchases', value: formatIQD(summary.purchases)),
      pw.NewPage(),
      buildSectionTitle('Supplier Debts'),
      buildSupplierDebtTable(supplierDebts: supplierDebts),
      _buildTotalBar(label: 'Total Supplier Debt', value: formatIQD(summary.supplierDebt)),
    ];
  }

  pw.Widget buildHeader({
    required String period,
    required String cashier,
    required DateTime start,
    required DateTime end,
    required DateTime generatedAt,
  }) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      _restaurantName,
                      style: pw.TextStyle(
                        color: _ink,
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 0.6,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'BUSINESS REPORT',
                      style: pw.TextStyle(
                        color: _mediumGrey,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  _headerDetail('Business Date', _dateFormatter.format(start)),
                  _headerDetail('Report Period', period),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              pw.Expanded(
                child: _headerDetail('Generated At', _dateTimeFormatter.format(generatedAt)),
              ),
              pw.Expanded(
                child: pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: _headerDetail('Cashier Name', cashier),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Container(height: 0.7, color: _mediumGrey),
        ],
      ),
    );
  }

  pw.Widget buildFooter(pw.Context context) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 7),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _lightGrey, width: 0.6)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Generated by $_applicationName',
            style: const pw.TextStyle(color: _mediumGrey, fontSize: 8),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(color: _mediumGrey, fontSize: 8),
          ),
        ],
      ),
    );
  }

  pw.Widget buildSectionTitle(String title) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 10),
      padding: const pw.EdgeInsets.only(bottom: 5),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _darkGrey, width: 1.1)),
      ),
      child: pw.Text(
        title,
        style: pw.TextStyle(color: _ink, fontSize: 14, fontWeight: pw.FontWeight.bold),
      ),
    );
  }

  pw.Widget buildSummaryTable({required AccountSummary summary, required int invoiceCount}) {
    return _buildTable(
      headers: const ['Financial Summary', 'Amount'],
      rows: [
        ['Total Sales', formatIQD(summary.sales)],
        ['Total Invoices', '$invoiceCount'],
        ['Purchases', formatIQD(summary.purchases)],
        ['Expenses', formatIQD(summary.expenses)],
        ['Gross Profit', formatIQD(summary.grossProfit)],
        ['Net Profit', formatIQD(summary.netProfit)],
        ['Cash Balance', formatIQD(summary.cashBalance)],
        ['Supplier Debt', formatIQD(summary.supplierDebt)],
      ],
      columnWidths: const {0: pw.FlexColumnWidth(1.55), 1: pw.FlexColumnWidth(1)},
      rightAlignedColumns: const {1},
    );
  }

  pw.Widget buildSalesTable({
    required List<Map<String, dynamic>> orders,
    required Map<String, String> tablesById,
    required String cashier,
  }) {
    return _buildTable(
      headers: const ['Invoice', 'Table', 'Cashier', 'Total', 'Payment Method', 'Date'],
      rows: orders.map((order) {
        final tableId = order['table_id']?.toString() ?? '';
        final createdAt = _parseDate(order['created_at']);
        return [
          _shortInvoiceNumber(order['id']),
          tablesById[tableId] ?? '—',
          cashier,
          formatIQD(_asDouble(order['total'])),
          _paymentMethod(order),
          createdAt == null
              ? '—'
              : '${_dateFormatter.format(createdAt)}\n${_timeFormatter.format(createdAt)}',
        ];
      }).toList(),
      columnWidths: const {
        0: pw.FlexColumnWidth(0.85),
        1: pw.FlexColumnWidth(0.62),
        2: pw.FlexColumnWidth(0.9),
        3: pw.FlexColumnWidth(1.05),
        4: pw.FlexColumnWidth(1.15),
        5: pw.FlexColumnWidth(1.08),
      },
      rightAlignedColumns: const {3},
      compact: true,
    );
  }

  pw.Widget buildExpensesTable({
    required List<Map<String, dynamic>> expenses,
    required Map<String, String> categoriesById,
  }) {
    return _buildTable(
      headers: const ['Expense', 'Category', 'Amount', 'Date'],
      rows: expenses.map((expense) {
        final categoryId = expense['category_id']?.toString() ?? '';
        final expenseDate = _parseDate(expense['expense_date']);
        return [
          _displayText(expense['description']),
          categoriesById[categoryId] ?? 'Uncategorised',
          formatIQD(_asDouble(expense['amount'])),
          expenseDate == null ? '—' : _dateFormatter.format(expenseDate),
          //_displayText(expense['notes']),
        ];
      }).toList(),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.5),
        1: pw.FlexColumnWidth(1.1),
        2: pw.FlexColumnWidth(1),
        3: pw.FlexColumnWidth(1),
      },
      rightAlignedColumns: const {2},
      compact: true,
    );
  }

  pw.Widget buildPurchasesTable({required List<Map<String, dynamic>> purchases}) {
    return _buildTable(
      headers: const [
        'Item',
        'Supplier',
        'Category',
        'Quantity',
        'Unit Price',
        'Total',
        'Paid',
        'Date',
      ],
      rows: purchases.map((purchase) {
        final purchaseDate = _parseDate(purchase['purchase_date']);
        return [
          _displayText(purchase['item_name']),
          _displayText(purchase['supplier_name']),
          _displayText(purchase['category']),
          _formatQuantity(_asDouble(purchase['quantity']), purchase['unit']?.toString()),
          formatIQD(_asDouble(purchase['unit_price'])),
          formatIQD(_asDouble(purchase['total_price'])),
          purchase['paid'] == true ? 'Yes' : 'No',
          purchaseDate == null ? '—' : _dateFormatter.format(purchaseDate),
        ];
      }).toList(),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.2),
        1: pw.FlexColumnWidth(1.1),
        2: pw.FlexColumnWidth(0.9),
        3: pw.FlexColumnWidth(0.75),
        4: pw.FlexColumnWidth(1),
        5: pw.FlexColumnWidth(1),
        6: pw.FlexColumnWidth(0.58),
        7: pw.FlexColumnWidth(0.95),
      },
      rightAlignedColumns: const {4, 5},
      compact: true,
    );
  }

  pw.Widget buildSupplierDebtTable({required List<Map<String, dynamic>> supplierDebts}) {
    return _buildTable(
      headers: const ['Supplier', 'Outstanding Amount', 'Last Purchase Date'],
      rows: supplierDebts.map((debt) {
        final lastPurchaseDate = debt['lastPurchaseDate'] as DateTime?;
        return [
          debt['supplier'] as String,
          formatIQD(debt['amount'] as double),
          lastPurchaseDate == null ? '—' : _dateFormatter.format(lastPurchaseDate),
        ];
      }).toList(),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.4),
        1: pw.FlexColumnWidth(1),
        2: pw.FlexColumnWidth(1),
      },
      rightAlignedColumns: const {1},
    );
  }

  pw.Widget _buildReportInformation({
    required String period,
    required String cashier,
    required DateTime start,
    required DateTime end,
    required DateTime generatedAt,
  }) {
    final entries = [
      ['Restaurant Name', _restaurantName],
      ['Report Title', 'Business Report'],
      ['Business Date', _dateFormatter.format(start)],
      [
        'Report Period',
        '$period (${_dateFormatter.format(start)} – ${_dateFormatter.format(end.subtract(const Duration(days: 1)))})',
      ],
      ['Generated At', _dateTimeFormatter.format(generatedAt)],
      ['Cashier', cashier],
    ];
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: _rowGrey,
        border: pw.Border.all(color: _lightGrey, width: 0.6),
      ),
      child: pw.Wrap(
        spacing: 18,
        runSpacing: 8,
        children: entries
            .map(
              (entry) => pw.SizedBox(
                width: 163,
                child: pw.RichText(
                  text: pw.TextSpan(
                    children: [
                      pw.TextSpan(
                        text: '${entry[0]}: ',
                        style: pw.TextStyle(
                          color: _darkGrey,
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.TextSpan(
                        text: entry[1],
                        style: const pw.TextStyle(color: _ink, fontSize: 8.5),
                      ),
                    ],
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  pw.Widget _buildStatisticsTable(Map<String, int> statistics) {
    return _buildTable(
      headers: const ['Statistic', 'Quantity'],
      rows: [
        ['Food Items Sold', '${statistics['food'] ?? 0}'],
        ['Drink Items Sold', '${statistics['drink'] ?? 0}'],
        ['Hookah Items Sold', '${statistics['hookah'] ?? 0}'],
      ],
      columnWidths: const {0: pw.FlexColumnWidth(1.55), 1: pw.FlexColumnWidth(1)},
      rightAlignedColumns: const {1},
    );
  }

  pw.Widget _buildTable({
    required List<String> headers,
    required List<List<String>> rows,
    required Map<int, pw.TableColumnWidth> columnWidths,
    Set<int> rightAlignedColumns = const {},
    bool compact = false,
  }) {
    final double cellFontSize = compact ? 7.3 : 9;
    final double padding = compact ? 4.2 : 6.2;
    if (rows.isEmpty) {
      return pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(16),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _lightGrey, width: 0.6)),
        child: pw.Text(
          'No records for the selected period.',
          style: const pw.TextStyle(color: _mediumGrey, fontSize: 9),
          textAlign: pw.TextAlign.center,
        ),
      );
    }

    return pw.Table.fromTextArray(
      headers: headers,
      data: rows,
      columnWidths: columnWidths,
      border: pw.TableBorder.all(color: _lightGrey, width: 0.55),
      headerDecoration: const pw.BoxDecoration(color: _lightGrey),
      oddRowDecoration: const pw.BoxDecoration(color: _rowGrey),
      headerStyle: pw.TextStyle(
        color: _ink,
        fontSize: cellFontSize,
        fontWeight: pw.FontWeight.bold,
      ),
      cellStyle: pw.TextStyle(color: _ink, fontSize: cellFontSize),
      headerAlignment: pw.Alignment.centerLeft,
      cellAlignment: pw.Alignment.centerLeft,
      cellPadding: pw.EdgeInsets.all(padding),
      headerCount: 1,
      cellAlignments: {for (final index in rightAlignedColumns) index: pw.Alignment.centerRight},
    );
  }

  pw.Widget _buildTotalBar({
    required String label,
    required String value,
    String? secondaryLabel,
    String? secondaryValue,
  }) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: const pw.BoxDecoration(color: _lightGrey),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: _totalValue(label: label, value: value, alignment: pw.Alignment.centerLeft),
          ),
          if (secondaryLabel != null && secondaryValue != null)
            pw.Expanded(
              child: _totalValue(
                label: secondaryLabel,
                value: secondaryValue,
                alignment: pw.Alignment.centerRight,
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _totalValue({
    required String label,
    required String value,
    required pw.Alignment alignment,
  }) {
    return pw.Align(
      alignment: alignment,
      child: pw.RichText(
        text: pw.TextSpan(
          children: [
            pw.TextSpan(
              text: '$label: ',
              style: pw.TextStyle(color: _darkGrey, fontSize: 9, fontWeight: pw.FontWeight.bold),
            ),
            pw.TextSpan(
              text: value,
              style: pw.TextStyle(color: _ink, fontSize: 10, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  pw.Widget _headerDetail(String label, String value) {
    return pw.RichText(
      text: pw.TextSpan(
        children: [
          pw.TextSpan(
            text: '$label: ',
            style: const pw.TextStyle(color: _mediumGrey, fontSize: 7.5),
          ),
          pw.TextSpan(
            text: value,
            style: pw.TextStyle(color: _darkGrey, fontSize: 7.5, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Map<String, int> _loadBusinessStatistics(List<Map<String, dynamic>> orderItems) {

    final statistics = <String, int>{'food': 0, 'drink': 0, 'hookah': 0};

    for (final item in orderItems) {
      final categoryName = item['category_name']?.toString() ?? '';
      final quantity = _asDouble(item['quantity']).round();
      final category = _statisticCategory(categoryName);

      if (category != null) {
        statistics[category] = (statistics[category] ?? 0) + quantity;
      }
    }

    return statistics;
  }

  List<Map<String, dynamic>> _buildSupplierDebts(List<Map<String, dynamic>> purchases) {
    final debtsBySupplier = <String, Map<String, dynamic>>{};
    for (final purchase in purchases.where((purchase) => purchase['paid'] != true)) {
      final supplier = _displayText(purchase['supplier_name']);
      final date = _parseDate(purchase['purchase_date']);
      final amount = _asDouble(purchase['total_price']);

      final debt = debtsBySupplier.putIfAbsent(
        supplier,
        () => <String, dynamic>{'supplier': supplier, 'amount': 0.0, 'lastPurchaseDate': date},
      );

      debt['amount'] = (debt['amount'] as double) + amount;

      final currentLastDate = debt['lastPurchaseDate'] as DateTime?;
      if (date != null && (currentLastDate == null || date.isAfter(currentLastDate))) {
        debt['lastPurchaseDate'] = date;
      }
    }

    final debts = debtsBySupplier.values.toList();
    debts.sort(
      (first, second) => (second['amount'] as double).compareTo(first['amount'] as double),
    );

    return debts;
  }

  static double _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }

  static DateTime? _parseDate(dynamic value) {
    if (value is! String || value.isEmpty) {
      return null;
    }
    return DateTime.tryParse(value)?.toLocal();
  }

  static String _displayText(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? '—' : text;
  }

  static String _shortInvoiceNumber(dynamic id) {
    final value = id?.toString() ?? '';
    if (value.isEmpty) {
      return '—';
    }
    return value.length > 8 ? '#${value.substring(0, 8).toUpperCase()}' : '#$value';
  }

  static String _formatQuantity(double quantity, String? unit) {
    final formattedQuantity = quantity == quantity.roundToDouble()
        ? quantity.toInt().toString()
        : quantity.toStringAsFixed(2);
    final normalizedUnit = unit?.trim() ?? '';
    return normalizedUnit.isEmpty ? formattedQuantity : '$formattedQuantity $normalizedUnit';
  }

  static String _paymentMethod(Map<String, dynamic> order) {
    final paymentStatus = order['payment_status']?.toString().trim();
    if (paymentStatus == null || paymentStatus.isEmpty) {
      return 'Cash';
    }

    switch (paymentStatus.toLowerCase()) {
      case 'paid':
        return 'Cash';
      case 'unpaid':
        return 'Unpaid';
      default:
        return paymentStatus;
    }
  }

  static String? _statisticCategory(String categoryName) {
    final category = categoryName.toLowerCase();
    if (category.contains('hookah') ||
        category.contains('shisha') ||
        category.contains('أركيلة') ||
        category.contains('شيشة') ||
        category.contains('هوكا')) {
      return 'hookah';
    }

    if (category.contains('drink') ||
        category.contains('beverage') ||
        category.contains('juice') ||
        category.contains('coffee') ||
        category.contains('tea') ||
        category.contains('مشروب') ||
        category.contains('عصير') ||
        category.contains('قهوة') ||
        category.contains('شاي')) {
      return 'drink';
    }

    if (category.contains('food') ||
        category.contains('meal') ||
        category.contains('dish') ||
        category.contains('burger') ||
        category.contains('pizza') ||
        category.contains('grill') ||
        category.contains('food') ||
        category.contains('طعام') ||
        category.contains('وجبة') ||
        category.contains('اكل')) {
      return 'food';
    }

    return null;
  }
}
