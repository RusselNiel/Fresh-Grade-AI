import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'auth_layout.dart';
import 'common.dart';
import 'home_page.dart';
import 'login.dart';
import 'services/api_service.dart';
import 'services/theme_controller.dart';

class RegisterPage extends StatefulWidget {
  final ThemeController themeController;

  const RegisterPage({super.key, required this.themeController});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final usernameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmController = TextEditingController();

  bool loading = false;
  bool hidePassword = true;

  ThemeController get theme => widget.themeController;

  @override
  void dispose() {
    usernameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmController.dispose();
    super.dispose();
  }

  Future<void> register() async {
    if (usernameController.text.isEmpty ||
        emailController.text.isEmpty ||
        passwordController.text.isEmpty ||
        confirmController.text.isEmpty) {
      showMessage(context, 'Please fill in all fields.');
      return;
    }

    if (passwordController.text != confirmController.text) {
      showMessage(context, 'Passwords do not match.');
      return;
    }

    setState(() {
      loading = true;
    });

    final data = await ApiService.register(
      username: usernameController.text.trim(),
      email: emailController.text.trim(),
      password: passwordController.text,
    );

    if (!mounted) return;

    setState(() {
      loading = false;
    });

    showMessage(context, (data['message'] ?? 'Done').toString());

    if (data['status'] == 'success') {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => LoginPage(themeController: widget.themeController),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      themeController: theme,
      active: 2,
      form: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandLogo(size: 38),
          const SizedBox(height: 28),
          Text(
            'Create your account',
            style: AppTheme.display(context, size: 36),
          ),
          const SizedBox(height: 8),
          Text(
            'Start grading fruits and vegetables with AI.',
            style: AppTheme.body(context, size: 15),
          ),
          const SizedBox(height: 26),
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
            controller: emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: passwordController,
            obscureText: hidePassword,
            textInputAction: TextInputAction.next,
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
          const SizedBox(height: 14),
          TextField(
            controller: confirmController,
            obscureText: hidePassword,
            onSubmitted: (_) => register(),
            decoration: const InputDecoration(
              labelText: 'Confirm password',
              prefixIcon: Icon(Icons.lock_outline_rounded),
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: AppTheme.primaryButton(context),
              onPressed: loading ? null : register,
              child: loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Create account'),
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: TextButton(
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (context) => LoginPage(themeController: theme),
                  ),
                );
              },
              child: const Text('Already have an account? Log in'),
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