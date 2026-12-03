// ======================================================================
// 🍃 FRESH GRADE AI - EMAIL VERIFICATION POPUP DIALOG
// File: mobile/lib/screens/verify_email_dialog.dart
// Clean, minimal, modern center modal with OTP digit styling & zero-error syntax
// ======================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import '../services/api_service.dart';

class VerifyEmailDialog extends StatefulWidget {
  final String email;

  const VerifyEmailDialog({
    super.key,
    required this.email,
  });

  @override
  State<VerifyEmailDialog> createState() => _VerifyEmailDialogState();
}

class _VerifyEmailDialogState extends State<VerifyEmailDialog> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();

  // Fresh Grade AI Theme Tokens
  static const Color _primary = Color(0xFF064E3B); // Deep Forest Green
  static const Color _accentMint = Color(0xFF10B981); // Emerald Mint
  static const Color _mintContainer = Color(0xFFD1FAE5);
  static const Color _mintSoftBg = Color(0xFFECFDF5);
  static const Color _mintBorder = Color(0xFFA7F3D0);
  static const Color _textHeadline = Color(0xFF0F172A);
  static const Color _textMuted = Color(0xFF64748B);
  static const Color _bgSurface = Color(0xFFF8FAFC);
  static const Color _errorRed = Color(0xFFDC2626);
  static const Color _errorBg = Color(0xFFFEF2F2);
  static const Color _errorBorder = Color(0xFFFECACA);

  bool _loading = false;
  bool _resending = false;
  String? _error;
  String? _success;
  int _resendCooldown = 60;
  Timer? _cooldownTimer;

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
        if (_resendCooldown > 0) _resendCooldown--;
      });
      if (_resendCooldown == 0) timer.cancel();
    });
  }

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
        setState(() => _error = result['message']?.toString() ?? 'Verification code is invalid or expired.');
        return;
      }

      setState(() {
        _success = result['message']?.toString() ?? 'Email verified successfully!';
      });
      await Future.delayed(const Duration(milliseconds: 600));
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not connect to the server. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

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
        setState(() => _error = result['message']?.toString() ?? 'Could not resend the code.');
        return;
      }

      setState(() {
        _success = result['message']?.toString() ?? 'A new 6-digit code has been sent to your email.';
        _codeController.clear();
      });
      _startCooldown();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not resend the code. Please try again.');
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      elevation: 0,
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.12),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(26, 20, 26, 26),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top close button
                  Align(
                    alignment: Alignment.topRight,
                    child: IconButton(
                      tooltip: 'Close',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: (_loading || _resending) ? null : () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.close_rounded, size: 20, color: _textMuted),
                    ),
                  ),

                  // Brand Nature Badge Icon
                  Center(
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: _mintContainer,
                        shape: BoxShape.circle,
                        border: Border.all(color: _mintBorder, width: 2),
                      ),
                      child: const Icon(Icons.mark_email_read_rounded, size: 34, color: _primary),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Headline
                  const Text(
                    'Verify Your Email',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: _textHeadline,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'We sent a 6-digit confirmation code to:',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: _textMuted, height: 1.4),
                  ),
                  const SizedBox(height: 4),

                  // Target Email Pill
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: _mintSoftBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _mintBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.mail_outline_rounded, size: 13, color: _primary),
                          const SizedBox(width: 6),
                          Text(
                            widget.email,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: _primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Modern Formatted OTP Input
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
                      fillColor: _bgSurface,
                      prefixIcon: const Icon(Icons.lock_clock_outlined, color: _accentMint, size: 20),
                      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0), width: 1.2),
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
                    validator: (v) {
                      final code = v?.trim() ?? '';
                      if (code.isEmpty) return 'Please enter the 6-digit code.';
                      if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
                        return 'Code must be exactly 6 digits.';
                      }
                      return null;
                    },
                    onFieldSubmitted: (_) => _verifyCode(),
                  ),

                  // Notifications (Error / Success)
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _statusPill(_error!, isError: true),
                  ],
                  if (_success != null) ...[
                    const SizedBox(height: 12),
                    _statusPill(_success!, isError: false),
                  ],

                  const SizedBox(height: 18),

                  // Primary Verify Button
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
                              'Verify Email Code',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                            ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Resend Action
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        "Didn't receive the email? ",
                        style: TextStyle(color: _textMuted, fontSize: 12.5),
                      ),
                      GestureDetector(
                        onTap: (_loading || _resending || _resendCooldown > 0) ? null : _resendCode,
                        child: _resending
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 1.8, color: _primary),
                              )
                            : Text(
                                _resendCooldown > 0
                                    ? 'Resend (${_resendCooldown}s)'
                                    : 'Resend code',
                                style: TextStyle(
                                  color: _resendCooldown > 0 ? _textMuted : _primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Code expires in 5 minutes. Check inbox & spam folder.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusPill(String msg, {required bool isError}) {
    final bgColor = isError ? _errorBg : _mintSoftBg;
    final borderColor = isError ? _errorBorder : _mintBorder;
    final textColor = isError ? _errorRed : _primary;
    final icon = isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
              msg,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textColor),
            ),
          ),
        ],
      ),
    );
  }
}
