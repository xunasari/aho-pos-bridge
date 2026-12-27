import '../models/order_model.dart';

class OrderStorage {

  static final Map<int, OrderModel> orders = {};

  static final List<OrderModel> completedOrders = [];

  static void saveOrder(OrderModel order) {
    orders[order.tableNumber] = order;
  }

  static OrderModel? getOrder(int tableNumber) {
    return orders[tableNumber];
  }

  static List<OrderModel> getAllOrders() {
    return orders.values.toList();
  }

  static void addItemsToOrder(
  int tableNumber,
  List<Map<String, dynamic>> newItems,
) {
  final order = orders[tableNumber];

  if (order == null) return;

  for (var newItem in newItems) {
    bool found = false;

    for (var oldItem in order.items) {
      if (oldItem["name"] == newItem["name"]) {
        oldItem["count"] += newItem["count"];
        found = true;
        break;
      }
    }

    if (!found) {
      order.items.add(newItem);
    }
  }

  double total = 0;

  for (var item in order.items) {
    total += item["price"] * item["count"];
  }

  order.total = total;
}

  static void closeOrder(int tableNumber) {

    final order = orders[tableNumber];

    if (order != null) {
      completedOrders.add(order);
      orders.remove(tableNumber);
    }
  }

  static List<OrderModel> getCompletedOrders() {
    return completedOrders;
  }
}
