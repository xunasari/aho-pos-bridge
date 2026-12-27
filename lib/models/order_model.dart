class OrderModel {
  final int tableNumber;

  List<Map<String, dynamic>> items;

  double total;

  /// درصد تخفیف
  double discountPercent;

  OrderModel({
    required this.tableNumber,
    required this.items,
    required this.total,
    this.discountPercent = 0,
  });

  double get discountAmount => total * (discountPercent / 100);

  double get finalTotal => total - discountAmount;
}
