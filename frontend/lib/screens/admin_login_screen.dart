import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/ginata_theme.dart';
import 'login_screen.dart';

/// Dedicated sign-in for platform administrators.
///
/// Unlike the host login this only accepts accounts flagged `is_super_admin`,
/// then verifies the freshly issued token against `/admin/session` before the
/// host app switches to the Super Admin console.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({
    super.key,
    required this.onLoginSuccess,
    this.onBackToHost,
    this.onGoogleSignIn,
    this.loginMessage,
  });

  final VoidCallback onLoginSuccess;
  final VoidCallback? onBackToHost;
  final Future<String?> Function()? onGoogleSignIn;
  final String? loginMessage;

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;
  bool _googleLoading = false;

  Future<void> _signInWithGoogle() async {
    setState(() {
      _googleLoading = true;
      _error = null;
    });
    try {
      final message = await widget.onGoogleSignIn?.call();
      if (mounted) setState(() => _error = message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not open Google sign-in. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _email.text = 'ginata.app@gmail.com';
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return 'Enter your email address.';
    if (!email.contains('@') || !email.contains('.')) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if ((value ?? '').isEmpty) return 'Enter your password.';
    return null;
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await AuthService.login(
        _email.text.trim(),
        _password.text,
      );
      if (!mounted) return;
      if (response['success'] != true) {
        setState(() {
          _error =
              response['message']?.toString() ?? 'Invalid email or password.';
        });
        return;
      }
      if (response['verification_required'] == true) {
        setState(() {
          _error =
              'Confirm your email address before signing in to the Super Admin console.';
        });
        return;
      }
      final isSuperAdmin = await AuthService.isSuperAdmin();
      if (!mounted) return;
      if (!isSuperAdmin) {
        await AuthService.logout();
        if (!mounted) return;
        setState(() {
          _error = 'This account does not have Super Admin access.';
        });
        return;
      }
      try {
        final session = await ApiService.fetchAdminSession();
        if (!mounted) return;
        if (session['is_super_admin'] != true) {
          await AuthService.logout();
          if (!mounted) return;
          setState(() {
            _error = 'This account does not have Super Admin access.';
          });
          return;
        }
      } on ApiException catch (error) {
        if (error.statusCode == 401 || error.statusCode == 403) {
          await AuthService.logout();
          if (!mounted) return;
          setState(() {
            _error = 'This account does not have Super Admin access.';
          });
          return;
        }
        rethrow;
      }
      if (!mounted) return;
      widget.onLoginSuccess();
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceAll('Exception: ', '').trim();
      setState(() {
        _error = message.isEmpty
            ? 'Could not verify your Super Admin session. Please try again.'
            : message;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _backToHost() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    widget.onBackToHost?.call();
  }

  Future<void> _showPasswordReset() async {
    final resetEmail = await showDialog<String>(
      context: context,
      builder: (_) => PasswordResetDialog(initialEmail: _email.text.trim()),
    );
    if (!mounted || resetEmail == null) return;
    setState(() {
      _email.text = resetEmail;
      _password.clear();
      _error = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Password updated. Sign in with your new password.'),
        backgroundColor: GinataColors.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GinataColors.backgroundOf(context),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 56).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 430),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _brandHeader(),
                        const SizedBox(height: 22),
                        _formCard(),
                        const SizedBox(height: 12),
                        TextButton.icon(
                          onPressed: _loading ? null : _backToHost,
                          icon: const Icon(Icons.arrow_back, size: 16),
                          label: const Text('Back to host sign in'),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'All administrator actions are audit-logged.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9.5,
                            color: GinataColors.textMutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _brandHeader() {
    return Column(
      children: [
        Container(
          width: 62,
          height: 62,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [GinataColors.primary, Color(0xFF0B4A3C)],
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: GinataColors.primaryOf(context).withValues(alpha: 0.18),
                blurRadius: 22,
                offset: const Offset(0, 9),
              ),
            ],
          ),
          child: const Icon(
            Icons.admin_panel_settings_outlined,
            color: GinataColors.brassGold,
            size: 32,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Ginata Super Admin',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: GinataColors.primaryOf(context),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Platform operations console',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: GinataColors.textSecondaryOf(context),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: GinataColors.secondaryContainer.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shield_outlined,
                size: 13,
                color: GinataColors.primaryOf(context),
              ),
              SizedBox(width: 5),
              Flexible(
                child: Text(
                  'Authorised platform administrators only',
                  textAlign: TextAlign.center,
                  softWrap: true,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _formCard() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
        boxShadow: [
          BoxShadow(
            color: GinataColors.primaryOf(context).withValues(alpha: 0.06),
            blurRadius: 42,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.onGoogleSignIn != null) ...[
                FilledButton.icon(
                  onPressed: _loading || _googleLoading
                      ? null
                      : _signInWithGoogle,
                  icon: const Icon(Icons.login_rounded),
                  label: Text(
                    _googleLoading ? 'Opening Google…' : 'Continue with Google',
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text(
                'Administrator sign in',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: GinataColors.primaryOf(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Use the credentials for a Super Admin account.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.45,
                  color: GinataColors.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _email,
                enabled: !_loading,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                validator: _validateEmail,
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  prefixIcon: Icon(Icons.mail_outline, size: 19),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !_loading,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                validator: _validatePassword,
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline, size: 19),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Show password'
                        : 'Hide password',
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 19,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _loading ? null : _showPasswordReset,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: GinataColors.primaryOf(context),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('Forgot password?'),
                ),
              ),
              if ((_error ?? widget.loginMessage) != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: GinataColors.errorContainer,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: GinataColors.alertTerracotta.withValues(
                        alpha: 0.25,
                      ),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 16,
                        color: GinataColors.alertTerracotta,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          (_error ?? widget.loginMessage)!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            height: 1.4,
                            color: GinataColors.alertTerracotta,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: GinataColors.primaryOf(context),
                    foregroundColor: GinataColors.onPrimaryOf(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _loading || _googleLoading ? null : _submit,
                  child: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Sign in to console',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
