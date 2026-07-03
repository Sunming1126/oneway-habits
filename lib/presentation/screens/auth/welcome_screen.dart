import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../data/services/quota_service.dart';
import '../../../data/services/session_service.dart';
import '../../widgets/google_logo_icon.dart';

enum _EmailAuthMode { codeLogin, passwordLogin, register, resetPassword }

enum _AuthAction { email, code, google, apple }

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
  _AuthAction? _loadingAction;
  String? _error;
  String? _info;
  bool _codeSent = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  bool get _isRegister => _mode == _EmailAuthMode.register;
  bool get _loading => _loadingAction != null;
  bool _isLoading(_AuthAction action) => _loadingAction == action;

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
      _loadingAction = _AuthAction.code;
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
        _loadingAction = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loadingAction = null;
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
      _loadingAction = _AuthAction.email;
      _error = null;
      _info = null;
    });
    try {
      if (_mode == _EmailAuthMode.register) {
        final name = _nameCtrl.text.trim();
        if (name.isEmpty) {
          setState(() {
            _error = l10n.enterUsername;
            _loadingAction = null;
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
      await _restoreSubscriptionAfterSignIn();
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacementNamed('/main', arguments: {'isLoggedIn': true});
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loadingAction = null;
      });
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _loadingAction = _AuthAction.google;
      _error = null;
      _info = null;
    });
    try {
      await SessionService.instance.loginWithGoogle();
      await _restoreSubscriptionAfterSignIn();
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacementNamed('/main', arguments: {'isLoggedIn': true});
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loadingAction = null;
      });
    }
  }

  Future<void> _signInWithApple() async {
    setState(() {
      _loadingAction = _AuthAction.apple;
      _error = null;
      _info = null;
    });
    try {
      await SessionService.instance.loginWithApple();
      await _restoreSubscriptionAfterSignIn();
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacementNamed('/main', arguments: {'isLoggedIn': true});
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loadingAction = null;
      });
    }
  }

  Future<void> _restoreSubscriptionAfterSignIn() async {
    if (!SessionService.instance.isLoggedIn) return;
    await QuotaService.instance.syncSubscriptionFromBackend();
  }

  void _skip() {
    Navigator.of(
      context,
    ).pushReplacementNamed('/main', arguments: {'isLoggedIn': false});
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: AppColors.bg,
      body: Container(
        decoration: BoxDecoration(gradient: AppColors.backgroundGradient),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(20, 18, 20, 24 + bottomInset),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 42,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildHeader(context),
                      const SizedBox(height: 22),
                      _buildAuthPanel(context),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _loading ? null : _skip,
                        child: Text(
                          context.l10n.skipForNow,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Column(
      children: [
        _buildBrandMark(),
        const SizedBox(height: 18),
        Text(
          _heroTitle(context),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w900,
            color: AppColors.fg,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _heroSubtitle(context),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            height: 1.45,
            fontWeight: FontWeight.w500,
            color: AppColors.muted,
          ),
        ),
      ],
    );
  }

  Widget _buildBrandMark() {
    return Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.accent, AppColors.accentPurple],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.28),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: const Icon(Icons.mic_rounded, color: Colors.white, size: 36),
    );
  }

  Widget _buildAuthPanel(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
        boxShadow: AppColors.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_mode != _EmailAuthMode.resetPassword) ...[
            _buildSocialButtons(context),
            const SizedBox(height: 18),
            _buildSectionDivider(context.l10n.signInWithEmail),
            const SizedBox(height: 16),
          ],
          _buildEmailForm(context),
          _buildFeedback(context),
          const SizedBox(height: 18),
          _PrimaryAuthButton(
            label: _primaryLabel(context),
            loading: _isLoading(_AuthAction.email),
            onPressed: _loading ? null : _submit,
          ),
          const SizedBox(height: 10),
          _buildAccountLinks(context),
        ],
      ),
    );
  }

  Widget _buildSocialButtons(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        _SocialAuthButton(
          label: _isRegister ? l10n.signUpWithApple : l10n.signInWithApple,
          icon: const Icon(Icons.apple_rounded, size: 24),
          loading: _isLoading(_AuthAction.apple),
          onPressed: _loading ? null : _signInWithApple,
          dark: true,
        ),
        const SizedBox(height: 10),
        _SocialAuthButton(
          label: _isRegister ? l10n.signUpWithGoogle : l10n.signInWithGoogle,
          icon: const GoogleLogoIcon(size: 20),
          loading: _isLoading(_AuthAction.google),
          onPressed: _loading ? null : _signInWithGoogle,
        ),
      ],
    );
  }

  Widget _buildSectionDivider(String label) {
    return Row(
      children: [
        const Expanded(child: Divider(color: Color(0x1F2A2528), height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const Expanded(child: Divider(color: Color(0x1F2A2528), height: 1)),
      ],
    );
  }

  Widget _buildEmailForm(BuildContext context) {
    final l10n = context.l10n;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: Column(
        key: ValueKey(_mode),
        children: [
          if (_mode == _EmailAuthMode.codeLogin ||
              _mode == _EmailAuthMode.passwordLogin) ...[
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1EDF5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _AuthModeButton(
                      label: l10n.loginWithCode,
                      selected: _mode == _EmailAuthMode.codeLogin,
                      onTap: _loading
                          ? () {}
                          : () => _switchMode(_EmailAuthMode.codeLogin),
                    ),
                  ),
                  Expanded(
                    child: _AuthModeButton(
                      label: l10n.loginWithPassword,
                      selected: _mode == _EmailAuthMode.passwordLogin,
                      onTap: _loading
                          ? () {}
                          : () => _switchMode(_EmailAuthMode.passwordLogin),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (_isRegister) ...[
            _AuthTextField(
              controller: _nameCtrl,
              hintText: l10n.username,
              icon: Icons.person_outline_rounded,
              onChanged: (_) => _clearMessages(),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
          ],
          _AuthTextField(
            controller: _emailCtrl,
            hintText: l10n.email,
            icon: Icons.alternate_email_rounded,
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) => _clearMessages(),
            textInputAction: TextInputAction.next,
          ),
          if (_needsCode(_mode)) ...[
            const SizedBox(height: 12),
            _AuthTextField(
              controller: _codeCtrl,
              hintText: l10n.verificationCode,
              icon: Icons.pin_outlined,
              keyboardType: TextInputType.number,
              onChanged: (_) => _clearMessages(),
              textInputAction: TextInputAction.next,
              suffix: _InlineActionButton(
                label: _codeSent
                    ? l10n.resendVerificationCode
                    : l10n.sendVerificationCode,
                loading: _isLoading(_AuthAction.code),
                onPressed: _loading ? null : _sendCode,
              ),
            ),
          ],
          if (_needsPassword(_mode)) ...[
            const SizedBox(height: 12),
            _AuthTextField(
              controller: _pwCtrl,
              hintText: _mode == _EmailAuthMode.resetPassword
                  ? l10n.newPassword
                  : l10n.password,
              icon: Icons.lock_outline_rounded,
              obscureText: _obscurePassword,
              onChanged: (_) => _clearMessages(),
              textInputAction: _needsConfirmPassword(_mode)
                  ? TextInputAction.next
                  : TextInputAction.done,
              onSubmitted: _needsConfirmPassword(_mode)
                  ? null
                  : (_) => _submit(),
              suffix: IconButton(
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
          ],
          if (_needsConfirmPassword(_mode)) ...[
            const SizedBox(height: 12),
            _AuthTextField(
              controller: _confirmPwCtrl,
              hintText: l10n.confirmPassword,
              icon: Icons.verified_user_outlined,
              obscureText: _obscureConfirmPassword,
              onChanged: (_) => _clearMessages(),
              textInputAction: _isRegister
                  ? TextInputAction.next
                  : TextInputAction.done,
              onSubmitted: _isRegister ? null : (_) => _submit(),
              suffix: IconButton(
                onPressed: () => setState(
                  () => _obscureConfirmPassword = !_obscureConfirmPassword,
                ),
                icon: Icon(
                  _obscureConfirmPassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
          ],
          if (_isRegister) ...[
            const SizedBox(height: 12),
            _AuthTextField(
              controller: _inviteCtrl,
              hintText: l10n.inviteCode,
              icon: Icons.vpn_key_outlined,
              onChanged: (_) => _clearMessages(),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFeedback(BuildContext context) {
    final message = _error ?? _info;
    if (message == null) return const SizedBox.shrink();
    final isError = _error != null;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: _AuthMessage(message: message, isError: isError),
    );
  }

  Widget _buildAccountLinks(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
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
              style: TextStyle(
                color: AppColors.accent,
                fontWeight: FontWeight.w700,
              ),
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
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  void _clearMessages() {
    if (_error == null && _info == null) return;
    setState(() {
      _error = null;
      _info = null;
    });
  }

  String _heroTitle(BuildContext context) {
    final l10n = context.l10n;
    return switch (_mode) {
      _EmailAuthMode.register => l10n.createAccount,
      _EmailAuthMode.resetPassword => l10n.resetPassword,
      _ => l10n.welcomeBack,
    };
  }

  String _heroSubtitle(BuildContext context) {
    final l10n = context.l10n;
    return switch (_mode) {
      _EmailAuthMode.register => l10n.joinSubtitle,
      _EmailAuthMode.resetPassword => l10n.resetPasswordSubtitle,
      _ => l10n.signInSubtitle,
    };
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

class _AuthTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final IconData icon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const _AuthTextField({
    required this.controller,
    required this.hintText,
    required this.icon,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      obscureText: obscureText,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.fg,
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: const TextStyle(
          color: AppColors.muted,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        prefixIcon: Icon(icon, size: 20, color: AppColors.muted),
        suffixIcon: suffix,
        suffixIconConstraints: const BoxConstraints(
          minWidth: 44,
          minHeight: 44,
        ),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.86),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.04)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.04)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: AppColors.accent, width: 1.4),
        ),
      ),
    );
  }
}

class _InlineActionButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;

  const _InlineActionButton({
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          foregroundColor: AppColors.accent,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
        child: loading
            ? SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.accent,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }
}

class _PrimaryAuthButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;

  const _PrimaryAuthButton({
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          disabledBackgroundColor: AppColors.accent.withValues(alpha: 0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(Colors.white),
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }
}

class _SocialAuthButton extends StatelessWidget {
  final String label;
  final Widget icon;
  final bool loading;
  final VoidCallback? onPressed;
  final bool dark;

  const _SocialAuthButton({
    required this.label,
    required this.icon,
    required this.loading,
    required this.onPressed,
    this.dark = false,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = dark ? Colors.white : AppColors.fg;
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: dark ? const Color(0xFF121214) : Colors.white,
          foregroundColor: foreground,
          disabledForegroundColor: foreground.withValues(alpha: 0.55),
          side: BorderSide(
            color: dark
                ? Colors.black.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.08),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: dark ? Colors.white : AppColors.accent,
                ),
              )
            else
              IconTheme(
                data: IconThemeData(color: foreground),
                child: icon,
              ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthMessage extends StatelessWidget {
  final String message;
  final bool isError;

  const _AuthMessage({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.accentRed : AppColors.accentGreen;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color,
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
