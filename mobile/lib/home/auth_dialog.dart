import 'dart:async';

import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'turnstile_web_stub.dart'
    if (dart.library.js_interop) 'turnstile_web.dart';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../screens/admin_dashboard.dart';
import '../screens/user_dashboard_page.dart';
import '../screens/user_web_dashboard.dart';
import '../screens/verify_email_screen.dart';
import '../services/api_service.dart';
import 'home_page.dart';

// ============================================================
// SECURITY QUESTION BANK
// Must match the FastAPI backend question IDs.
// ============================================================

const List<Map<String, String>> securityQuestionBank = [
  {
    'question_id': 'Q1',
    'question': 'What was the name of your first pet?',
  },
  {
    'question_id': 'Q2',
    'question': 'Who was your best friend in elementary school?',
  },
  {
    'question_id': 'Q3',
    'question': 'What was the name of your favorite high school teacher?',
  },
  {
    'question_id': 'Q4',
    'question': "What is your mother's maiden first name?",
  },
  {
    'question_id': 'Q5',
    'question': 'What street did you live on in Grade 1?',
  },
  {
    'question_id': 'Q6',
    'question': 'What was the first song you learned by heart?',
  },
  {
    'question_id': 'Q7',
    'question': 'What was the name of your elementary school?',
  },
  {
    'question_id': 'Q8',
    'question': 'What was the first dish you learned to cook?',
  },
];

// ============================================================
// SHOW AUTH DIALOG
// ============================================================

Future<void> showAuthDialog(
  BuildContext context, {
  bool register = false,
  VoidCallback? onGuest,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, __, ___) {
      return _AuthDialog(
        homeContext: context,
        startRegister: register,
        onGuest: onGuest,
      );
    },
    transitionBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );

      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(
            begin: 0.92,
            end: 1,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

// ============================================================
// AUTH DIALOG
// ============================================================

class _AuthDialog extends StatefulWidget {
  final BuildContext homeContext;
  final bool startRegister;
  final VoidCallback? onGuest;

  const _AuthDialog({
    required this.homeContext,
    required this.startRegister,
    this.onGuest,
  });

  @override
  State<_AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<_AuthDialog> {
  late bool _register;

  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _confirm = TextEditingController();

  final List<TextEditingController> _securityAnswers = List.generate(
    3,
    (_) => TextEditingController(),
  );

  final List<String?> _selectedQuestions = List.generate(
    3,
    (_) => null,
  );

  bool _loading = false;
  String? _error;
  String? _info;

  int _failedLoginAttempts = 0;
  int _remainingSeconds = 0;
  Timer? _lockTimer;

  void _handleLoginFailure(Map<String, dynamic> result) {
    final attempts = result['failed_attempts'];
    final seconds = result['retry_after'];
    if (attempts is num) _failedLoginAttempts = attempts.toInt();
    if (seconds is num && seconds > 0) {
      _lockTimer?.cancel();
      final deadline = DateTime.now().add(Duration(seconds: seconds.toInt()));
      _remainingSeconds = seconds.toInt();
      _lockTimer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
        if (!mounted) { timer.cancel(); return; }
        final left = (deadline.difference(DateTime.now()).inMilliseconds / 1000).ceil();
        setState(() => _remainingSeconds = left > 0 ? left : 0);
        if (left <= 0) { timer.cancel(); _showInfo('You can try logging in again.'); }
      });
    }
    _showError(result['message']?.toString() ?? 'Login failed.');
  }


  bool _hasMinLength = false;
  bool _hasUppercase = false;
  bool _hasLowercase = false;
  bool _hasNumber = false;
  bool _hasSpecialChar = false;
  bool _hasNoSpaces = true;

  @override
  void initState() {
    super.initState();
    _register = widget.startRegister;
    _pass.addListener(_onPasswordChanged);
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    _pass.removeListener(_onPasswordChanged);

    _name.dispose();
    _username.dispose();
    _email.dispose();
    _pass.dispose();
    _confirm.dispose();

    for (final controller in _securityAnswers) {
      controller.dispose();
    }

    super.dispose();
  }

  // ============================================================
  // PASSWORD VALIDATION
  // ============================================================

  void _onPasswordChanged() {
    final password = _pass.text;

    if (!mounted) return;

    setState(() {
      _hasMinLength =
          password.length >= 8 && password.length <= 128;
      _hasUppercase = RegExp(r'[A-Z]').hasMatch(password);
      _hasLowercase = RegExp(r'[a-z]').hasMatch(password);
      _hasNumber = RegExp(r'[0-9]').hasMatch(password);
      _hasSpecialChar = RegExp(r'[!@#$%^&*]').hasMatch(password);
      _hasNoSpaces = !RegExp(r'\s').hasMatch(password);
    });
  }

  bool get _strongPassword {
    return _hasMinLength &&
        _hasUppercase &&
        _hasLowercase &&
        _hasNumber &&
        _hasSpecialChar &&
        _hasNoSpaces;
  }

  bool get _validEmail {
    return RegExp(
      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
    ).hasMatch(_email.text.trim());
  }

  // ============================================================
  // MESSAGES
  // ============================================================

  void _showError(String message) {
    if (!mounted) return;

    setState(() {
      _error = message;
      _info = null;
    });
  }

  void _showInfo(String message) {
    if (!mounted) return;

    setState(() {
      _info = message;
      _error = null;
    });
  }

  void _switch(bool register) {
    if (_loading) return;

    setState(() {
      _register = register;
      _error = null;
      _info = null;
    });
  }

  // ============================================================
  // SECURITY QUESTIONS VALIDATION
  // ============================================================

  bool _validateSecurityQuestions() {
    if (_selectedQuestions.length != 3 ||
        _securityAnswers.length != 3) {
      _showError('Security question fields are incomplete.');
      return false;
    }

    final ids = _selectedQuestions
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList();

    if (ids.length != 3) {
      _showError('Please select all 3 security questions.');
      return false;
    }

    if (ids.toSet().length != 3) {
      _showError('Please select 3 different security questions.');
      return false;
    }

    for (final answer in _securityAnswers) {
      if (answer.text.trim().isEmpty) {
        _showError('Please answer all security questions.');
        return false;
      }
    }

    return true;
  }

  List<Map<String, String>> _registrationSecurityAnswers() {
    final answers = <Map<String, String>>[];

    for (var i = 0; i < 3; i++) {
      final questionId = _selectedQuestions[i];
      final answer = _securityAnswers[i].text.trim();

      if (questionId == null || questionId.isEmpty) {
        throw StateError('Please select all security questions.');
      }

      if (answer.isEmpty) {
        throw StateError('Please answer all security questions.');
      }

      answers.add({
        'question_id': questionId,
        'answer': answer,
      });
    }

    return answers;
  }

  void _clearSecurityQuestions() {
    for (var i = 0; i < 3; i++) {
      _selectedQuestions[i] = null;
      _securityAnswers[i].clear();
    }
  }

  // CAPTCHA page must be hosted on an HTTPS domain registered in
  // Cloudflare Turnstile. See the companion turnstile.html file.
  static const String _captchaPageUrl = _turnstileUrl;

  Future<String?> _showCaptchaDialog() async {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _TurnstileCaptchaDialog(pageUrl: _captchaPageUrl),
    );
  }

  // ============================================================
  // REGISTER AND LOGIN
  // ============================================================

  Future<void> _submit() async {
    if (_loading || (!_register && _remainingSeconds > 0)) return;

    final fullName = _name.text.trim();
    final username = _username.text.trim();
    final email = _email.text.trim().toLowerCase();
    final password = _pass.text;

    if (_register) {
      if (fullName.isEmpty) {
        _showError('Please enter your full name.');
        return;
      }

      if (!RegExp(r'^[a-zA-Z0-9_.-]{3,50}$').hasMatch(username)) {
        _showError(
          'The username must be 3–50 characters long. '
          'Letters, numbers, _, . and - are allowed.',
        );
        return;
      }

      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
        _showError('Please enter a valid email address.');
        return;
      }

      if (!_strongPassword) {
        _showError('Please complete all password requirements.');
        return;
      }

      if (password != _confirm.text) {
        _showError('The passwords do not match.');
        return;
      }

      if (!_validateSecurityQuestions()) return;
    } else {
      if (email.isEmpty || password.isEmpty) {
        _showError(
          'Please enter your username/email and password.',
        );
        return;
      }
    }

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      // ========================================================
      // REGISTER
      // ========================================================

      if (_register) {
        final parts = fullName.split(RegExp(r'\s+'));

        final result = await ApiService.register(
          username: username,
          email: email,
          password: password,
          firstName: parts.first,
          lastName: parts.length > 1
              ? parts.skip(1).join(' ')
              : '',
          securityQuestions: _registrationSecurityAnswers(),
        );

        if (!mounted) return;

        if (result['requires_verification'] == true) {
          if (!widget.homeContext.mounted) return;

          final messenger =
              ScaffoldMessenger.of(widget.homeContext);

          Navigator.of(context).pop();

          final verified = await Navigator.of(
            widget.homeContext,
          ).push<bool>(
            MaterialPageRoute<bool>(
              builder: (_) => VerifyEmailScreen(email: email),
            ),
          );

          if (verified == true && widget.homeContext.mounted) {
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text(
                    'Email verified! Please log in.',
                  ),
                ),
              );
          }

          return;
        }

        if (result['status'] == 'success') {
          setState(() {
            _register = false;
            _info = result['message']?.toString() ??
                'Registration successful. Please log in.';

            _pass.clear();
            _confirm.clear();
            _clearSecurityQuestions();
          });
        } else {
          _showError(
            result['message']?.toString() ??
                'Registration failed. Please try again.',
          );
        }

        return;
      }

      final check = await ApiService.checkCredentials(username: email, password: password);
      if (!mounted) return;
      if (check['status'] != 'success') { _handleLoginFailure(check); return; }
      final challenge = check['challenge'];
      if (challenge is! String || challenge.isEmpty) throw ApiException('Invalid login challenge.');
      // Show CAPTCHA only after successful credential validation.
      final captchaToken = await _showCaptchaDialog();
      if (!mounted) return;
      if (captchaToken == null || captchaToken.isEmpty) {
        _showInfo('CAPTCHA verification cancelled.');
        return;
      }

      final result = await ApiService.completeLogin(
        challenge: challenge,
        captchaToken: captchaToken,
      );

      if (!mounted) return;

      if (result['status'] != 'success') { _handleLoginFailure(result); return; }
      final rawUser = result['user'];

      if (rawUser is! Map) {
        throw ApiException(
          'Cannot read account information from the server.',
        );
      }

      final user = Map<String, dynamic>.from(rawUser);

      final role = user['role']
          ?.toString()
          .toLowerCase()
          .trim();

      late final Widget destination;

      // ========================================================
      // ADMIN DASHBOARD
      // ========================================================

      if (role == 'admin') {
        destination = const AdminDashboard();
      }

      // ========================================================
      // USER DASHBOARD
      // ========================================================

      else if (role == 'user') {
        final userLoginName =
            (user['username'] ?? _email.text.trim()).toString();

        final firstName =
            (user['first_name'] ?? '').toString().trim();

        destination = kIsWeb
            ? UserWebDashboard.fromVerifiedLogin(
                result,
                signedOutBuilder: (_) => const HomePage(),
              )
            : UserHomePage(
          username: userLoginName,
          userName: firstName.isNotEmpty
              ? firstName
              : userLoginName,
          onLogout: (ctx) async {
            await ApiService.logout();

            if (!ctx.mounted) return;

            Navigator.of(ctx).pushAndRemoveUntil(
              MaterialPageRoute<void>(
                builder: (_) => const HomePage(),
              ),
              (route) => false,
            );
          },
        );
      } else {
        throw ApiException(
          'Walay valid role ang account.',
        );
      }

      // ========================================================
      // LOGIN SUCCESS
      // ========================================================

      _failedLoginAttempts = 0;

      Navigator.of(context).pop();

      if (!widget.homeContext.mounted) return;

      Navigator.of(widget.homeContext).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => destination,
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;

      _showError(e.message);
    } catch (e) {
      if (!mounted) return;

      _showError(
        'Naay problema sa server. Palihug sulayi pag-usab.',
      );

      debugPrint('Authentication error: $e');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  // ============================================================
  // SECURITY QUESTION DROPDOWN
  // ============================================================

  Widget _securityQuestionField(int index) {
    if (index < 0 ||
        index >= _selectedQuestions.length ||
        index >= _securityAnswers.length) {
      return const SizedBox.shrink();
    }

    final selectedId = _selectedQuestions[index];

    final availableQuestions = securityQuestionBank.where((item) {
      final id = item['question_id'];

      if (id == null || id.isEmpty) return false;

      return id == selectedId || !_selectedQuestions.contains(id);
    }).toList();

    final availableIds = availableQuestions
        .map((item) => item['question_id'])
        .whereType<String>()
        .toSet();

    final safeSelectedId =
        selectedId != null && availableIds.contains(selectedId)
            ? selectedId
            : null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Security Question ${index + 1}',
            style: const TextStyle(
              color: Color(0xFFB5E04B),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 9),

          DropdownButtonFormField<String>(
            key: ValueKey(
              'security_question_${index}_${safeSelectedId ?? "empty"}',
            ),
            value: safeSelectedId,
            isExpanded: true,
            dropdownColor: const Color(0xFF173B29),
            iconEnabledColor: Colors.white70,
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.09),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
            hint: const Text(
              'Select a security question',
              style: TextStyle(
                color: Colors.white60,
                fontSize: 12,
              ),
            ),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
            ),
            items: availableQuestions.map((question) {
              final id = question['question_id'] ?? '';
              final text = question['question'] ?? '';

              return DropdownMenuItem<String>(
                value: id,
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: _loading
                ? null
                : (value) {
                    if (!mounted) return;

                    setState(() {
                      _selectedQuestions[index] = value;
                      _error = null;
                    });
                  },
          ),

          const SizedBox(height: 10),

          _Field(
            hint: 'Your answer',
            icon: Icons.edit_outlined,
            controller: _securityAnswers[index],
            enabled: !_loading,
          ),
        ],
      ),
    );
  }

  Widget _securityQuestionsSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.security,
                color: Color(0xFFB5E04B),
                size: 18,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Account Recovery Questions',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),

          const Text(
            'Choose 3 different questions and provide answers you can remember. These will help verify your identity if you forget your password.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10.5,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 12),

          ...List<Widget>.generate(3, (index) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: index == 2 ? 0 : 10,
              ),
              child: _securityQuestionField(index),
            );
          }),
        ],
      ),
    );
  }

  // ============================================================
  // TAB
  // ============================================================

  Widget _tab(
    String label,
    bool selected,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected
                ? const Color(0xFF0E3B28)
                : Colors.white70,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // MESSAGE WIDGET
  // ============================================================

  Widget _message(String message, Color color) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: 0.6),
        ),
      ),
      child: Text(
        message,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12.5,
        ),
      ),
    );
  }

  // ============================================================
  // PASSWORD REQUIREMENTS
  // ============================================================

  Widget _passwordRequirement(
    String label,
    bool isMet,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            isMet
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 15,
            color: isMet
                ? const Color(0xFF34D399)
                : Colors.white54,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: isMet ? Colors.white : Colors.white70,
                fontSize: 11.5,
                fontWeight:
                    isMet ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _passwordRequirementsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.shield_outlined,
                color: Color(0xFF34D399),
                size: 17,
              ),
              SizedBox(width: 7),
              Text(
                'Password Requirements',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),

          const SizedBox(height: 5),

          const Text(
            'Create a strong password to keep your account secure. It must have:',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10.5,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 8),

          _passwordRequirement(
            'At least 8 characters (maximum 128)',
            _hasMinLength,
          ),
          _passwordRequirement(
            'One uppercase letter (A-Z)',
            _hasUppercase,
          ),
          _passwordRequirement(
            'One lowercase letter (a-z)',
            _hasLowercase,
          ),
          _passwordRequirement(
            'One number (0-9)',
            _hasNumber,
          ),
          _passwordRequirement(
            'One special character (!@#\$%^&*)',
            _hasSpecialChar,
          ),
          _passwordRequirement(
            'No spaces allowed',
            _hasNoSpaces && _pass.text.isNotEmpty,
          ),

          const SizedBox(height: 8),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Example: FreshGrade@2026',
                  style: TextStyle(
                    color: Color(0xFFB5E04B),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Use your own unique password. Do not use this example as your actual password.',
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 9.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // OPEN FORGOT PASSWORD
  // ============================================================

  Future<void> _openForgotPassword() async {
    final email = _email.text.trim().toLowerCase();

    if (email.isEmpty ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _showError(
        'Please enter your registered email address first.',
      );
      return;
    }

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return _ForgotPasswordDialog(
          initialEmail: email,
        );
      },
    );

    if (!mounted) return;

    if (result == true) {
      setState(() {
        _pass.clear();
        _confirm.clear();
        _failedLoginAttempts = 0;
        _error = null;
        _info =
            'Password reset successful. Please log in with your new password.';
      });
    }
  }

  // ============================================================
  // MAIN BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 440,
            ),
            child: Material(
              color: Colors.transparent,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: 24,
                    sigmaY: 24,
                  ),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(
                      24,
                      14,
                      24,
                      24,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x990A1A10),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // HEADER
                        Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFFB5E04B),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(
                                Icons.eco_rounded,
                                color: Color(0xFF0E3B28),
                                size: 23,
                              ),
                            ),

                            const SizedBox(width: 12),

                            const Expanded(
                              child: Text(
                                'Fresh Grade AI',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),

                            IconButton(
                              onPressed: _loading
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              icon: const Icon(
                                Icons.close,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 10),

                        // LOGIN / REGISTER TABS
                        Container(
                          height: 44,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _tab(
                                  'Login',
                                  !_register,
                                  () => _switch(false),
                                ),
                              ),
                              Expanded(
                                child: _tab(
                                  'Register',
                                  _register,
                                  () => _switch(true),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 18),

                        Text(
                          _register
                              ? 'Create your account'
                              : 'Welcome back!',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),

                        const SizedBox(height: 5),

                        Text(
                          _register
                              ? 'Create an account to get started'
                              : 'Log in to check your produce freshness',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),

                        const SizedBox(height: 18),

                        AnimatedSize(
                          duration: const Duration(milliseconds: 250),
                          alignment: Alignment.topCenter,
                          child: Column(
                            children: [
                              if (_register) ...[
                                _Field(
                                  hint: 'Full name',
                                  icon: Icons.person_outline,
                                  controller: _name,
                                  enabled: !_loading,
                                ),

                                const SizedBox(height: 12),

                                _Field(
                                  hint: 'Username',
                                  icon: Icons.alternate_email,
                                  controller: _username,
                                  enabled: !_loading,
                                ),

                                const SizedBox(height: 12),
                              ],

                              _Field(
                                hint: _register
                                    ? 'Email address'
                                    : 'Username or email',
                                icon: Icons.email_outlined,
                                controller: _email,
                                keyboardType:
                                    TextInputType.emailAddress,
                                enabled: !_loading,
                              ),

                              const SizedBox(height: 12),

                              _Field(
                                hint: 'Password',
                                icon: Icons.lock_outline,
                                controller: _pass,
                                password: true,
                                enabled: !_loading,
                                onSubmitted: (_) => _submit(),
                              ),

                              if (_register) ...[
                                const SizedBox(height: 10),

                                _passwordRequirementsCard(),

                                const SizedBox(height: 12),

                                _Field(
                                  hint: 'Confirm password',
                                  icon: Icons.lock_reset,
                                  controller: _confirm,
                                  password: true,
                                  enabled: !_loading,
                                  onSubmitted: (_) => _submit(),
                                ),

                                const SizedBox(height: 14),

                                _securityQuestionsSection(),
                              ],
                            ],
                          ),
                        ),

                        if (_error != null)
                          _message(
                            _error!,
                            const Color(0xFFFF6B6B),
                          ),

                        if (_info != null)
                          _message(
                            _info!,
                            const Color(0xFF6FD08C),
                          ),

                        if (!_register && _remainingSeconds > 0)
                          _message('Account temporarily locked. Try again in $_remainingSeconds seconds.', const Color(0xFFFF6B6B)),
                        // FORGOT PASSWORD LINK
                        if (!_register &&
                            _failedLoginAttempts >= 2) ...[
                          const SizedBox(height: 8),

                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _loading
                                  ? null
                                  : _openForgotPassword,
                              child: const Text(
                                'Forgot Password?',
                                style: TextStyle(
                                  color: Color(0xFFB5E04B),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 18),

                        // SUBMIT BUTTON
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _loading || (!_register && _remainingSeconds > 0) ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF0E3B28),
                              disabledBackgroundColor: Colors.white70,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _loading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Color(0xFF0E3B28),
                                    ),
                                  )
                                : Text(
                                    _register
                                        ? 'Create account'
                                        : _remainingSeconds > 0 ? 'Login locked (${_remainingSeconds}s)' : 'Login',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 8),

                        TextButton(
                          onPressed: _loading
                              ? null
                              : () {
                                  Navigator.of(context).pop();
                                  widget.onGuest?.call();
                                },
                          child: const Text(
                            'Continue as guest',
                            style: TextStyle(
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// CLOUDFLARE TURNSTILE CAPTCHA (ANDROID + FLUTTER WEB)
// Uses a WebView on Android and a separate iframe widget on Chrome.
// The hosted turnstile.html sends TOKEN:... using TurnstileBridge on
// Android and parent.postMessage on the web.
// ============================================================
const String _turnstileUrl =
    'https://russelniel.github.io/fresh-grade-captcha/turnstile.html';

Future<String?> showTurnstileCaptcha(BuildContext context) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _TurnstileCaptchaDialog(pageUrl: _turnstileUrl),
  );
}

class _TurnstileCaptchaDialog extends StatefulWidget {
  final String pageUrl;
  const _TurnstileCaptchaDialog({required this.pageUrl});

  @override
  State<_TurnstileCaptchaDialog> createState() => _TurnstileCaptchaDialogState();
}

class _TurnstileCaptchaDialogState extends State<_TurnstileCaptchaDialog> {
  WebViewController? _controller;
  String? _error;
  bool _loading = true;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF102A1C))
        ..addJavaScriptChannel('TurnstileBridge',
            onMessageReceived: (message) => _receive(message.message))
        ..setNavigationDelegate(NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _error = 'Unable to load CAPTCHA page.');
            }
          },
        ))
        ..loadRequest(Uri.parse(widget.pageUrl));
    }
  }

  void _receive(String message) {
    if (!mounted) return;
    if (message.startsWith('TOKEN:')) {
      final token = message.substring(6).trim();
      if (token.isNotEmpty) Navigator.of(context).pop(token);
    } else if (message.startsWith('ERROR:')) {
      setState(() => _error = 'CAPTCHA failed or expired. Please retry.');
    }
  }

  void _retry() {
    setState(() {
      _error = null;
      _loading = true;
      _attempt++;
    });
    if (!kIsWeb) _controller?.reload();
  }

  @override

  Widget build(BuildContext context) {
    final pageUrl = Uri.parse(widget.pageUrl).replace(queryParameters: {
      'attempt': '$_attempt',
    }).toString();
    return AlertDialog(
      backgroundColor: const Color(0xFF102A1C),
      title: const Text('Security verification',
          style: TextStyle(color: Colors.white)),
      content: SizedBox(
        width: 340,
        height: 260,
        child: Column(
          children: [
            const Text('Complete the CAPTCHA to log in.',
                style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            Expanded(
              child: kIsWeb
                  ? buildTurnstileFrame(
                      pageUrl: pageUrl,
                      onMessage: _receive,
                    )
                  : Stack(children: [
                      if (_controller != null)
                        WebViewWidget(controller: _controller!),
                      if (_loading)
                        const Center(child: CircularProgressIndicator()),
                    ]),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _retry, child: const Text('Retry')),
      ],
    );
  }
}

// ============================================================
// FORGOT PASSWORD DIALOG
// ============================================================

class _ForgotPasswordDialog extends StatefulWidget {
  final String initialEmail;

  const _ForgotPasswordDialog({
    required this.initialEmail,
  });

  @override
  State<_ForgotPasswordDialog> createState() =>
      _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState
    extends State<_ForgotPasswordDialog> {
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final List<TextEditingController> _answers = List.generate(
    3,
    (_) => TextEditingController(),
  );

  List<Map<String, String>> _questions = [];

  bool _loading = false;
  bool _questionsLoaded = false;
  bool _otpSent = false;
  bool _showNewPassword = false;
  bool _showConfirmPassword = false;

  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _emailController.text = widget.initialEmail;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();

    for (final controller in _answers) {
      controller.dispose();
    }

    super.dispose();
  }

  void _setError(String message) {
    if (!mounted) return;

    setState(() {
      _error = message;
      _info = null;
    });
  }

  void _setInfo(String message) {
    if (!mounted) return;

    setState(() {
      _info = message;
      _error = null;
    });
  }

  bool get _validEmail {
    return RegExp(
      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
    ).hasMatch(_emailController.text.trim());
  }

  // ============================================================
  // LOAD SECURITY QUESTIONS
  // ============================================================

  Future<void> _loadQuestions() async {
    if (_loading) return;

    final email = _emailController.text.trim().toLowerCase();

    if (!_validEmail) {
      _setError('Please enter a valid email address.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      final result =
          await ApiService.getForgotPasswordQuestions(
        email: email,
      );

      if (!mounted) return;

      final rawQuestions = result['questions'];

      if (rawQuestions is! List) {
        throw ApiException(
          'Invalid security questions response from server.',
        );
      }

      final parsedQuestions = <Map<String, String>>[];

      for (final item in rawQuestions) {
        if (item is! Map) continue;

        final id = (
          item['question_id'] ??
          item['id'] ??
          ''
        ).toString().trim();

        final question = (
          item['question'] ??
          item['text'] ??
          item['question_text'] ??
          ''
        ).toString().trim();

        if (id.isNotEmpty && question.isNotEmpty) {
          parsedQuestions.add({
            'question_id': id,
            'question': question,
          });
        }
      }

      if (parsedQuestions.length != 3) {
        throw ApiException(
          'The server must return the 3 registered security questions.',
        );
      }

      final uniqueIds = parsedQuestions
          .map((item) => item['question_id'])
          .toSet();

      if (uniqueIds.length != 3) {
        throw ApiException(
          'The server returned duplicate security questions.',
        );
      }

      setState(() {
        _questions = parsedQuestions;
        _questionsLoaded = true;
      });
    } on ApiException catch (e) {
      _setError(e.message);
    } catch (e) {
      _setError('Unable to load security questions.');
      debugPrint('Forgot password question error: $e');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  // ============================================================
  // VERIFY SECURITY ANSWERS AND SEND OTP
  // ============================================================

  Future<void> _verifyAnswers() async {
    if (_loading) return;

    if (_questions.length != 3) {
      _setError('Security questions are not available.');
      return;
    }

    for (final answer in _answers) {
      if (answer.text.trim().isEmpty) {
        _setError('Please answer all 3 security questions.');
        return;
      }
    }

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      final answers = List.generate(3, (index) {
        return {
          'question_id': _questions[index]['question_id']!,
          'answer': _answers[index].text.trim(),
        };
      });

      final result =
          await ApiService.verifyForgotPasswordAnswers(
        email: _emailController.text.trim().toLowerCase(),
        answers: answers,
      );

      if (!mounted) return;

      setState(() {
        _otpSent = true;
      });

      _setInfo(
        result['message']?.toString() ??
            'Security answers verified. An OTP has been sent to your email.',
      );
    } on ApiException catch (e) {
      _setError(e.message);
    } catch (e) {
      _setError('Unable to verify your security answers.');
      debugPrint('Security verification error: $e');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  // ============================================================
  // RESEND OTP
  // ============================================================

  Future<void> _resendOTP() async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      final result =
          await ApiService.resendPasswordResetOTP(
        email: _emailController.text.trim().toLowerCase(),
      );

      if (!mounted) return;

      _setInfo(
        result['message']?.toString() ??
            'A new verification code has been sent to your email.',
      );
    } on ApiException catch (e) {
      _setError(e.message);
    } catch (e) {
      _setError('Unable to resend verification code.');
      debugPrint('Resend reset OTP error: $e');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  // ============================================================
  // RESET PASSWORD
  // ============================================================

  Future<void> _resetPassword() async {
    if (_loading) return;

    final otp = _otpController.text.trim();
    final password = _newPasswordController.text;
    final confirm = _confirmPasswordController.text;

    if (!RegExp(r'^[0-9]{6}$').hasMatch(otp)) {
      _setError('Please enter the valid 6-digit OTP.');
      return;
    }

    if (password.length < 8 || password.length > 128) {
      _setError(
        'Password must be between 8 and 128 characters.',
      );
      return;
    }

    if (!RegExp(r'[A-Z]').hasMatch(password) ||
        !RegExp(r'[a-z]').hasMatch(password) ||
        !RegExp(r'[0-9]').hasMatch(password) ||
        !RegExp(r'[!@#$%^&*]').hasMatch(password) ||
        RegExp(r'\s').hasMatch(password)) {
      _setError(
        'Password must contain uppercase, lowercase, number, special character, and no spaces.',
      );
      return;
    }

    if (password != confirm) {
      _setError('The new passwords do not match.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      final result =
          await ApiService.resetForgottenPassword(
        email: _emailController.text.trim().toLowerCase(),
        code: otp,
        newPassword: password,
      );

      if (!mounted) return;

      final message = result['message']?.toString() ??
          'Your password has been successfully reset.';

      Navigator.of(context).pop(true);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } on ApiException catch (e) {
      _setError(e.message);
    } catch (e) {
      _setError('Unable to reset your password.');
      debugPrint('Password reset error: $e');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  // ============================================================
  // FIELD DECORATION
  // ============================================================

  InputDecoration _decoration(
    String hint,
    IconData icon,
  ) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: Colors.white60,
        fontSize: 12,
      ),
      prefixIcon: Icon(
        icon,
        color: Colors.white70,
        size: 19,
      ),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.10),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 13,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Colors.white.withValues(alpha: 0.18),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Color(0xFFB5E04B),
          width: 1.4,
        ),
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool obscure = false,
    Widget? suffix,
  }) {
    return TextField(
      controller: controller,
      enabled: !_loading,
      keyboardType: keyboardType,
      obscureText: obscure,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 13,
      ),
      decoration: _decoration(hint, icon).copyWith(
        suffixIcon: suffix,
      ),
    );
  }

  // ============================================================
  // ACTION BUTTON
  // ============================================================

  Widget _actionButton({
    required String label,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton(
        onPressed: _loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF0E3B28),
          disabledBackgroundColor: Colors.white70,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        child: _loading
            ? const SizedBox(
                width: 21,
                height: 21,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Color(0xFF0E3B28),
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }

  // ============================================================
  // STATUS MESSAGE
  // ============================================================

  Widget _statusMessage(String? message, Color color) {
    if (message == null) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: color.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        message,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
        ),
      ),
    );
  }

  // ============================================================
  // FORGOT PASSWORD UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(18),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 20,
            sigmaY: 20,
          ),
          child: Container(
            constraints: const BoxConstraints(
              maxWidth: 440,
            ),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF102A1C),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // HEADER
                  Row(
                    children: [
                      const Icon(
                        Icons.lock_reset_rounded,
                        color: Color(0xFFB5E04B),
                        size: 27,
                      ),

                      const SizedBox(width: 10),

                      const Expanded(
                        child: Text(
                          'Forgot Password',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),

                      IconButton(
                        onPressed: _loading
                            ? null
                            : () => Navigator.of(context).pop(false),
                        icon: const Icon(
                          Icons.close,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 5),

                  const Text(
                    'Verify your identity to securely reset your password.',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 18),

                  // EMAIL
                  _textField(
                    controller: _emailController,
                    hint: 'Registered email address',
                    icon: Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress,
                  ),

                  if (!_questionsLoaded && !_otpSent) ...[
                    const SizedBox(height: 12),

                    _actionButton(
                      label: 'Continue',
                      onPressed: _loadQuestions,
                    ),
                  ],

                  // SECURITY QUESTIONS
                  if (_questionsLoaded && !_otpSent) ...[
                    const SizedBox(height: 18),

                    const Text(
                      'Verify Your Security Answers',
                      style: TextStyle(
                        color: Color(0xFFB5E04B),
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 5),

                    const Text(
                      'Answer the same questions you selected during registration.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),

                    const SizedBox(height: 12),

                    ...List<Widget>.generate(_questions.length, (index) {
                      final question = _questions[index];
                      final questionText =
                          question['question'] ?? '';

                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: index == _questions.length - 1
                              ? 0
                              : 10,
                        ),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.13),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Question ${index + 1}',
                                style: const TextStyle(
                                  color: Color(0xFFB5E04B),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),

                              const SizedBox(height: 6),

                              Text(
                                questionText,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),

                              const SizedBox(height: 9),

                              _textField(
                                controller: _answers[index],
                                hint: 'Your answer',
                                icon: Icons.edit_outlined,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),

                    const SizedBox(height: 12),

                    _actionButton(
                      label: 'Verify Answers',
                      onPressed: _verifyAnswers,
                    ),
                  ],

                  // OTP AND NEW PASSWORD
                  if (_otpSent) ...[
                    const SizedBox(height: 18),

                    const Text(
                      'Enter Verification Code',
                      style: TextStyle(
                        color: Color(0xFFB5E04B),
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 6),

                    const Text(
                      'Enter the 6-digit OTP sent to your registered email address.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 12),

                    _textField(
                      controller: _otpController,
                      hint: '6-digit OTP',
                      icon: Icons.pin_outlined,
                      keyboardType: TextInputType.number,
                    ),

                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _loading ? null : _resendOTP,
                        child: const Text(
                          'Resend OTP',
                          style: TextStyle(
                            color: Color(0xFFB5E04B),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    const Text(
                      'Create New Password',
                      style: TextStyle(
                        color: Color(0xFFB5E04B),
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 10),

                    _textField(
                      controller: _newPasswordController,
                      hint: 'New password',
                      icon: Icons.lock_outline,
                      obscure: !_showNewPassword,
                      suffix: IconButton(
                        onPressed: _loading
                            ? null
                            : () {
                                setState(() {
                                  _showNewPassword =
                                      !_showNewPassword;
                                });
                              },
                        icon: Icon(
                          _showNewPassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                          color: Colors.white70,
                          size: 19,
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),

                    _textField(
                      controller: _confirmPasswordController,
                      hint: 'Confirm new password',
                      icon: Icons.lock_reset,
                      obscure: !_showConfirmPassword,
                      suffix: IconButton(
                        onPressed: _loading
                            ? null
                            : () {
                                setState(() {
                                  _showConfirmPassword =
                                      !_showConfirmPassword;
                                });
                              },
                        icon: Icon(
                          _showConfirmPassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                          color: Colors.white70,
                          size: 19,
                        ),
                      ),
                    ),

                    const SizedBox(height: 15),

                    _actionButton(
                      label: 'Reset Password',
                      onPressed: _resetPassword,
                    ),
                  ],

                  _statusMessage(
                    _error,
                    const Color(0xFFFF6B6B),
                  ),

                  _statusMessage(
                    _info,
                    const Color(0xFF6FD08C),
                  ),

                  const SizedBox(height: 8),

                  Center(
                    child: TextButton(
                      onPressed: _loading
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text(
                        'Back to Login',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// REUSABLE INPUT FIELD
// ============================================================

class _Field extends StatefulWidget {
  final String hint;
  final IconData icon;
  final TextEditingController controller;
  final bool password;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;

  const _Field({
    required this.hint,
    required this.icon,
    required this.controller,
    this.password = false,
    this.keyboardType,
    this.onSubmitted,
    this.enabled = true,
  });

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  bool _hidden = true;

  OutlineInputBorder _border(
    double opacity, [
    double width = 1,
  ]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(
        color: Colors.white.withValues(alpha: opacity),
        width: width,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      enabled: widget.enabled,
      keyboardType: widget.keyboardType,
      obscureText: widget.password && _hidden,
      onSubmitted: widget.onSubmitted,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 14,
      ),
      cursorColor: Colors.white,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.12),
        hintText: widget.hint,
        hintStyle: const TextStyle(
          color: Colors.white60,
        ),
        prefixIcon: Icon(
          widget.icon,
          color: Colors.white70,
          size: 20,
        ),
        suffixIcon: widget.password
            ? IconButton(
                icon: Icon(
                  _hidden
                      ? Icons.visibility_off
                      : Icons.visibility,
                  color: Colors.white70,
                  size: 20,
                ),
                onPressed: () {
                  setState(() => _hidden = !_hidden);
                },
              )
            : null,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: _border(0.25),
        enabledBorder: _border(0.25),
        focusedBorder: _border(0.85, 1.5),
      ),
    );
  }
}
