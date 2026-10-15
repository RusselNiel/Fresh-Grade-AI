import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'auth_layout.dart';
import 'common.dart';
import 'dashboard.dart';
import 'home_page.dart';
import 'register.dart';
import 'services/api_service.dart';
import 'services/theme_controller.dart';

class LoginPage extends StatefulWidget {
  final ThemeController themeController;

  const LoginPage({super.key, required this.themeController});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();

  bool loading = false;
  bool hidePassword = true;

  ThemeController get theme => widget.themeController;

  @override
  void dispose() {
    usernameController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (usernameController.text.isEmpty || passwordController.text.isEmpty) {
      showMessage(context, 'Please enter username and password.');
      return;
    }

    setState(() {
      loading = true;
    });

    final data = await ApiService.login(
      username: usernameController.text.trim(),
      password: passwordController.text,
    );

    if (!mounted) return;

    setState(() {
      loading = false;
    });

    showMessage(context, (data['message'] ?? 'Done').toString());

    if (data['status'] == 'success') {
      final user = data['user'];
      final name = (user is Map && user['username'] != null)
          ? user['username'].toString()
          : usernameController.text.trim();

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => DashboardPage(
            username: name,
            themeController: theme,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      themeController: theme,
      active: 1,
      form: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandLogo(size: 38),
          const SizedBox(height: 30),
          Text(
            'Welcome back',
            style: AppTheme.display(context, size: 38),
          ),
          const SizedBox(height: 8),
          Text(
            'Log in to grade and track your produce.',
            style: AppTheme.body(context, size: 15),
          ),
          const SizedBox(height: 28),
          TextField(
            controller: usernameController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Username',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: passwordController,
            obscureText: hidePassword,
            onSubmitted: (_) => login(),
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                icon: Icon(
                  hidePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                onPressed: () {
                  setState(() {
                    hidePassword = !hidePassword;
                  });
                },
              ),
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: AppTheme.primaryButton(context),
              onPressed: loading ? null : login,
              child: loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Log in'),
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: TextButton(
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        RegisterPage(themeController: theme),
                  ),
                );
              },
              child: const Text("Don't have an account? Register"),
            ),
          ),
          Center(
            child: TextButton.icon(
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (context) => HomePage(themeController: theme),
                  ),
                );
              },
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Back to home'),
            ),
          ),
        ],
      ),
    );
  }
}