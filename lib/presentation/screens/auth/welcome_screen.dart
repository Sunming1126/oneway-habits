import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../data/services/session_service.dart';
import '../../widgets/google_logo_icon.dart';

enum _EmailAuthMode { codeLogin, passwordLogin, register, resetPassword }

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _confirmPwCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _inviteCtrl = TextEditingController();
  _EmailAuthMode _mode = _EmailAuthMode.codeLogin;
  bool _loading = false;
  String? _error;
  String? _info;
  bool _codeSent = false;

  bool get _isRegister => _mode == _EmailAuthMode.register;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _pwCtrl.dispose();
    _confirmPwCtrl.dispose();
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _inviteCtrl.dispose();
    super.dispose();
  }

  bool _needsCode(_EmailAuthMode value) =>
      value == _EmailAuthMode.codeLogin ||
      value == _EmailAuthMode.register ||
      value == _EmailAuthMode.resetPassword;

  bool _needsPassword(_EmailAuthMode value) =>
      value == _EmailAuthMode.passwordLogin ||
      value == _EmailAuthMode.register ||
      value == _EmailAuthMode.resetPassword;

  bool _needsConfirmPassword(_EmailAuthMode value) =>
      value == _EmailAuthMode.register || value == _EmailAuthMode.resetPassword;

  String _codePurpose(_EmailAuthMode value) {
    return switch (value) {
      _EmailAuthMode.register => 'register',
      _EmailAuthMode.resetPassword => 'reset_password',
      _ => 'login',
    };
  }

  String _title(BuildContext context) {
    final l10n = context.l10n;
    return switch (_mode) {
      _EmailAuthMode.codeLogin => l10n.emailCodeLogin,
      _EmailAuthMode.passwordLogin => l10n.emailPasswordLogin,
      _EmailAuthMode.register => l10n.createAccount,
      _EmailAuthMode.resetPassword => l10n.resetPassword,
    };
  }

  String _primaryLabel(BuildContext context) {
    final l10n = context.l10n;
    return switch (_mode) {
      _EmailAuthMode.codeLogin => l10n.loginWithCode,
      _EmailAuthMode.passwordLogin => l10n.signIn,
      _EmailAuthMode.register => l10n.createAccount,
      _EmailAuthMode.resetPassword => l10n.resetPassword,
    };
  }

  void _switchMode(_EmailAuthMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
      _info = null;
      _codeSent = false;
    });
  }

  Future<void> _sendCode() async {
    final l10n = context.l10n;
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      setState(() => _error = l10n.fillAllFields);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      final result = await SessionService.instance.sendEmailCode(
        email,
        purpose: _codePurpose(_mode),
      );
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _info = result.debugCode == null
            ? l10n.verificationCodeSent
            : l10n.verificationCodeSentDebug(result.debugCode!);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final email = _emailCtrl.text.trim();
    final pw = _pwCtrl.text;
    final confirmPw = _confirmPwCtrl.text;
    final code = _codeCtrl.text.trim();
    if (email.isEmpty || (_needsPassword(_mode) && pw.isEmpty)) {
      setState(() => _error = l10n.fillAllFields);
      return;
    }
    if (_needsCode(_mode) && code.isEmpty) {
      setState(() => _error = l10n.enterVerificationCode);
      return;
    }
    if (_needsConfirmPassword(_mode) &&
        (confirmPw.isEmpty || pw != confirmPw)) {
      setState(() => _error = l10n.passwordsDoNotMatch);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      if (_mode == _EmailAuthMode.register) {
        final name = _nameCtrl.text.trim();
        if (name.isEmpty) {
          setState(() {
            _error = l10n.enterUsername;
            _loading = false;
          });
          return;
        }
        final invite = _inviteCtrl.text.trim();
        await SessionService.instance.register(
          email,
          pw,
          name,
          inviteCode: invite,
          emailCode: code,
        );
      } else if (_mode == _EmailAuthMode.codeLogin) {
        await SessionService.instance.loginWithEmailCode(email, code);
      } else if (_mode == _EmailAuthMode.resetPassword) {
        await SessionService.instance.resetPassword(email, code, pw);
      } else {
        await SessionService.instance.login(email, pw);
      }
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacementNamed('/main', arguments: {'isLoggedIn': true});
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      await SessionService.instance.loginWithGoogle();
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacementNamed('/main', arguments: {'isLoggedIn': true});
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _signInWithApple() async {
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      await SessionService.instance.loginWithApple();
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacementNamed('/main', arguments: {'isLoggedIn': true});
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _skip() {
    Navigator.of(
      context,
    ).pushReplacementNamed('/main', arguments: {'isLoggedIn': false});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final top = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(gradient: AppColors.backgroundGradient),
            ),
          ),
          Positioned(
            top: -60,
            left: 0,
            right: 0,
            height: 320,
            child: Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.topCenter,
                  radius: 0.9,
                  colors: [Color(0x55EDE6FA), Colors.transparent],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -40,
            right: -40,
            width: 260,
            height: 260,
            child: Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  colors: [Color(0x50F5E2D8), Colors.transparent],
                ),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(28, top + 40, 28, 40),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - top - 80,
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 20),
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [AppColors.accent, AppColors.accentPurple],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.accent.withValues(alpha: 0.35),
                              blurRadius: 28,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.mic_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        _title(context),
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: AppColors.fg,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _isRegister ? l10n.joinSubtitle : l10n.signInSubtitle,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 28),
                      if (_mode == _EmailAuthMode.codeLogin ||
                          _mode == _EmailAuthMode.passwordLogin) ...[
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.62),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _AuthModeButton(
                                  label: l10n.loginWithCode,
                                  selected: _mode == _EmailAuthMode.codeLogin,
                                  onTap: () =>
                                      _switchMode(_EmailAuthMode.codeLogin),
                                ),
                              ),
                              Expanded(
                                child: _AuthModeButton(
                                  label: l10n.loginWithPassword,
                                  selected:
                                      _mode == _EmailAuthMode.passwordLogin,
                                  onTap: () =>
                                      _switchMode(_EmailAuthMode.passwordLogin),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (_isRegister) ...[
                        TextField(
                          controller: _nameCtrl,
                          onChanged: (_) => setState(() {
                            _error = null;
                            _info = null;
                          }),
                          decoration: InputDecoration(hintText: l10n.username),
                          style: const TextStyle(fontSize: 15),
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _emailCtrl,
                        onChanged: (_) => setState(() {
                          _error = null;
                          _info = null;
                        }),
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(hintText: l10n.email),
                        style: const TextStyle(fontSize: 15),
                        textInputAction: TextInputAction.next,
                      ),
                      if (_needsCode(_mode)) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _codeCtrl,
                                onChanged: (_) => setState(() {
                                  _error = null;
                                  _info = null;
                                }),
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  hintText: l10n.verificationCode,
                                ),
                                style: const TextStyle(fontSize: 15),
                                textInputAction: TextInputAction.next,
                              ),
                            ),
                            const SizedBox(width: 10),
                            TextButton(
                              onPressed: _loading ? null : _sendCode,
                              child: Text(
                                _codeSent
                                    ? l10n.resendVerificationCode
                                    : l10n.sendVerificationCode,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (_needsPassword(_mode)) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _pwCtrl,
                          onChanged: (_) => setState(() => _error = null),
                          obscureText: true,
                          decoration: InputDecoration(
                            hintText: _mode == _EmailAuthMode.resetPassword
                                ? l10n.newPassword
                                : l10n.password,
                          ),
                          style: const TextStyle(fontSize: 15),
                          textInputAction: _needsConfirmPassword(_mode)
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onSubmitted: _needsConfirmPassword(_mode)
                              ? null
                              : (_) => _submit(),
                        ),
                      ],
                      if (_needsConfirmPassword(_mode)) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _confirmPwCtrl,
                          onChanged: (_) => setState(() => _error = null),
                          obscureText: true,
                          decoration: InputDecoration(
                            hintText: l10n.confirmPassword,
                          ),
                          style: const TextStyle(fontSize: 15),
                          textInputAction: _isRegister
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onSubmitted: _isRegister ? null : (_) => _submit(),
                        ),
                      ],
                      if (_isRegister) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _inviteCtrl,
                          onChanged: (_) => setState(() => _error = null),
                          decoration: InputDecoration(
                            hintText: l10n.inviteCode,
                            prefixIcon: const Icon(
                              Icons.vpn_key_outlined,
                              size: 18,
                            ),
                          ),
                          style: const TextStyle(fontSize: 15),
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                        ),
                      ],
                      if (_info != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(
                            _info!,
                            style: const TextStyle(
                              color: AppColors.accentGreen,
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: AppColors.accentRed,
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _loading ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _loading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation(
                                      Colors.white,
                                    ),
                                  ),
                                )
                              : Text(
                                  _primaryLabel(context),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                      if (_mode != _EmailAuthMode.resetPassword) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _loading ? null : _signInWithGoogle,
                            icon: const GoogleLogoIcon(),
                            label: Text(
                              _isRegister
                                  ? l10n.signUpWithGoogle
                                  : l10n.signInWithGoogle,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              side: BorderSide(color: Colors.grey.shade300),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _loading ? null : _signInWithApple,
                            icon: const Icon(Icons.apple, size: 22),
                            label: Text(
                              _isRegister
                                  ? l10n.signUpWithApple
                                  : l10n.signInWithApple,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.fg,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              side: BorderSide(color: Colors.grey.shade300),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (_mode != _EmailAuthMode.resetPassword)
                        TextButton(
                          onPressed: _loading
                              ? null
                              : () => _switchMode(
                                  _isRegister
                                      ? _EmailAuthMode.codeLogin
                                      : _EmailAuthMode.register,
                                ),
                          child: Text(
                            _isRegister
                                ? l10n.alreadyHaveAccountSignIn
                                : l10n.noAccountSignUp,
                            style: TextStyle(color: AppColors.accent),
                          ),
                        ),
                      TextButton(
                        onPressed: _loading
                            ? null
                            : () => _switchMode(
                                _mode == _EmailAuthMode.resetPassword
                                    ? _EmailAuthMode.codeLogin
                                    : _EmailAuthMode.resetPassword,
                              ),
                        child: Text(
                          _mode == _EmailAuthMode.resetPassword
                              ? l10n.backToSignIn
                              : l10n.forgotPassword,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: _skip,
                        child: Text(
                          l10n.skipForNow,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _AuthModeButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AuthModeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.muted,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
