class TicketItem {
  final String name;
  final int qty;
  final double price;

  const TicketItem({required this.name, required this.qty, required this.price});

  double get total => qty * price;
}
