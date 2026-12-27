import 'ticket_item.dart';

enum TicketType { cashier, kitchen, hookah, report }

class TicketData {
  final TicketType type;
  final String restaurantName;
  final String? cashier;
  final String? date;
  final List<TicketItem> items;
  final double total;
  final String? tableNumber;
  final String? orderNumber;
  final double subtotal;
  final double discount;
  final double discountPercent;

  const TicketData({
    required this.type,
    required this.restaurantName,
    this.cashier,
    this.date,
    this.tableNumber,
    this.orderNumber,
    required this.items,
    required this.total,
    this.subtotal = 0,
    this.discount = 0,
    this.discountPercent = 0,
  });
}
