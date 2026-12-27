import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/local_restaurant_settings_service.dart';
import 'tables_screen.dart';
import 'accounts_screen.dart';
import 'admin_screen.dart';
import 'settings_screen.dart';
import '../widgets/app_drawer.dart';
import '../models/current_user.dart';
import '../models/user_role.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int selectedIndex = 0;
  String? logoUrl;

  final ImagePicker picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    loadLogo();
  }

  Future<void> loadLogo() async {
    final logoPath = await LocalRestaurantSettingsService.loadLogoPath();

    setState(() {
      logoUrl = logoPath == null ? null : LocalRestaurantSettingsService.resolveLogoUrl(logoPath);
    });
  }

  List<Widget> get pages {
    switch (CurrentUser.role) {
      case UserRole.manager:
        return [
          TablesScreen(),
          const AccountsScreen(),
          const AdminScreen(),
          const SettingsScreen(),
        ];

      case UserRole.cashier:
        return [TablesScreen(), const AccountsScreen()];

      case UserRole.waiter:
        return [TablesScreen(), const SizedBox()];
    }
  }

  Future<void> pickLogo() async {
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);

    if (image == null) return;

    final logoPath = await LocalRestaurantSettingsService.uploadLogo(image.path);
    final updatedLogoPath = await LocalRestaurantSettingsService.updateLogoPath(logoPath);

    setState(() {
      logoUrl = LocalRestaurantSettingsService.resolveLogoUrl(updatedLogoPath);
    });
  }

  List<BottomNavigationBarItem> get navigationItems {
    if (CurrentUser.role == UserRole.manager) {
      return const [
        BottomNavigationBarItem(icon: Icon(Icons.table_bar), label: 'طاوله'),
        BottomNavigationBarItem(icon: Icon(Icons.receipt_long), label: 'الحسابات'),
        BottomNavigationBarItem(icon: Icon(Icons.admin_panel_settings), label: 'مسؤول'),
        BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'إعدادات'),
      ];
    }
    if (CurrentUser.role == UserRole.cashier) {
      return const [
        BottomNavigationBarItem(icon: Icon(Icons.table_bar), label: 'الطاولات'),
        BottomNavigationBarItem(icon: Icon(Icons.receipt_long), label: 'الحسابات'),
      ];
    }
    return const [
      BottomNavigationBarItem(icon: Icon(Icons.table_bar), label: 'الطاولات'),
      BottomNavigationBarItem(icon: Icon(Icons.lock), label: ''),
    ];
  }

  void selectPage(int index) {
    if (index < pages.length) {
      setState(() => selectedIndex = index);
    }
  }

  Widget _desktopNavigation() {
    final items = navigationItems;
    return Container(
      width: 240,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 24, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text('AHO REST', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.1)),
          ),
          const SizedBox(height: 18),
          ...List.generate(items.length, (index) {
            final selected = selectedIndex == index;
            final item = items[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: selected ? Colors.orange.shade50 : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => selectPage(index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    child: Row(
                      children: [
                        IconTheme(
                          data: IconThemeData(color: selected ? Colors.orange.shade800 : Colors.grey.shade700),
                          child: item.icon,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item.label ?? '',
                            style: TextStyle(color: selected ? Colors.orange.shade900 : Colors.grey.shade800, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
          const Spacer(),
          Divider(color: Colors.grey.shade200),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text('Restaurant workspace', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _desktopHeader(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(28, 22, 28, 12),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .04), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: pickLogo,
            child: CircleAvatar(
              radius: 34,
              backgroundColor: Colors.grey.shade200,
              backgroundImage: logoUrl != null ? NetworkImage(logoUrl!) : null,
              child: logoUrl == null ? const Icon(Icons.restaurant, size: 34) : null,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('المطعم برج عنكاوه', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                SizedBox(height: 3),
                Text('info@burjankawa.com', style: TextStyle(color: Colors.grey)),
                SizedBox(height: 2),
                Text('Welcome', style: TextStyle(color: Colors.grey)),
              ],
            ),
          ),
          Builder(
            builder: (context) => IconButton(
              tooltip: 'Menu',
              onPressed: () => Scaffold.of(context).openDrawer(),
              icon: const Icon(Icons.menu),
            ),
          ),
        ],
      ),
    );
  }

  Widget _desktopBody(BuildContext context) {
    return Row(
      children: [
        _desktopNavigation(),
        Expanded(
          child: Container(
            color: Colors.grey.shade50,
            child: Column(
              children: [
                _desktopHeader(context),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: ClipRRect(borderRadius: BorderRadius.circular(16), child: pages[selectedIndex]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWideWindows = Theme.of(context).platform == TargetPlatform.windows &&
        MediaQuery.sizeOf(context).width >= 1000;

    if (isWideWindows) {
      return Scaffold(
        drawer: const AppDrawer(),
        body: _desktopBody(context),
      );
    }

    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(title: const Text("المطعم برج عنكاوه"), centerTitle: true),
      body: Column(
        children: [
          const SizedBox(height: 15),

          GestureDetector(
            onTap: pickLogo,
            child: CircleAvatar(
              radius: 50,
              backgroundColor: Colors.grey.shade200,
              backgroundImage: logoUrl != null ? NetworkImage(logoUrl!) : null,

              child: logoUrl == null
                  ? const Icon(Icons.restaurant, size: 50)
                  : null,
            ),
          ),

          const SizedBox(height: 8),

          const Text(
            "تغيير الشعار",
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),

          const SizedBox(height: 10),

          const Text(
            "المطعم برج عنكاوه",
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),

          const Text("info@burjankawa.com"),
          const Text("Welcome"),

          const SizedBox(height: 15),

          Expanded(child: pages[selectedIndex]),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: selectedIndex,
        onTap: (index) {
          if (index < pages.length) {
            setState(() {
              selectedIndex = index;
            });
          }
        },
        items: CurrentUser.role == UserRole.manager
            ? const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.table_bar),
                  label: "طاوله",
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.receipt_long),
                  label: "الحسابات",
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.admin_panel_settings),
                  label: "مسؤل",
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.settings),
                  label: "إعدادات",
                ),
              ]
            : CurrentUser.role == UserRole.cashier
            ? const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.table_bar),
                  label: "الطاولات",
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.receipt_long),
                  label: "الحسابات",
                ),
              ]
            : const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.table_bar),
                  label: "الطاولات",
                ),
                BottomNavigationBarItem(icon: Icon(Icons.lock), label: ""),
              ],
      ),
    );
  }
}
