import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/backend_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/responsive.dart';
import '../home_screen.dart';
import 'login_screen.dart';

class EmailVerificationScreen extends StatefulWidget {
  final String email;
  final String name;
  final String login;
  final String password;
  final String displayId;
  final String phone;

  const EmailVerificationScreen({
    super.key,
    required this.email,
    required this.name,
    required this.login,
    required this.password,
    this.displayId = '',
    this.phone = '',
  });

  @override
  State<EmailVerificationScreen> createState() => _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  final List<TextEditingController> _codeControllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _codeFocusNodes =
      List.generate(6, (_) => FocusNode());

  Timer? _countdownTimer;
  Timer? _resendTimer;
  int _remainingSeconds = 1800; // 30 min
  int _resendCooldown = 0;
  bool _loading = false;
  bool _sending = false;
  String? _error;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _startCountdown();
    _sendInitialCode();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _resendTimer?.cancel();
    for (final c in _codeControllers) {
      c.dispose();
    }
    for (final f in _codeFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _startCountdown() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds <= 0) {
        timer.cancel();
        return;
      }
      setState(() => _remainingSeconds--);
    });
  }

  void _startResendCooldown() {
    _resendCooldown = 60;
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCooldown <= 0) {
        timer.cancel();
        return;
      }
      setState(() => _resendCooldown--);
    });
  }

  String get _formattedTime {
    final m = _remainingSeconds ~/ 60;
    final s = _remainingSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  bool get _isTimerUrgent => _remainingSeconds < 300;

  Future<void> _sendInitialCode() async {
    setState(() => _sending = true);
    try {
      await BackendService.sendVerification({
        'email': widget.email,
        'name': widget.name,
        'login': widget.login,
        'password': widget.password,
        'displayId': widget.displayId,
        'phone': widget.phone,
      });
      if (mounted) {
        setState(() {
          _successMessage = 'Code envoyé à ${widget.email}';
        });
        _startResendCooldown();
      }
    } catch (e) {
      if (mounted) {
        String msg;
        if (e is BackendException) {
          if (e.statusCode == 409) msg = 'Cet email est déjà associé à un compte';
          else if (e.statusCode == 429) msg = 'Envoi trop rapide. Patientez avant de redemander un code.';
          else msg = e.message;
        } else {
          msg = 'Impossible de contacter le serveur. Vérifiez que le backend est lancé.';
        }
        debugPrint('[VERIFY] _sendInitialCode error: $e');
        setState(() => _error = msg);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _resendCode() async {
    if (_resendCooldown > 0) return;
    setState(() {
      _sending = true;
      _error = null;
      _successMessage = null;
    });
    try {
      await BackendService.resendCode(widget.email);
      if (mounted) {
        _remainingSeconds = 1800;
        if (_countdownTimer == null || !_countdownTimer!.isActive) {
          _startCountdown();
        }
        setState(() {
          _successMessage = 'Nouveau code envoyé';
        });
        _startResendCooldown();
      }
    } catch (e) {
      if (mounted) {
        String msg = 'Impossible de renvoyer le code';
        if (e is BackendException) msg = e.message;
        setState(() => _error = msg);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _verifyCode() async {
    final code = _codeControllers.map((c) => c.text).join();
    if (code.length != 6) {
      setState(() => _error = 'Entrez les 6 chiffres du code');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _successMessage = null;
    });
    try {
      await BackendService.verifyEmail(widget.email, code);
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final loginErr = await auth.login(widget.login, widget.password);
      if (!mounted) return;
      if (loginErr == null) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      } else {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (e is BackendException) {
        if (e.statusCode == 403) {
          setState(() => _error = 'Code expiré ou trop de tentatives. Demandez un nouveau code.');
        } else if (e.statusCode == 400) {
          setState(() => _error = e.message);
        } else {
          setState(() => _error = e.message);
        }
      } else {
        setState(() => _error = 'Erreur de vérification');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onCodeChanged(int index, String value) {
    if (value.length == 1 && index < 5) {
      _codeFocusNodes[index + 1].requestFocus();
    }
    if (value.isEmpty && index > 0) {
      _codeFocusNodes[index - 1].requestFocus();
    }
    if (_codeControllers.every((c) => c.text.length == 1)) {
      _verifyCode();
    }
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vérification email'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.mark_email_unread_rounded,
                    size: 48,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Vérifiez votre email',
                  style: TextStyle(
                    fontSize: context.fontSizeXl,
                    fontWeight: FontWeight.bold,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Un code à 6 chiffres a été envoyé à',
                  style: TextStyle(
                    fontSize: context.fontSizeSm,
                    color: onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.email,
                  style: TextStyle(
                    fontSize: context.fontSizeMd,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 32),

                // Timer
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: _isTimerUrgent
                        ? AppColors.error.withValues(alpha: 0.1)
                        : AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_rounded,
                        size: 20,
                        color: _isTimerUrgent ? AppColors.error : AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _remainingSeconds > 0 ? _formattedTime : 'Code expiré',
                        style: TextStyle(
                          fontSize: context.fontSizeLg,
                          fontWeight: FontWeight.bold,
                          color: _isTimerUrgent ? AppColors.error : AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Code input
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(6, (i) {
                    return Container(
                      width: 48,
                      height: 56,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      child: TextField(
                        controller: _codeControllers[i],
                        focusNode: _codeFocusNodes[i],
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        maxLength: 1,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: InputDecoration(
                          counterText: '',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: _codeControllers[i].text.isNotEmpty
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.primary,
                              width: 2,
                            ),
                          ),
                          filled: true,
                          fillColor: _codeControllers[i].text.isNotEmpty
                              ? AppColors.primary.withValues(alpha: 0.05)
                              : Colors.white,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (v) => _onCodeChanged(i, v),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 16),

                // Error
                if (_error != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(color: AppColors.error, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Success
                if (_successMessage != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, color: AppColors.success, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _successMessage!,
                            style: const TextStyle(color: AppColors.success, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 24),

                // Verify button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _verifyCode,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Vérifier',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                  ),
                ),
                const SizedBox(height: 16),

                // Resend button
                TextButton(
                  onPressed: (_resendCooldown > 0 || _sending) ? null : _resendCode,
                  child: Text(
                    _resendCooldown > 0
                        ? 'Renvoyer le code dans ${_resendCooldown}s'
                        : _sending
                            ? 'Envoi en cours...'
                            : 'Renvoyer le code',
                    style: TextStyle(
                      color: _resendCooldown > 0
                          ? onSurface.withValues(alpha: 0.4)
                          : AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Le code expire dans 30 minutes',
                  style: TextStyle(
                    fontSize: 12,
                    color: onSurface.withValues(alpha: 0.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
