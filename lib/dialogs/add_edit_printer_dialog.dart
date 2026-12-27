import 'package:flutter/material.dart';

import '../models/printer_config_model.dart';
import '../services/local_printer_service.dart';

class AddEditPrinterDialog extends StatefulWidget {
  const AddEditPrinterDialog({super.key, this.printer});

  final PrinterConfigModel? printer;

  @override
  State<AddEditPrinterDialog> createState() => _AddEditPrinterDialogState();
}

class _AddEditPrinterDialogState extends State<AddEditPrinterDialog> {
  static const _responsibilityLabels = {
    'FOOD': 'طعام',
    'DRINK': 'مشروبات',
    'HOOKAH': 'أركيلة',
    'RECEIPT': 'فاتورة',
    'REPORT': 'تقرير',
  };

  late final TextEditingController _nameController;
  late final TextEditingController _ipController;
  late final TextEditingController _portController;
  late bool _isActive;
  late Set<String> _responsibilities;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.printer != null;

  @override
  void initState() {
    super.initState();
    final printer = widget.printer;
    _nameController = TextEditingController(text: printer?.name ?? '');
    _ipController = TextEditingController(text: printer?.ipAddress ?? '');
    _portController = TextEditingController(text: (printer?.port ?? 9100).toString());
    _isActive = printer?.isActive ?? true;
    _responsibilities = {...?printer?.responsibilities};
  }

  String? _validate() {
    if (_nameController.text.trim().isEmpty) return 'يرجى إدخال اسم الطابعة.';
    if (!_isValidIpv4(_ipController.text.trim())) return 'يرجى إدخال عنوان IPv4 صحيح.';
    final port = int.tryParse(_portController.text.trim());
    if (port == null || port < 1 || port > 65535) return 'المنفذ يجب أن يكون بين 1 و65535.';
    if (_responsibilities.isEmpty) return 'يرجى اختيار مسؤولية واحدة على الأقل.';
    return null;
  }

  bool _isValidIpv4(String value) {
    final parts = value.split('.');
    return parts.length == 4 && parts.every((part) {
      final number = int.tryParse(part);
      return number != null && number >= 0 && number <= 255 && part == number.toString();
    });
  }

  Future<void> _save() async {
    final validationError = _validate();
    if (validationError != null) {
      setState(() => _error = validationError);
      return;
    }

    setState(() {
      _error = null;
      _saving = true;
    });

    try {
      final responsibilities = _responsibilities.toList()..sort();
      if (_isEditing) {
        await LocalPrinterService.updatePrinter(
          id: widget.printer!.id,
          name: _nameController.text.trim(),
          ipAddress: _ipController.text.trim(),
          port: int.parse(_portController.text.trim()),
          isActive: _isActive,
          responsibilities: responsibilities,
        );
      } else {
        await LocalPrinterService.addPrinter(
          name: _nameController.text.trim(),
          ipAddress: _ipController.text.trim(),
          port: int.parse(_portController.text.trim()),
          isActive: _isActive,
          responsibilities: responsibilities,
        );
      }

      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذر حفظ إعدادات الطابعة: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'تعديل الطابعة' : 'إضافة طابعة'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'اسم الطابعة'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ipController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'عنوان IP'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _portController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'TCP Port'),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isActive,
                onChanged: _saving ? null : (value) => setState(() => _isActive = value),
                title: const Text('الطابعة مفعّلة'),
              ),
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('المسؤوليات', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 6),
              ..._responsibilityLabels.entries.map(
                (entry) => CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _responsibilities.contains(entry.key),
                  title: Text(entry.value),
                  onChanged: _saving
                      ? null
                      : (selected) {
                          setState(() {
                            if (selected == true) {
                              _responsibilities.add(entry.key);
                            } else {
                              _responsibilities.remove(entry.key);
                            }
                          });
                        },
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('حفظ'),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ipController.dispose();
    _portController.dispose();
    super.dispose();
  }
}
