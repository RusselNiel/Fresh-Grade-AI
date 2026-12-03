// ======================================================================
// 🍃 FRESH GRADE AI - EMAIL VERIFICATION FULL PAGE / SCREEN
// File: mobile/lib/screens/verify_email_screen.dart
// Responsive, simple, elegant standalone screen for Mobile & Web views
// ======================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import '../services/api_service.dart';

class VerifyEmailScreen extends StatefulWidget {
  final String email;

  const VerifyEmailScreen({
    super.key,
    required this.email,
  });

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();

  bool _loading = false;
  bool _resending = false;

  String? _error;
  String? _success;

  int _resendCooldown = 60;
  Timer? _cooldownTimer;

  // AgriTech Precision Theme Tokens
  static const Color _primary = Color(0xFF064E3B); // Deep Forest Green
  static const Color _accentMint = Color(0xFF10B981); // Emerald Mint
  static const Color _mintContainer = Color(0xFFD1FAE5);
  static const Color _mintSoftBg = Color(0xFFECFDF5);
  static const Color _mintBorder = Color(0xFFA7F3D0);
  static const Color _bgSurface = Color(0xFFF4F6F4); // Crisp organic off-white
  static const Color _textHeadline = Color(0xFF0F172A);
  static const Color _textMuted = Color(0xFF64748B);
  static const Color _borderLight = Color(0xFFE2E8F0);
  static const Color _errorRed = Color(0xFFDC2626);
  static const Color _errorBg = Color(0xFFFEF2F2);
  static const Color _errorBorder = Color(0xFFFECACA);

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    _resendCooldown = 60;

    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      setState(() {
        _resendCooldown = _resendCooldown > 0 ? _resendCooldown - 1 : 0;
      });

      if (_resendCooldown == 0) {
        timer.cancel();
      }
    });
  }

  // ============================================================
  // VERIFY EMAIL
  // ============================================================
  Future<void> _verifyCode() async {
    if (_loading || _resending) return;

    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
      _success = null;
    });

    try {
      final result = await ApiService.verifyEmail(
        email: widget.email,
        code: _codeController.text.trim(),
      );

      if (!mounted) return;

      if (result['status']?.toString() == 'error') {
        setState(() {
          _error = result['message']?.toString() ?? 'Verification code is invalid or expired.';
          _success = null;
        });
        return;
      }

      setState(() {
        _success = result['message']?.toString() ??
            'Your email has been verified successfully!';
        _error = null;
      });

      await Future.delayed(const Duration(milliseconds: 650));

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _success = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not connect to the server. Please try again.';
        _success = null;
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // ============================================================
  // RESEND OTP
  // ============================================================
  Future<void> _resendCode() async {
    if (_loading || _resending || _resendCooldown > 0) return;

    setState(() {
      _resending = true;
      _error = null;
      _success = null;
    });

    try {
      final result = await ApiService.resendOTP(email: widget.email);

      if (!mounted) return;

      if (result['status']?.toString() == 'error') {
        setState(() {
          _error = result['message']?.toString() ?? 'Could not resend the code.';
          _success = null;
        });
        return;
      }

      setState(() {
        _success = result['message']?.toString() ??
            'A new verification code has been sent to your email.';
        _error = null;
        _codeController.clear();
      });

      _startCooldown();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _success = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not resend the code. Please try again.';
        _success = null;
      });
    } finally {
      if (mounted) {
        setState(() {
          _resending = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  // ============================================================
  // USER INTERFACE
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgSurface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _textHeadline, size: 22),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(false),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _mintContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.eco_rounded, color: _primary, size: 16),
            ),
            const SizedBox(width: 8),
            const Text(
              'Email Verification',
              style: TextStyle(
                color: _textHeadline,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: _borderLight),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _borderLight),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 20,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(28),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Badge Icon
                      Center(
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: _mintContainer,
                            shape: BoxShape.circle,
                            border: Border.all(color: _mintBorder, width: 2),
                          ),
                          child: const Icon(
                            Icons.mark_email_read_rounded,
                            size: 36,
                            color: _primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Headline
                      const Text(
                        'Check Your Email',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: _textHeadline,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 8),

                      const Text(
                        'Enter the 6-digit verification code sent to:',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _textMuted,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 6),

                      // Target Email Chip
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: _mintSoftBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _mintBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.mail_outline_rounded, size: 14, color: _primary),
                              const SizedBox(width: 6),
                              Text(
                                widget.email,
                                style: const TextStyle(
                                  color: _primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // 6-digit OTP Input
                      TextFormField(
                        controller: _codeController,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        maxLength: 6,
                        autofocus: true,
                        textAlign: TextAlign.center,
                        enabled: !_loading && !_resending,
                        style: const TextStyle(
                          fontSize: 26,
                          letterSpacing: 10,
                          fontWeight: FontWeight.w900,
                          color: _textHeadline,
                        ),
                        decoration: InputDecoration(
                          hintText: '• • • • • •',
                          hintStyle: const TextStyle(
                            fontSize: 20,
                            letterSpacing: 6,
                            color: Color(0xFFCBD5E1),
                          ),
                          counterText: '',
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          prefixIcon: const Icon(
                            Icons.lock_clock_outlined,
                            color: _accentMint,
                            size: 20,
                          ),
                          contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: _borderLight, width: 1.2),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: _primary, width: 2),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: _errorRed, width: 1.2),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: _errorRed, width: 2),
                          ),
                        ),
                        validator: (value) {
                          final v = value?.trim() ?? '';
                          if (v.isEmpty) {
                            return 'Please enter the 6-digit code.';
                          }
                          if (!RegExp(r'^[0-9]{6}$').hasMatch(v)) {
                            return 'Enter all 6 digits.';
                          }
                          return null;
                        },
                        onFieldSubmitted: (_) => _verifyCode(),
                      ),

                      // Error message
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        _MessageBox(message: _error!, isError: true),
                      ],

                      // Success message
                      if (_success != null) ...[
                        const SizedBox(height: 12),
                        _MessageBox(message: _success!, isError: false),
                      ],

                      const SizedBox(height: 20),

                      // Submit Button
                      SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: (_loading || _resending) ? null : _verifyCode,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _loading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Verify Email',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14.5,
                                  ),
                                ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Resend Action
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            "Didn't receive the code? ",
                            style: TextStyle(color: _textMuted, fontSize: 13),
                          ),
                          GestureDetector(
                            onTap: (_loading || _resending || _resendCooldown > 0)
                                ? null
                                : _resendCode,
                            child: _resending
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.8,
                                      color: _primary,
                                    ),
                                  )
                                : Text(
                                    _resendCooldown > 0
                                        ? 'Resend in ${_resendCooldown}s'
                                        : 'Resend',
                                    style: TextStyle(
                                      color: _resendCooldown > 0 ? _textMuted : _primary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),

                      const Text(
                        'The verification code expires in 5 minutes.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 11.5,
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
    );
  }
}

// ============================================================
// CLEAN STATUS MESSAGE BOX
// ============================================================
class _MessageBox extends StatelessWidget {
  final String message;
  final bool isError;

  const _MessageBox({
    required this.message,
    required this.isError,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isError ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5);
    final borderColor = isError ? const Color(0xFFFECACA) : const Color(0xFFA7F3D0);
    final textColor = isError ? const Color(0xFFDC2626) : const Color(0xFF064E3B);
    final icon = isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(icon, color: textColor, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: textColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
