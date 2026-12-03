
import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../widgets/auth_widgets.dart';
import 'verify_email_dialog.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Security question answer controllers
  final List<TextEditingController> _securityAnswerControllers =
      List.generate(3, (_) => TextEditingController());

  // Selected security question IDs
  final List<String?> _selectedSecurityQuestions = [
    null,
    null,
    null,
  ];

  // Security question bank - must match backend question IDs
  static const Map<String, String> _securityQuestionBank = {
    'Q1': 'What was the name of your first pet?',
    'Q2': 'Who was your best friend in elementary school?',
    'Q3': 'What was the name of your favorite high school teacher?',
    'Q4': 'What is your mother\'s maiden first name?',
    'Q5': 'What street did you live on in Grade 1?',
    'Q6': 'What was the first song you learned by heart?',
    'Q7': 'What was the name of your elementary school?',
    'Q8': 'What was the first dish you learned to cook?',
  };

  bool _isLoading = false;

  // Realtime password criteria state
  bool _hasMinLength = false;
  bool _hasUppercase = false;
  bool _hasLowercase = false;
  bool _hasNumber = false;
  bool _hasSpecialChar = false;
  bool _hasNoSpaces = true;

  @override
  void initState() {
    super.initState();
    _passwordController.addListener(_onPasswordChanged);
  }

  void _onPasswordChanged() {
    final password = _passwordController.text;

    setState(() {
      _hasMinLength = password.length >= 8 && password.length <= 128;
      _hasUppercase = RegExp(r'[A-Z]').hasMatch(password);
      _hasLowercase = RegExp(r'[a-z]').hasMatch(password);
      _hasNumber = RegExp(r'[0-9]').hasMatch(password);
      _hasSpecialChar = RegExp(r'[!@#$%^&*]').hasMatch(password);
      _hasNoSpaces = !password.contains(' ');
    });
  }

  @override
  void dispose() {
    _passwordController.removeListener(_onPasswordChanged);

    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();

    for (final controller in _securityAnswerControllers) {
      controller.dispose();
    }

    super.dispose();
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';

    if (name.isEmpty) return 'Please enter your full name.';
    if (name.length < 2) return 'Name must be at least 2 characters.';

    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) return 'Please enter your email.';

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Please enter a valid email address.';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';

    if (password.isEmpty) return 'Please enter a password.';

    if (password.length < 8) {
      return 'Password must be at least 8 characters.';
    }

    if (password.length > 128) {
      return 'Password cannot exceed 128 characters.';
    }

    if (password.contains(' ')) {
      return 'No spaces allowed in password.';
    }

    if (!RegExp(r'[A-Z]').hasMatch(password)) {
      return 'Must include at least one uppercase letter (A–Z).';
    }

    if (!RegExp(r'[a-z]').hasMatch(password)) {
      return 'Must include at least one lowercase letter (a–z).';
    }

    if (!RegExp(r'[0-9]').hasMatch(password)) {
      return 'Must include at least one number (0–9).';
    }

    if (!RegExp(r'[!@#$%^&*]').hasMatch(password)) {
      return 'Must include at least one special character (!@#\$%^&*).';
    }

    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password.';
    }

    if (value != _passwordController.text) {
      return 'Passwords do not match.';
    }

    return null;
  }

  String? _validateSecurityAnswer(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your answer.';
    }

    return null;
  }

  List<Map<String, String>> _getSecurityQuestions() {
    final questions = <Map<String, String>>[];

    for (int i = 0; i < 3; i++) {
      questions.add({
        'question_id': _selectedSecurityQuestions[i]!,
        'answer': _securityAnswerControllers[i].text.trim(),
      });
    }

    return questions;
  }

  Future<void> _register() async {
    if (_isLoading) return;

    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    // Ensure all three questions are selected
    if (_selectedSecurityQuestions.any((question) => question == null)) {
      _showMessage('Please select all three security questions.');
      return;
    }

    // Prevent duplicate questions
    final selectedIds = _selectedSecurityQuestions.toSet();

    if (selectedIds.length != 3) {
      _showMessage('Please select three different security questions.');
      return;
    }

    final fullName = _fullNameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    final nameParts = fullName.split(RegExp(r'\s+'));
    final firstName = nameParts.first;
    final lastName =
        nameParts.length > 1 ? nameParts.skip(1).join(' ') : '';

    final emailParts = email.split('@');
    final localPart = emailParts.first;
    final domainPart =
        emailParts.length > 1 ? emailParts.last.split('.').first : '';

    var username = '${localPart}_$domainPart'
        .replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_');

    if (username.length < 3) {
      username = '${username}user';
    }

    if (username.length > 50) {
      username = username.substring(0, 50);
    }

    // Prepare security question answers for the API
    final securityQuestions = _getSecurityQuestions();

    setState(() => _isLoading = true);

    try {
      final result = await ApiService.register(
        username: username,
        email: email,
        password: password,
        firstName: firstName,
        lastName: lastName,
        securityQuestions: securityQuestions,
      );

      if (!mounted) return;

      debugPrint('REGISTER RESPONSE: $result');

      if (result['status'] != 'success') {
        _showMessage(
          result['message']?.toString() ??
              'Registration failed. Please try again.',
        );
        return;
      }

      final requiresVerification =
          result['requires_verification'] == true;

      if (requiresVerification) {
        final verified = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => VerifyEmailDialog(email: email),
        );

        if (!mounted) return;

        if (verified == true) {
          Navigator.pop(context, true);
        }
      } else {
        Navigator.pop(context, true);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      _showMessage(e.message);
    } catch (e, stackTrace) {
      debugPrint('Registration error: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      _showMessage(
        'Unable to register. Check your connection and try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _continueWithGoogle() {
    _showMessage(
      'Google sign-in needs Firebase Authentication configuration.',
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
      );
  }

  Widget _buildRequirementItem(String text, bool isMet) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        children: [
          Icon(
            isMet
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 15,
            color: isMet ? const Color(0xFF10B981) : Colors.white54,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: isMet ? Colors.white : Colors.white70,
                fontWeight: isMet ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordRequirementsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.shield_outlined,
                size: 16,
                color: Color(0xFF34D399),
              ),
              SizedBox(width: 6),
              Text(
                'Password Requirements',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildRequirementItem('At least 8 characters', _hasMinLength),
          _buildRequirementItem('One uppercase letter (A–Z)', _hasUppercase),
          _buildRequirementItem('One lowercase letter (a–z)', _hasLowercase),
          _buildRequirementItem('One number (0–9)', _hasNumber),
          _buildRequirementItem(
            'One special character (!@#\$%^&*)',
            _hasSpecialChar,
          ),
          _buildRequirementItem(
            'No spaces allowed',
            _hasNoSpaces && _passwordController.text.isNotEmpty,
          ),
        ],
      ),
    );
  }

  // Security Questions section
  Widget _buildSecurityQuestionsSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.22),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.security_rounded,
                color: Color(0xFF34D399),
                size: 19,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Security Questions',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '3 REQUIRED',
                style: TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          const Text(
            'Choose three different questions and provide answers. '
            'You will need these to recover your account.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),

          ...List.generate(3, (index) {
            // Exclude questions already selected in other dropdowns
            final otherSelections = _selectedSecurityQuestions
                .asMap()
                .entries
                .where((entry) => entry.key != index)
                .map((entry) => entry.value)
                .whereType<String>()
                .toSet();

            final availableQuestions = _securityQuestionBank.entries
                .where((entry) => !otherSelections.contains(entry.key))
                .toList();

            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Question ${index + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 7),

                  DropdownButtonFormField<String>(
                    value: _selectedSecurityQuestions[index],
                    isExpanded: true,
                    dropdownColor: const Color(0xFF18352C),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                    ),
                    iconEnabledColor: Colors.white70,
                    decoration: InputDecoration(
                      hintText: 'Select a security question',
                      hintStyle: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.08),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Colors.white24),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Colors.white24),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: Color(0xFF34D399),
                        ),
                      ),
                    ),
                    items: availableQuestions.map((entry) {
                      return DropdownMenuItem<String>(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please select a question.';
                      }
                      return null;
                    },
                    onChanged: _isLoading
                        ? null
                        : (value) {
                            setState(() {
                              _selectedSecurityQuestions[index] = value;
                            });
                          },
                  ),

                  const SizedBox(height: 9),

                  TextFormField(
                    controller: _securityAnswerControllers[index],
                    enabled: !_isLoading,
                    validator: _validateSecurityAnswer,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Enter your answer',
                      hintStyle: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                      prefixIcon: const Icon(
                        Icons.edit_outlined,
                        color: Colors.white60,
                        size: 19,
                      ),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.08),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Colors.white24),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Colors.white24),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: Color(0xFF34D399),
                        ),
                      ),
                      errorStyle: const TextStyle(
                        color: Color(0xFFFF8A80),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Create account',
      subtitle: 'Join Fresh Grade AI today',
      children: [
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton(
            onPressed: _isLoading ? null : _continueWithGoogle,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF18352C),
              side: const BorderSide(color: Colors.white70),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.account_circle_outlined, size: 22),
                SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'Continue with Google',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 20),

        Row(
          children: [
            const Expanded(child: Divider(color: Colors.white30)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'OR REGISTER WITH EMAIL',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.75),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const Expanded(child: Divider(color: Colors.white30)),
          ],
        ),

        const SizedBox(height: 20),

        Form(
          key: _formKey,
          child: Column(
            children: [
              AppTextField(
                controller: _fullNameController,
                hint: 'Full name',
                icon: Icons.person_outline,
                validator: _validateName,
              ),

              const SizedBox(height: 12),

              AppTextField(
                controller: _emailController,
                hint: 'Email',
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                validator: _validateEmail,
              ),

              const SizedBox(height: 12),

              AppTextField(
                controller: _passwordController,
                hint: 'Password',
                icon: Icons.lock_outline,
                isPassword: true,
                validator: _validatePassword,
              ),

              const SizedBox(height: 10),

              _buildPasswordRequirementsCard(),

              const SizedBox(height: 12),

              AppTextField(
                controller: _confirmPasswordController,
                hint: 'Confirm password',
                icon: Icons.lock_reset,
                isPassword: true,
                validator: _validateConfirmPassword,
              ),

              const SizedBox(height: 20),

              // Three required security questions
              _buildSecurityQuestionsSection(),
            ],
          ),
        ),

        const SizedBox(height: 20),

        PrimaryButton(
          label: _isLoading ? 'Creating account...' : 'Register with Email',
          onPressed: _isLoading ? null : _register,
        ),

        const SizedBox(height: 18),

        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Naa nay account? ',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13,
              ),
            ),
            GestureDetector(
              onTap: _isLoading ? null : () => Navigator.pop(context),
              child: const Text(
                'Login',
                style: TextStyle(
                  color: Colors.white,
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
