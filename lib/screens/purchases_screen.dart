import 'package:flutter/material.dart';

import '../models/purchase.dart';
import '../services/local_purchase_service.dart';

const categories = [
  "لحم",
  "لحم الدجاج",
  "أرز",
  "خضروات",
  "مشروبات",
  "فحم",
  "هوكاه",
  "منظفات",
  "آخر",
];

const units = ["كيلوغرام", "غرام", "قطعة", "زجاجة", "صندوق", "حزمة"];

class PurchasesScreen extends StatefulWidget {
  final Purchase? purchase;

  const PurchasesScreen({super.key, this.purchase});

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  final _formKey = GlobalKey<FormState>();

  final supplierController = TextEditingController();
  final itemController = TextEditingController();
  final quantityController = TextEditingController();
  final unitPriceController = TextEditingController();
  final notesController = TextEditingController();


  String? selectedCategory;
  String? selectedUnit;

  bool paid = true;

  double totalPrice = 0;

  bool get isEdit => widget.purchase != null;

  @override
  void initState() {
    super.initState();

    if (isEdit) {
      final purchase = widget.purchase!;

      supplierController.text = purchase.supplierName ?? "";
      itemController.text = purchase.itemName;
      quantityController.text = purchase.quantity.toString();
      unitPriceController.text = purchase.unitPrice.toString();
      notesController.text = purchase.notes ?? "";

      selectedCategory = purchase.category;
      selectedUnit = purchase.unit;
      paid = purchase.paid;
      totalPrice = purchase.totalPrice;
    }
  }

  Future<void> savePurchase() async {
    if (!_formKey.currentState!.validate()) return;

    final purchase = Purchase(
      id: isEdit ? widget.purchase!.id : null,
      supplierId: null,
      supplierName: supplierController.text.trim(),
      itemName: itemController.text.trim(),
      category: selectedCategory,
      quantity: double.tryParse(quantityController.text) ?? 0,
      unit: selectedUnit,
      unitPrice: double.tryParse(unitPriceController.text) ?? 0,
      totalPrice: totalPrice,
      paid: paid,
      purchaseDate: isEdit ? widget.purchase!.purchaseDate : DateTime.now(),
      notes: notesController.text.trim(),
    );

    if (isEdit) {
      await LocalPurchaseService.updatePurchase(purchase);
    } else {
      await LocalPurchaseService.addPurchase(purchase);
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(isEdit ? "تم تحديث عملية الشراء بنجاح" : "تم حفظ عملية الشراء بنجاح")),
    );

    Navigator.pop(context, true);
  }

  void calculateTotal() {
    final qty = double.tryParse(quantityController.text) ?? 0;
    final price = double.tryParse(unitPriceController.text) ?? 0;

    setState(() {
      totalPrice = qty * price;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? "تعديل عملية الشراء" : "إضافة عملية شراء")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: supplierController,
                decoration: const InputDecoration(
                  labelText: "المورد",
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 15),

              TextFormField(
                controller: itemController,
                decoration: const InputDecoration(
                  labelText: "اسم البند",
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return "أدخل اسم العنصر";
                  }
                  return null;
                },
              ),

              const SizedBox(height: 15),

              DropdownButtonFormField<String>(
                initialValue: selectedCategory,
                decoration: const InputDecoration(
                  labelText: "Category",
                  border: OutlineInputBorder(),
                ),
                items: categories.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (value) {
                  setState(() {
                    selectedCategory = value;
                  });
                },
              ),

              const SizedBox(height: 15),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: quantityController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: "الكمية",
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => calculateTotal(),
                    ),
                  ),

                  const SizedBox(width: 10),

                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: selectedUnit,
                      decoration: const InputDecoration(
                        labelText: "الوحدة",
                        border: OutlineInputBorder(),
                      ),
                      items: units.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                      onChanged: (value) {
                        setState(() {
                          selectedUnit = value;
                        });
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 15),

              TextFormField(
                controller: unitPriceController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: "سعر الوحدة",
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => calculateTotal(),
              ),

              const SizedBox(height: 20),

              Card(
                elevation: 3,
                child: ListTile(
                  title: const Text("السعر الإجمالي"),
                  trailing: Text(
                    "${totalPrice.toStringAsFixed(0)} IQD",
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              CheckboxListTile(
                value: paid,
                title: const Text("مدفوع"),
                onChanged: (value) {
                  setState(() {
                    paid = value ?? false;
                  });
                },
              ),

              const SizedBox(height: 10),

              TextFormField(
                controller: notesController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: "ملاحظات",
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 30),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: savePurchase,
                  icon: Icon(isEdit ? Icons.save : Icons.add),
                  label: Text(isEdit ? "تحديث عملية الشراء" : "حفظ عملية الشراء"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    supplierController.dispose();
    itemController.dispose();
    quantityController.dispose();
    unitPriceController.dispose();
    notesController.dispose();
    super.dispose();
  }
}
