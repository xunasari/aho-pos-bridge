import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/current_user.dart';
import '../models/user_role.dart';
import '../services/local_menu_service.dart';
import '../services/local_order_service.dart';
import '../widgets/price_selector.dart';

class MenuScreen extends StatefulWidget {
  final int tableNumber;
  final bool addToExistingOrder;

  const MenuScreen({super.key, required this.tableNumber, this.addToExistingOrder = false});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  String selectedCategory = "طعام";
  String selectedPriceType = 'normal';
  List<Map<String, dynamic>> categories = [];
  List<Map<String, dynamic>> menuItems = [];
  String searchText = "";
  String? menuLoadError;
  bool get canSeePrices =>
      CurrentUser.role == UserRole.manager || CurrentUser.role == UserRole.cashier;

  String formatIQD(num amount) {
    return "${NumberFormat('#,###', 'en_US').format(amount)} IQD";
  }

  static const _priceTypeLabels = {
    'normal': 'عادي',
    'special': 'مخصوص',
    'vip': 'VIP',
  };

  String get selectedPriceKey => 'price_$selectedPriceType';

  String get selectedCountKey => '${selectedPriceType}_count';

  double selectedPriceFor(Map<String, dynamic> item) {
    return (item[selectedPriceKey] as num?)?.toDouble() ?? 0;
  }

  int selectedCountFor(Map<String, dynamic> item) {
    return (item[selectedCountKey] as num?)?.toInt() ?? 0;
  }

  Future<void> loadMenu() async {
    try {
      final data = await LocalMenuService.loadMenu();

      if (!mounted) return;

      setState(() {
        categories = data.categories;
        menuItems = data.menuItems.map((item) {
          return {...item, 'normal_count': 0, 'special_count': 0, 'vip_count': 0};
        }).toList();
        menuLoadError = null;

        if (categories.isNotEmpty) {
          selectedCategory = categories.first['name'].toString();
        }
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        menuLoadError = 'Unable to load the local menu: $error';
      });
    }
  }

  Future<void> saveOrderToLocalApi(List<Map<String, dynamic>> selectedItems) {
    return LocalOrderService.saveOrder(
      tableNumber: widget.tableNumber,
      addToExistingOrder: widget.addToExistingOrder,
      selectedItems: selectedItems,
    );
  }

  @override
  void initState() {
    super.initState();
    loadMenu();
  }

  ButtonStyle categoryStyle(bool selected) {
    return ElevatedButton.styleFrom(
      elevation: selected ? 4 : 0,
      backgroundColor: selected ? Colors.orange : Colors.grey.shade200,
      foregroundColor: selected ? Colors.white : Colors.black,
      minimumSize: const Size(100, 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
    );
  }

  @override
  Widget build(BuildContext context) {
    double total = 0;

    for (var item in menuItems) {
      total += ((item['price_normal'] ?? 0) as num) * ((item['normal_count'] ?? 0) as int);

      total += ((item['price_special'] ?? 0) as num) * ((item['special_count'] ?? 0) as int);

      total += ((item['price_vip'] ?? 0) as num) * ((item['vip_count'] ?? 0) as int);
    }

    final filteredItems = menuItems.where((food) {
      final category = categories.firstWhere(
        (c) => c['id'] == food['category_id'],
        orElse: () => {},
      );

      final matchesCategory = category.isNotEmpty && category['name'] == selectedCategory;

      final matchesSearch =
          searchText.isEmpty ||
          food['name'].toString().toLowerCase().contains(searchText.toLowerCase());

      return matchesCategory && matchesSearch;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        centerTitle: true,
        title: Text(
          "Table ${widget.tableNumber}",
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.orange.shade100),
              ),
              child: Row(
                children: _priceTypeLabels.entries.map((entry) {
                  final isSelected = selectedPriceType == entry.key;

                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOut,
                          decoration: BoxDecoration(
                            color: isSelected ? Colors.orange : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              setState(() {
                                selectedPriceType = entry.key;
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                entry.value,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: isSelected ? Colors.white : Colors.orange.shade900,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (menuLoadError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                menuLoadError!,
                style: const TextStyle(color: Colors.red),
                textAlign: TextAlign.center,
              ),
            ),
          if (menuLoadError != null) const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              height: 50,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final category = categories[index];

                  return ElevatedButton(
                    style: categoryStyle(selectedCategory == category['name']),
                    onPressed: () {
                      setState(() {
                        selectedCategory = category['name'].toString();
                      });
                    },
                    child: Text(category['name'].toString()),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              onChanged: (value) {
                setState(() {
                  searchText = value;
                });
              },
              decoration: InputDecoration(
                hintText: "ابحث عن صنف...",
                prefixIcon: const Icon(Icons.search),
                suffixIcon: searchText.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          setState(() {
                            searchText = "";
                          });
                        },
                      )
                    : null,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),

          const SizedBox(height: 12),

          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isDesktop = constraints.maxWidth >= 950;
                final isTablet = constraints.maxWidth >= 650;

                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                  itemCount: filteredItems.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: isDesktop ? 3 : (isTablet ? 2 : 1),
                    mainAxisExtent: 128,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemBuilder: (context, index) {
                final item = filteredItems[index];

                return Card(
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(12),
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 65,
                        height: 65,
                        decoration: BoxDecoration(
                          color: Colors.orange.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: LocalMenuService.resolveImageUrl(item['image_url']) != null
                            ? Image.network(
                                LocalMenuService.resolveImageUrl(item['image_url'])!,
                                width: 65,
                                height: 65,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  return const Icon(Icons.fastfood, color: Colors.orange, size: 34);
                                },
                              )
                            : const Icon(Icons.fastfood, color: Colors.orange, size: 34),
                      ),
                    ),
                    title: Text(
                      item['name'].toString(),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),

                        PriceSelector(
                          title: _priceTypeLabels[selectedPriceType]!,
                          price: selectedPriceFor(item),
                          showPrice: canSeePrices,
                          count: selectedCountFor(item),
                          onAdd: () {
                            setState(() {
                              item[selectedCountKey] = selectedCountFor(item) + 1;
                            });
                          },
                          onRemove: () {
                            setState(() {
                              if (selectedCountFor(item) > 0) {
                                item[selectedCountKey] = selectedCountFor(item) - 1;
                              }
                            });
                          },
                        ),
                      ],
                    ), // Column
                  ), //
                );
              },
                );
              },
            ),
          ),

          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
            ),
            child: Column(
              children: [
                if (canSeePrices)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.orange,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          "المجموع",
                          style: TextStyle(color: Colors.white70, letterSpacing: 2),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          formatIQD(total),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    icon: Icon(widget.addToExistingOrder ? Icons.add_shopping_cart : Icons.save),
                    label: Text(widget.addToExistingOrder ? "إضافة عناصر" : "حفظ الطلب"),
                    onPressed: () async {
                      List<Map<String, dynamic>> selectedItems = [];

                      for (var food in menuItems) {
                        if ((food['normal_count'] ?? 0) > 0 ||
                            (food['special_count'] ?? 0) > 0 ||
                            (food['vip_count'] ?? 0) > 0) {
                          selectedItems.add({
                            "id": food['id'],
                            "name": food['name'],

                            "price_normal": food['price_normal'],
                            "price_special": food['price_special'],
                            "price_vip": food['price_vip'],

                            "normal_count": food['normal_count'],
                            "special_count": food['special_count'],
                            "vip_count": food['vip_count'],
                          });
                        }
                      }

                      await saveOrderToLocalApi(selectedItems);

                      for (var food in menuItems) {
                        food['normal_count'] = 0;
                        food['special_count'] = 0;
                        food['vip_count'] = 0;
                      }

                      if (!context.mounted) return;

                      Navigator.pop(context, true);
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
