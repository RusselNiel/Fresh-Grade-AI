
import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../widgets/auth_widgets.dart';
import 'admin_dashboard.dart';
import 'register_screen.dart';
import 'user_dashboard_page.dart';

// CAPTCHA helper gikan sa auth_dialog.dart
import '../home/auth_dialog.dart';

const Color _brandAccent = Color(0xFF6EE7B7);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  int _failedAttempts = 0;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ============================================================
  // LOGIN WITH CLOUDFLARE TURNSTILE CAPTCHA
  // ============================================================

  Future<void> _login() async {
    if (_isLoading) return;

    FocusScope.of(context).unfocus();

    final identifier = _identifierController.text.trim();
    final password = _passwordController.text;

    if (identifier.isEmpty || password.isEmpty) {
      _showMessage(
        'Please enter your username/email and password.',
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // STEP 1: Open Cloudflare CAPTCHA
      final String? captchaToken =
          await showTurnstileCaptcha(context);

      if (!mounted) return;

      if (captchaToken == null ||
          captchaToken.trim().isEmpty) {
        _showMessage(
          'Please complete the CAPTCHA to log in.',
        );
        return;
      }

      // STEP 2: Send credentials and CAPTCHA to FastAPI
      final result = await ApiService.login(
        username: identifier,
        password: password,
        captchaToken: captchaToken,
      );

      if (!mounted) return;

      final rawUser = result['user'];

      if (rawUser is! Map) {
        _showMessage(
          'Invalid user information received from the server.',
        );
        return;
      }

      final user = Map<String, dynamic>.from(rawUser);

      final role = user['role']
          ?.toString()
          .trim()
          .toLowerCase();

      _failedAttempts = 0;

      // STEP 3: Navigate according to role
      if (role == 'admin') {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => const AdminDashboard(),
          ),
        );
      } else if (role == 'user') {
        final username =
            (user['username'] ?? identifier).toString();

        final firstName =
            (user['first_name'] ?? '').toString().trim();

        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => UserHomePage(
              username: username,
              userName: firstName.isNotEmpty
                  ? firstName
                  : username,
              onLogout: (ctx) {
                Navigator.of(ctx).pushAndRemoveUntil(
                  MaterialPageRoute<void>(
                    builder: (_) => const LoginScreen(),
                  ),
                  (route) => false,
                );
              },
            ),
          ),
        );
      } else {
        await ApiService.logout();
        _showMessage(
          'Unknown account role. Please contact the administrator.',
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;

      // Only count credential failures, not network
      // or CAPTCHA validation errors.
      if (e.statusCode == 401) {
        _failedAttempts++;
      }

      _showMessage(e.message);

      if (_failedAttempts >= 2) {
        _showMessage(
          '${e.message} You can use Forgot Password '
          'if you cannot access your account.',
        );
      }

      debugPrint('Login API error: ${e.message}');
    } catch (e, stackTrace) {
      if (!mounted) return;

      debugPrint('Login error: $e');
      debugPrintStack(stackTrace: stackTrace);

      _showMessage(
        'Unable to complete login. '
        'Check your connection and CAPTCHA setup.',
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ============================================================
  // MESSAGE HELPER
  // ============================================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ============================================================
  // REGISTER NAVIGATION
  // ============================================================

  Future<void> _openRegister() async {
    if (_isLoading) return;

    final registered = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const RegisterScreen(),
      ),
    );

    if (!mounted || registered != true) return;

    _showMessage(
      'Email verified! You can now log in.',
    );
  }

  // ============================================================
  // LOGIN UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Welcome back!',
      subtitle: 'Log in to check your apple freshness',
      children: [
        AppTextField(
          controller: _identifierController,
          hint: 'Username or Email',
          icon: Icons.person_outline,
          keyboardType: TextInputType.emailAddress,
        ),

        const SizedBox(height: 12),

        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          enabled: !_isLoading,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _login(),
          style: const TextStyle(
            color: Colors.white,
          ),
          decoration: InputDecoration(
            hintText: 'Password',
            hintStyle: const TextStyle(
              color: Colors.white60,
            ),
            prefixIcon: const Icon(
              Icons.lock_outline,
              color: Colors.white70,
            ),
            suffixIcon: IconButton(
              tooltip: _obscurePassword
                  ? 'Show password'
                  : 'Hide password',
              onPressed: _isLoading
                  ? null
                  : () {
                      setState(() {
                        _obscurePassword =
                            !_obscurePassword;
                      });
                    },
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: Colors.white70,
              ),
            ),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.08),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: _brandAccent,
              ),
            ),
          ),
        ),

        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _isLoading
                ? null
                : () {
                    _showMessage(
                      'Use the Forgot Password option '
                      'in the main authentication dialog.',
                    );
                  },
            child: const Text(
              'Forgot password?',
              style: TextStyle(
                color: _brandAccent,
                fontSize: 12,
              ),
            ),
          ),
        ),

        const SizedBox(height: 4),

        PrimaryButton(
          label: _isLoading
              ? 'Logging in...'
              : 'Login',
          onPressed: _login,
        ),

        if (_isLoading) ...[
          const SizedBox(height: 16),
          const Center(
            child: CircularProgressIndicator(),
          ),
          const SizedBox(height: 8),
          const Center(
            child: Text(
              'Verifying login...',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
              ),
            ),
          ),
        ],

        const SizedBox(height: 18),

        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Flexible(
              child: Text(
                'Wala pay account? ',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                ),
              ),
            ),
            GestureDetector(
              onTap: _isLoading
                  ? null
                  : _openRegister,
              child: Text(
                'Register',
                style: TextStyle(
                  color: _isLoading
                      ? Colors.white38
                      : Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
