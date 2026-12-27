import 'package:flutter/material.dart';

import '../models/current_user.dart';
import '../models/user_role.dart';
import '../services/local_auth_service.dart';
import '../widgets/responsive_content.dart';
//import '../models/user_account.dart';
import 'dashboard_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();

  Future<void> login() async {
    final result = await LocalAuthService.login(
      username: usernameController.text,
      password: passwordController.text,
    );

    if (!mounted) return;

    if (!result.isSuccess) {
      final isInvalidCredentials =
          result.failure == LocalAuthFailure.invalidCredentials;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        SnackBar(
          content: Text(
            isInvalidCredentials
                ? 'Wrong username or password'
                : 'Cannot reach the restaurant server. Check Wi-Fi/server connection.',
          ),
        ),
      );
      return;
    }

    UserRole? role;

    for (final candidate in UserRole.values) {
      if (candidate.name.toLowerCase() == result.role!.toLowerCase()) {
        role = candidate;
        break;
      }
    }

    if (role == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Login error. Please contact the manager.')),
      );
      return;
    }

    CurrentUser.username = result.username!;
    CurrentUser.role = role;

    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DashboardScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.orange.shade50,
      body: Center(
        child: SingleChildScrollView(
          child: ResponsiveContent(
            maxWidth: 480,
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 46,
                backgroundColor: Colors.orange.shade50,
                child: const Icon(Icons.restaurant, size: 50, color: Colors.orange),
              ),

              const SizedBox(height: 15),

              const Text("مدير مطعم", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),

              const SizedBox(height: 4),

              const Text("تسجيل الدخول إلى نظام نقاط البيع", style: TextStyle(color: Colors.grey)),

              const SizedBox(height: 40),

              TextField(
                controller: usernameController,
                decoration: const InputDecoration(
                  labelText: "اسم المستخدم",
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 15),

              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: "رقم سري",
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 25),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () async {
                    await login();
                  },
                  child: const Text("تسجيل دخول"),
                ),
              ),
            ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
