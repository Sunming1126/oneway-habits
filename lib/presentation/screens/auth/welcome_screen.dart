import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../data/services/session_service.dart';
import '../../widgets/google_logo_icon.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _inviteCtrl = TextEditingController();
  bool _isRegister = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _pwCtrl.dispose();
    _nameCtrl.dispose();
    _inviteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final email = _emailCtrl.text.trim();
    final pw = _pwCtrl.text;
    if (email.isEmpty || pw.isEmpty) {
      setState(() => _error = l10n.fillAllFields);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_isRegister) {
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
        );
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
                        _isRegister ? l10n.createAccount : l10n.welcomeBack,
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
                      if (_isRegister) ...[
                        TextField(
                          controller: _nameCtrl,
                          onChanged: (_) => setState(() => _error = null),
                          decoration: InputDecoration(hintText: l10n.username),
                          style: const TextStyle(fontSize: 15),
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _emailCtrl,
                        onChanged: (_) => setState(() => _error = null),
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(hintText: l10n.email),
                        style: const TextStyle(fontSize: 15),
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _pwCtrl,
                        onChanged: (_) => setState(() => _error = null),
                        obscureText: true,
                        decoration: InputDecoration(hintText: l10n.password),
                        style: const TextStyle(fontSize: 15),
                        textInputAction: _isRegister
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onSubmitted: _isRegister ? null : (_) => _submit(),
                      ),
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
                                  _isRegister
                                      ? l10n.createAccount
                                      : l10n.signIn,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Google Sign-In button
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
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => setState(() {
                          _isRegister = !_isRegister;
                          _error = null;
                        }),
                        child: Text(
                          _isRegister
                              ? l10n.alreadyHaveAccountSignIn
                              : l10n.noAccountSignUp,
                          style: TextStyle(color: AppColors.accent),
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
