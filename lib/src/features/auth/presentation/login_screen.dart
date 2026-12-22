// lib/src/features/auth/presentation/login_screen.dart

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../core/di/app_scope.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error_codes.dart';
import '../../../core/validation/identity_validators.dart';
import '../../../design/tokens/app_colors.dart';
import '../../../shared/widgets/hwb_logo.dart';
import '../../home/presentation/home_screen.dart';
import '../domain/user_session.dart';

/// What the app does when the session expires: asks for the password again
/// over whatever is open, instead of clearing the stack and losing, without
/// asking, a form being filled in.
///
/// If the person whose session expired ([expiredUserId]) signs in again, they
/// are back where they were, with what they had written. Another account, or a
/// password that must be changed before anything else, clears the stack to
/// Home: what is open belongs to the other session. Leaving the prompt with
/// back clears it to the login.
Future<void> reauthenticateOverCurrentScreen(
  NavigatorState navigator, {
  required String? expiredUserId,
}) async {
  final UserSession? session = await navigator.push<UserSession>(
    // No transition: the session can end with the app locked, and the lock
    // goes with it. The screen underneath would show until the login covers it.
    PageRouteBuilder<UserSession>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) =>
          const LoginScreen(showSessionExpired: true, returnsSession: true),
    ),
  );
  if (!navigator.mounted) return;
  final bool samePerson =
      session != null &&
      expiredUserId != null &&
      expiredUserId.isNotEmpty &&
      session.id == expiredUserId;
  if (samePerson && !session.mustChangePassword) return;
  unawaited(
    navigator.pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            session == null ? const LoginScreen() : const HomeScreen(),
      ),
      (Route<dynamic> route) => false,
    ),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.showSessionExpired = false,
    this.returnsSession = false,
  });

  final bool showSessionExpired;

  /// Pops with the signed-in [UserSession] instead of opening Home: the
  /// prompt of [reauthenticateOverCurrentScreen].
  final bool returnsSession;

  @visibleForTesting
  static bool? debugIsWebOverride;

  static bool get isWebPlatform => debugIsWebOverride ?? kIsWeb;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _rememberSession = true;

  @override
  void initState() {
    super.initState();
    if (widget.showSessionExpired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final s = AppStrings.of(context);
        final String? inactive = ApiErrorCode.describe(
          AppScope.of(context).authRepository.accountInactiveCode.value,
          isEs: s.isEs,
        );
        final String keptNote = s.isEs
            ? 'Los registros pendientes se conservan en este dispositivo.'
            : 'Pending records are kept on this device.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              inactive == null ? s.sessionExpired : '$inactive $keptNote',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _toggleLanguage() {
    final loc = AppLocale.of(context);
    loc.setLocale(loc.locale == 'es' ? 'en' : 'es');
  }

  void _showForgotPasswordDialog() {
    final s = AppStrings.of(context);
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          s.forgotPassword,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          s.forgotPasswordMessage,
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.textSecondary,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              s.ok,
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isWeb = LoginScreen.isWebPlatform;

    return Scaffold(
      backgroundColor: AppColors.white,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 0),
                        child: _LanguageToggle(onTap: _toggleLanguage),
                      ),
                    ),
                    const SizedBox(height: 8),
                    HwbLogo.large(),
                    const SizedBox(height: 10),
                    Text(
                      s.appName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.appSubtitleShort,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          _LabeledField(
                            label: s.emailLabel,
                            controller: _emailCtrl,
                            focusNode: _emailFocus,
                            hint: s.emailHint,
                            icon: Icons.mail_outline,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            onSubmitted: (_) => _passwordFocus.requestFocus(),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return s.emailRequired;
                              }
                              if (validateEmail(v) != null) {
                                return s.emailInvalid;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          _LabeledField(
                            label: s.passwordLabel,
                            controller: _passwordCtrl,
                            focusNode: _passwordFocus,
                            hint: s.passwordHint,
                            icon: Icons.lock_outline,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _login(),
                            suffix: IconButton(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              tooltip: _obscurePassword
                                  ? (s.isEs
                                        ? 'Mostrar contraseña'
                                        : 'Show password')
                                  : (s.isEs
                                        ? 'Ocultar contraseña'
                                        : 'Hide password'),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 20,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.isEmpty) {
                                return s.passwordRequired;
                              }
                              if (v.length < 6) {
                                return s.passwordTooShort;
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          if (!isWeb)
                            _RememberCheckbox(
                              value: _rememberSession,
                              onChanged: (v) =>
                                  setState(() => _rememberSession = v ?? true),
                              label: s.rememberSession,
                            )
                          else
                            Text(
                              s.isEs
                                  ? 'En el navegador la sesión termina al cerrar la pestaña'
                                  : 'In the browser, the session ends when closing the tab',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          TextButton(
                            onPressed: _showForgotPasswordDialog,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              minimumSize: const Size(48, 48),
                              tapTargetSize: MaterialTapTargetSize.padded,
                            ),
                            child: Text(
                              s.forgotPassword,
                              style: const TextStyle(
                                color: AppColors.primary,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Spacer(),
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: double.infinity,
                        minHeight: 50,
                      ),
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _login,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          disabledBackgroundColor: AppColors.disabled,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.white,
                                ),
                              )
                            : Text(
                                s.login,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.lock_outline,
                          size: 13,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            s.sessionEncryptedFooter,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _login() async {
    if (_isLoading) return;
    _emailFocus.unfocus();
    _passwordFocus.unfocus();
    final s = AppStrings.of(context);

    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      final UserSession session = await AppScope.of(context).authRepository
          .login(
            email: _emailCtrl.text.trim(),
            password: _passwordCtrl.text,
            rememberSession: LoginScreen.isWebPlatform
                ? false
                : _rememberSession,
          );
      if (!mounted) return;
      if (widget.returnsSession) {
        Navigator.of(context).pop(session);
        return;
      }
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.message.contains('SocketException') ||
          e.message.contains('Failed host lookup')) {
        _showNetworkErrorSnackBar(s.loginNetworkRequired);
        return;
      }

      final errorMessage = _loginErrorMessage(e, s);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
    } on SocketException {
      if (!mounted) return;
      _showNetworkErrorSnackBar(s.loginNetworkRequired);
    } on TimeoutException {
      if (!mounted) return;
      _showNetworkErrorSnackBar(s.loginNetworkRequired);
    } on http.ClientException {
      if (!mounted) return;
      _showNetworkErrorSnackBar(s.loginNetworkRequired);
    } catch (e) {
      if (!mounted) return;
      if (e.toString().contains('SocketException') ||
          e.toString().contains('Failed host lookup')) {
        _showNetworkErrorSnackBar(s.loginNetworkRequired);
      } else {
        _showNetworkErrorSnackBar(s.loginFailed);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// What a refused sign-in tells the user. Decided on the status and the
  /// backend's `code`, never on [ApiException.message]: that is English for
  /// the logs, and the 401 of a wrong password carries no code at all.
  String _loginErrorMessage(ApiException e, AppStrings s) {
    final int? status = e.statusCode;
    if (status == 429) {
      return ApiErrorCode.tooManyAttempts(e.retryAfter, isEs: s.isEs);
    }
    final String? known = ApiErrorCode.describe(e.code, isEs: s.isEs);
    if (known != null) return known;
    if (status == null) return s.loginFailed;
    if (status == 401) return s.loginWrongCredentials;
    // The client follows no redirect, and a 2xx only fails when its body is
    // not the API's JSON: a captive portal answered (511 is its own status).
    if ((status >= 200 && status < 400) || status == 511) {
      return s.loginCaptivePortal;
    }
    if (status >= 500) return s.loginServerUnavailable;
    return s.loginFailed;
  }

  void _showNetworkErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.icon,
    this.keyboardType = TextInputType.text,
    this.obscureText = false,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
    this.suffix,
    this.validator,
  });

  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final IconData icon;
  final TextInputType keyboardType;
  final bool obscureText;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: 0.6,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: label,
          child: TextFormField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: keyboardType,
            obscureText: obscureText,
            textInputAction: textInputAction,
            onFieldSubmitted: onSubmitted,
            validator: validator,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
              prefixIcon: Icon(icon, size: 20, color: AppColors.textSecondary),
              suffixIcon: suffix,
              filled: true,
              fillColor: const Color(0xFFF7F8FA),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(
                  color: Color(0xFFE3E5EA),
                  width: 1.2,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(
                  color: AppColors.primary,
                  width: 1.5,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.red.shade400, width: 1.2),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.red.shade600, width: 1.5),
              ),
              errorStyle: TextStyle(
                fontSize: 11,
                color: Colors.red.shade600,
                height: 1.3,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RememberCheckbox extends StatelessWidget {
  const _RememberCheckbox({
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final bool value;
  final ValueChanged<bool?> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: value,
              onChanged: onChanged,
              activeColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageToggle extends StatelessWidget {
  const _LanguageToggle({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isEs = AppLocale.of(context).locale == 'es';
    return Semantics(
      button: true,
      label: isEs ? 'Cambiar idioma a inglés' : 'Switch language to Spanish',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F3F6),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LangPill(label: 'ES', selected: isEs),
                  _LangPill(label: 'EN', selected: !isEs),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LangPill extends StatelessWidget {
  const _LangPill({required this.label, required this.selected});
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: selected ? AppColors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 200),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: selected ? AppColors.white : AppColors.textSecondary,
        ),
        child: Text(label),
      ),
    );
  }
}
