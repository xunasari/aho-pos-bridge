import 'package:flutter/material.dart';

import '../dialogs/add_edit_printer_dialog.dart';
import '../models/printer_config_model.dart';
import '../services/local_printer_service.dart';
import '../services/printer_service.dart';

class PrinterSettingsScreen extends StatefulWidget {
  const PrinterSettingsScreen({super.key});

  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  static const _responsibilityLabels = {
    'FOOD': 'طعام',
    'DRINK': 'مشروبات',
    'HOOKAH': 'أركيلة',
    'RECEIPT': 'فاتورة',
    'REPORT': 'تقرير',
  };

  List<PrinterConfigModel> _printers = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPrinters();
  }

  Future<void> _loadPrinters() async {
    try {
      final printers = await LocalPrinterService.loadPrinters();
      if (!mounted) return;
      setState(() {
        _printers = printers;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل إعدادات الطابعات: $error';
      });
    }
  }

  Future<void> _openEditor([PrinterConfigModel? printer]) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => AddEditPrinterDialog(printer: printer),
    );
    if (changed == true) await _loadPrinters();
  }

  Future<void> _toggleActive(PrinterConfigModel printer) async {
    try {
      await LocalPrinterService.updatePrinter(
        id: printer.id,
        name: printer.name,
        ipAddress: printer.ipAddress,
        port: printer.port,
        isActive: !printer.isActive,
        responsibilities: printer.responsibilities,
      );
      await _loadPrinters();
    } catch (error) {
      _showMessage('تعذر تحديث حالة الطابعة: $error');
    }
  }

  Future<void> _deletePrinter(PrinterConfigModel printer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الطابعة'),
        content: Text('هل تريد حذف ${printer.name}؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await LocalPrinterService.deletePrinter(printer.id);
      await _loadPrinters();
      _showMessage('تم حذف ${printer.name}.');
    } catch (error) {
      _showMessage('تعذر حذف الطابعة: $error');
    }
  }

  Future<void> _testPrinter(PrinterConfigModel printer) async {
    try {
      await PrinterService.testPrintForPrinter(
        ipAddress: printer.ipAddress,
        port: printer.port,
        printerName: printer.name,
      );
      _showMessage('تم اختبار الطابعة ${printer.name} بنجاح.');
    } catch (error) {
      _showMessage('تعذر الاتصال بالطابعة ${printer.name}: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات الطابعات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _loadPrinters, child: const Text('إعادة المحاولة')),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadPrinters,
              child: _printers.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 180),
                        Center(child: Text('لا توجد طابعات مضافة.')),
                      ],
                    )
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        12,
                        12,
                        96 + MediaQuery.paddingOf(context).bottom,
                      ),
                      itemCount: _printers.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) => _printerCard(_printers[index]),
                    ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add),
        label: const Text('إضافة طابعة'),
      ),
    );
  }

  Widget _printerCard(PrinterConfigModel printer) {
    final statusColor = printer.isActive ? Colors.green : Colors.grey;
    return Opacity(
      opacity: printer.isActive ? 1 : .68,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.print, color: statusColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(printer.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  Chip(
                    label: Text(printer.isActive ? 'مفعّلة' : 'غير مفعّلة'),
                    backgroundColor: statusColor.withValues(alpha: .14),
                    side: BorderSide(color: statusColor.withValues(alpha: .45)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('IP: ${printer.ipAddress}'),
              Text('TCP Port: ${printer.port}'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: printer.responsibilities
                    .map(
                      (responsibility) => Chip(
                        label: Text(_responsibilityLabels[responsibility] ?? responsibility),
                        labelStyle: TextStyle(
                          color: Colors.orange.shade900,
                          fontWeight: FontWeight.w700,
                        ),
                        backgroundColor: Colors.orange.shade50,
                        side: BorderSide(color: Colors.orange.shade400),
                      ),
                    )
                    .toList(growable: false),
              ),
              const Divider(height: 28),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _openEditor(printer),
                    icon: const Icon(Icons.edit),
                    label: const Text('تعديل'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _testPrinter(printer),
                    icon: const Icon(Icons.print),
                    label: const Text('اختبار'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _toggleActive(printer),
                    icon: Icon(printer.isActive ? Icons.pause_circle_outline : Icons.play_circle_outline),
                    label: Text(printer.isActive ? 'تعطيل' : 'تفعيل'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _deletePrinter(printer),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    label: const Text('حذف', style: TextStyle(color: Colors.red)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
