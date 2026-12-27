class Purchase {
  final String? id;
  final String? supplierId;
  final String? supplierName;
  final String itemName;
  final String? category;
  final double quantity;
  final String? unit;
  final double unitPrice;
  final double totalPrice;
  final bool paid;
  final DateTime purchaseDate;
  final String? notes;

  const Purchase({
    this.id,
    this.supplierId,
    this.supplierName,
    required this.itemName,
    this.category,
    required this.quantity,
    this.unit,
    required this.unitPrice,
    required this.totalPrice,
    required this.paid,
    required this.purchaseDate,
    this.notes,
  });

  factory Purchase.fromMap(Map<String, dynamic> map) {
    return Purchase(
      id: map['id'],
      supplierId: map['supplier_id'],
      supplierName: map['supplier_name'],
      itemName: map['item_name'],
      category: map['category'],
      quantity: _readDouble(map['quantity']),
      unit: map['unit'],
      unitPrice: _readDouble(map['unit_price']),
      totalPrice: _readDouble(map['total_price']),
      paid: map['paid'] ?? false,
      purchaseDate: DateTime.parse(map['purchase_date']),
      notes: map['notes'],
    );
  }

  static double _readDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }

  Map<String, dynamic> toMap() {
    return {
      'supplier_id': supplierId,
      'supplier_name': supplierName,
      'item_name': itemName,
      'category': category,
      'quantity': quantity,
      'unit': unit,
      'unit_price': unitPrice,
      'total_price': totalPrice,
      'paid': paid,
      'purchase_date': purchaseDate.toIso8601String(),
      'notes': notes,
    };
  }
}
