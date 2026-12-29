import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../services/biometric_auth_service.dart';
import '../../widgets/widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.authController,
  });

  final AuthController authController;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _loginNameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _loginNameFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  final _togglePasswordFocusNode = FocusNode(skipTraversal: true);

  bool _obscurePassword = true;
  bool _showApiInfo = false;
  bool _biometricAvailable = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _checkBiometric();
  }

  Future<void> _checkBiometric() async {
    final enabled = await BiometricAuthService.isEnabled();
    if (!mounted) return;
    if (enabled) {
      setState(() => _biometricAvailable = true);
    }
  }

  Future<void> _loginWithBiometrics() async {
    if (widget.authController.isLoading) return;
    final session = await BiometricAuthService.authenticateAndGetSession();
    if (session == null || !mounted) return;
    setState(() => _errorMessage = null);
    try {
      await widget.authController.restoreSessionWithToken(session.token);
    } on ApiException catch (e) {
      if (!mounted) return;
      final stillEnabled = await BiometricAuthService.isEnabled();
      if (!mounted) return;
      setState(() {
        _biometricAvailable = stillEnabled;
        _errorMessage = e.isUnauthorized
            ? 'انتهت صلاحية الجلسة المحفوظة للبصمة. يرجى الدخول بكلمة المرور.'
            : e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تسجيل الدخول بالبصمة. يرجى المحاولة بكلمة المرور.',
        );
      });
    }
  }

  @override
  void dispose() {
    _loginNameController.dispose();
    _passwordController.dispose();
    _loginNameFocusNode.dispose();
    _passwordFocusNode.dispose();
    _togglePasswordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.authController.isLoading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _errorMessage = null;
    });

    try {
      await widget.authController.login(
        loginName: _loginNameController.text.trim(),
        password: _passwordController.text,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = AppErrorMessages.friendly(
          e,
          fallback:
              'حدث خطأ غير متوقع أثناء تسجيل الدخول. يرجى المحاولة مجددًا.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.authController,
      builder: (context, _) {
        final isLoading = widget.authController.isLoading;
        final sessionMessage = widget.authController.sessionMessage;

        return Scaffold(
          backgroundColor: AppTheme.surfaceBg,
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Brand header
                      Column(
                        children: [
                          const BrandLogo(
                            size: 76,
                            borderRadius: 20,
                            elevated: true,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            AppConfig.appTitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'نظام الإدارة المالية المتكامل للمقاولات والمستخلصات والعهد',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Session expired warning (401)
                      if (sessionMessage != null && sessionMessage.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.warningColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppTheme.warningColor.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.lock_clock_outlined,
                                color: AppTheme.warningColor,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  sessionMessage,
                                  style: const TextStyle(
                                    color: AppTheme.warningColor,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'إغلاق',
                                onPressed: widget.authController.clearSessionMessage,
                                icon: const Icon(
                                  Icons.close,
                                  size: 18,
                                  color: AppTheme.warningColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Login Card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'تسجيل الدخول',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 16),

                                if (_errorMessage != null) ...[
                                  ErrorBanner(
                                    message: _errorMessage!,
                                    onDismiss: () {
                                      setState(() => _errorMessage = null);
                                    },
                                  ),
                                  const SizedBox(height: 16),
                                ],

                                TextFormField(
                                  controller: _loginNameController,
                                  focusNode: _loginNameFocusNode,
                                  enabled: !isLoading,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.username],
                                  onFieldSubmitted: (_) =>
                                      _passwordFocusNode.requestFocus(),
                                  decoration: const InputDecoration(
                                    labelText: 'اسم المستخدم',
                                    hintText: 'أدخل اسم المستخدم',
                                    prefixIcon: Icon(Icons.person_outline_rounded),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'يرجى إدخال اسم المستخدم';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 16),

                                TextFormField(
                                  controller: _passwordController,
                                  focusNode: _passwordFocusNode,
                                  enabled: !isLoading,
                                  obscureText: _obscurePassword,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [AutofillHints.password],
                                  onFieldSubmitted: (_) => _submit(),
                                  decoration: InputDecoration(
                                    labelText: 'كلمة المرور',
                                    hintText: 'أدخل كلمة المرور',
                                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                                    suffixIcon: IconButton(
                                      focusNode: _togglePasswordFocusNode,
                                      tooltip: _obscurePassword
                                          ? 'إظهار كلمة المرور'
                                          : 'إخفاء كلمة المرور',
                                      onPressed: () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                      },
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'يرجى إدخال كلمة المرور';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 22),

                                SizedBox(
                                  height: 46,
                                  child: FilledButton(
                                    onPressed: isLoading ? null : _submit,
                                    child: isLoading
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.5,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Text(
                                            'دخول',
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                  ),
                                ),
                                if (_biometricAvailable) ...[
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    height: 44,
                                    child: OutlinedButton.icon(
                                      onPressed: isLoading
                                          ? null
                                          : _loginWithBiometrics,
                                      icon: const Icon(
                                        Icons.fingerprint_rounded,
                                        size: 22,
                                      ),
                                      label: const Text(
                                        'الدخول بالبصمة / الوجه',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Collapsible read-only API Base URL info
                      Center(
                        child: TextButton.icon(
                          onPressed: () {
                            setState(() => _showApiInfo = !_showApiInfo);
                          },
                          icon: Icon(
                            _showApiInfo
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.dns_outlined,
                            size: 18,
                          ),
                          label: Text(
                            _showApiInfo ? 'إخفاء معلومات الخادم' : 'معلومات الاتصال بالخادم',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      if (_showApiInfo)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'عنوان واجهة البرمجة (API Base URL):',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: SelectableText(
                                  AppConfig.apiBaseUrl,
                                  style: AppTypography.code(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 20),
                      const Text(
                        'بنيان المالي • الإصدار 1.0.0',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
