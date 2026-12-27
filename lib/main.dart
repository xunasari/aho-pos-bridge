import 'package:flutter/material.dart';

import 'screens/login_screen.dart';
import 'services/navigation_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: NavigationService.navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Aho Rest',
      theme: AppTheme.light,
      home: LoginScreen(),
    );
  }
}
