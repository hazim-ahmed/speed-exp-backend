import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/biometric_auth_service.dart';
import '../../services/offline_queue_service.dart';
import '../../services/saved_accounts_service.dart';
import '../../widgets/widgets.dart';
import '../offline/offline_queue_dialog.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.apiService,
    required this.authController,
  });

  final ApiService apiService;
  final AuthController authController;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  String? _errorMessage;
  String? _successMessage;

  // User management state (admin or treasury with canCreateSupervisors)
  bool _loadingUsers = false;
  String? _usersError;
  List<UserProfileModel> _users = const [];
  List<ProjectModel> _projects = const [];
  List<ContractorModel> _contractors = const [];
  final Set<int> _togglingUserIds = {};
  bool _usersLoadedOnce = false;

  // Web Push, Biometric & Backups state
  bool _webPushSupported = false;
  bool _webPushSubscribed = false;
  bool _webPushBusy = false;

  bool _biometricSupported = false;
  bool _biometricEnabled = false;
  bool _biometricBusy = false;

  bool _loadingBackups = false;
  bool _runningBackup = false;
  bool _runningAlerts = false;
  List<Map<String, dynamic>> _backups = const [];
  bool _backupsLoadedOnce = false;
  bool _switchingAccount = false;

  @override
  void initState() {
    super.initState();
    widget.authController.addListener(_handleAuthChanged);
    OfflineQueueService.forApi(widget.apiService).ensureLoaded();
    SavedAccountsService.instance.ensureLoaded();
    if (widget.authController.currentUser?.canManageSupervisors ?? false) {
      _usersLoadedOnce = true;
      _loadUsers();
    }
    if (widget.authController.currentUser?.isAdmin ?? false) {
      _backupsLoadedOnce = true;
      _loadBackups();
    }
    _initWebPush();
    _initBiometric();
  }

  void _handleAuthChanged() {
    if (!mounted) return;
    final canManage =
        widget.authController.currentUser?.canManageSupervisors ?? false;
    if (canManage && !_usersLoadedOnce && !_loadingUsers) {
      _usersLoadedOnce = true;
      _loadUsers();
    }
    final isAdmin = widget.authController.currentUser?.isAdmin ?? false;
    if (isAdmin && !_backupsLoadedOnce && !_loadingBackups) {
      _backupsLoadedOnce = true;
      _loadBackups();
    }
    setState(() {});
  }

  Future<void> _initWebPush() async {
    if (!kIsWeb) return;
    final supported = WebPushHelper.isSupported();
    final subscribed = supported ? await WebPushHelper.isSubscribed() : false;
    if (!mounted) return;
    setState(() {
      _webPushSupported = supported;
      _webPushSubscribed = subscribed;
    });
  }

  Future<void> _toggleWebPush(bool enable) async {
    if (_webPushBusy) return;
    setState(() => _webPushBusy = true);
    try {
      if (enable) {
        final keyInfo = await widget.apiService.getWebPushPublicKey();
        if (!keyInfo.enabled ||
            keyInfo.publicKey == null ||
            keyInfo.publicKey!.isEmpty) {
          throw ApiException(
            statusCode: 400,
            message: 'مفاتيح Web Push (VAPID) غير مفعّلة على الخادم.',
          );
        }
        final sub = await WebPushHelper.subscribe(keyInfo.publicKey!);
        if (!sub.ok || sub.endpoint == null || sub.p256dh == null || sub.auth == null) {
          throw ApiException(
            statusCode: 400,
            message: sub.error == 'denied'
                ? 'تم رفض إذن الإشعارات من المتصفح. يرجى السماح بالإشعارات من إعدادات الموقع.'
                : 'تعذر تفعيل إشعارات المتصفح (${sub.error ?? 'error'}).',
          );
        }
        await widget.apiService.subscribeWebPush(
          endpoint: sub.endpoint!,
          p256dh: sub.p256dh!,
          auth: sub.auth!,
        );
        if (!mounted) return;
        setState(() => _webPushSubscribed = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تفعيل إشعارات المتصفح (Web Push) بنجاح.'),
          ),
        );
      } else {
        final endpoint = await WebPushHelper.unsubscribe();
        if (endpoint != null && endpoint.isNotEmpty) {
          await widget.apiService.unsubscribeWebPush(endpoint);
        }
        if (!mounted) return;
        setState(() => _webPushSubscribed = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إيقاف إشعارات المتصفح.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.friendly(
              e,
              fallback: 'تعذر تحديث إعدادات إشعارات المتصفح.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _webPushBusy = false);
    }
  }

  Future<void> _initBiometric() async {
    if (kIsWeb) return;
    final supported = await BiometricAuthService.isDeviceSupported();
    final enabled = supported ? await BiometricAuthService.isEnabled() : false;
    if (!mounted) return;
    setState(() {
      _biometricSupported = supported;
      _biometricEnabled = enabled;
    });
  }

  Future<void> _toggleBiometric(bool enable) async {
    if (_biometricBusy) return;
    if (!enable) {
      setState(() => _biometricBusy = true);
      await BiometricAuthService.disable();
      if (!mounted) return;
      setState(() {
        _biometricEnabled = false;
        _biometricBusy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إيقاف الدخول بالبصمة.')),
      );
      return;
    }

    final loginName = widget.authController.currentUser?.loginName;
    final token = widget.apiService.client.token;
    if (loginName == null ||
        loginName.isEmpty ||
        token == null ||
        token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى تسجيل الدخول أولاً لتفعيل البصمة.'),
        ),
      );
      return;
    }

    setState(() => _biometricBusy = true);
    await BiometricAuthService.enable(
      loginName: loginName,
      token: token,
    );
    if (!mounted) return;
    setState(() {
      _biometricEnabled = true;
      _biometricBusy = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'تم تفعيل الدخول بالبصمة باستخدام جلسة مشفّرة قابلة للإبطال.',
        ),
      ),
    );
  }

  Future<void> _loadBackups() async {
    setState(() => _loadingBackups = true);
    try {
      final list = await widget.apiService.listBackups();
      if (!mounted) return;
      setState(() {
        _backups = list;
        _loadingBackups = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingBackups = false);
    }
  }

  Future<void> _runBackup() async {
    if (_runningBackup) return;
    setState(() => _runningBackup = true);
    try {
      await widget.apiService.runManualBackup();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إنشاء النسخة الاحتياطية بنجاح.')),
      );
      await _loadBackups();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.friendly(
              e,
              fallback: 'تعذر إنشاء النسخة الاحتياطية.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _runningBackup = false);
    }
  }

  Future<void> _runDueAlertsNow() async {
    if (_runningAlerts) return;
    setState(() => _runningAlerts = true);
    try {
      final res = await widget.apiService.runDueAlerts();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم فحص التنبيهات: ${res.chequesAlerted} شيك، ${res.ordersAlerted} طلبية، ${res.extractsAlerted} مستخلص.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.friendly(
              e,
              fallback: 'تعذر تشغيل فحص التنبيهات.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _runningAlerts = false);
    }
  }

  Future<void> _openEditUserDialog(UserProfileModel target) async {
    final branches = await widget.apiService.listCompanies();
    if (!mounted) return;
    final selectedBranches = target.companyIds.toSet();
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: target.fullName);
    final passCtrl = TextEditingController();
    String selectedRole = target.role;
    int? selectedContractor = target.contractorId;
    bool canCreateDisbursementOrders = target.canCreateDisbursementOrders;
    bool obscure = true;
    bool saving = false;
    String? dialogError;

    final updated = await showDialog<UserProfileModel>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> submitEditUser() async {
            if (saving) return;
            if (!(formKey.currentState?.validate() ?? false)) return;
            if (selectedBranches.isEmpty) {
              setDialogState(() {
                dialogError = 'يجب اختيار شركة واحدة على الأقل للمستخدم.';
              });
              return;
            }
            setDialogState(() {
              saving = true;
              dialogError = null;
            });
            try {
              final res = await widget.apiService.updateUser(
                target.id,
                companyIds: selectedBranches.toList(),
                fullName: nameCtrl.text.trim(),
                role: selectedRole,
                contractorId:
                    selectedRole == 'contractor' ? selectedContractor : null,
                canCreateDisbursementOrders: canCreateDisbursementOrders,
                password: passCtrl.text.isNotEmpty ? passCtrl.text : null,
              );
              if (ctx.mounted) Navigator.of(ctx).pop(res);
            } catch (e) {
              setDialogState(() {
                saving = false;
                dialogError = AppErrorMessages.friendly(
                  e,
                  fallback: 'تعذر تحديث بيانات المستخدم.',
                );
              });
            }
          }

          return KeyboardDialogScope(
            isSubmitting: saving,
            onSubmit: submitEditUser,
            onCancel: () => Navigator.of(ctx).pop(),
            child: AlertDialog(
              title: Text('تعديل المستخدم: ${target.fullName}'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('الشركات المصرّح بها'),
                        for (final branch in branches)
                          CheckboxListTile(
                            title: Text(branch.name),
                            value: selectedBranches.contains(branch.id),
                            onChanged: saving
                                ? null
                                : (enabled) => setDialogState(() {
                                      if (enabled == true) {
                                        selectedBranches.add(branch.id);
                                      } else {
                                        selectedBranches.remove(branch.id);
                                      }
                                    }),
                          ),
                        if (dialogError != null) ...[
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Theme.of(ctx).colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              dialogError!,
                              style: TextStyle(
                                color:
                                    Theme.of(ctx).colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        TextFormField(
                          controller: nameCtrl,
                          enabled: !saving,
                          decoration: const InputDecoration(
                            labelText: 'الاسم الكامل *',
                            prefixIcon: Icon(Icons.badge_outlined),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'الاسم الكامل مطلوب'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: selectedRole,
                          decoration: const InputDecoration(
                            labelText: 'الدور والصلاحية',
                            prefixIcon:
                                Icon(Icons.admin_panel_settings_outlined),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'admin',
                              child: Text('المحاسب العام (admin)'),
                            ),
                            DropdownMenuItem(
                              value: 'treasury',
                              child: Text('الصندوق (treasury)'),
                            ),
                            DropdownMenuItem(
                              value: 'supervisor',
                              child: Text('مشرف مشاريع (supervisor)'),
                            ),
                            DropdownMenuItem(
                              value: 'board_member',
                              child: Text('عضو مجلس إدارة (board_member)'),
                            ),
                            DropdownMenuItem(
                              value: 'contractor',
                              child: Text('مقاول (contractor)'),
                            ),
                            DropdownMenuItem(
                              value: 'guard',
                              child: Text('حارس مشروع (guard)'),
                            ),
                            DropdownMenuItem(
                              value: 'procurement',
                              child: Text('مسؤول المشتريات (procurement)'),
                            ),
                          ],
                          onChanged: saving
                              ? null
                              : (v) {
                                  if (v != null) {
                                    setDialogState(() => selectedRole = v);
                                  }
                                },
                        ),
                        if (selectedRole == 'contractor')
                          DropdownButtonFormField<int>(
                            isExpanded: true,
                            initialValue: selectedContractor,
                            decoration: const InputDecoration(
                              labelText: 'المقاول المرتبط',
                            ),
                            items: [
                              for (final c in _contractors)
                                DropdownMenuItem(
                                  value: c.id,
                                  child: Text(c.name),
                                ),
                              if (selectedContractor != null &&
                                  !_contractors
                                      .any((c) => c.id == selectedContractor))
                                DropdownMenuItem(
                                  value: selectedContractor,
                                  child: Text(
                                    'المقاول الحالي #$selectedContractor',
                                  ),
                                ),
                            ],
                            onChanged: saving
                                ? null
                                : (id) => setDialogState(
                                      () => selectedContractor = id,
                                    ),
                            validator: (id) =>
                                id == null ? 'اختر المقاول المرتبط' : null,
                          ),
                        const SizedBox(height: 12),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('صلاحية إنشاء أوامر الصرف'),
                          subtitle: const Text(
                            'السماح لهذا المستخدم بإصدار أوامر صرف لأي مستفيد',
                          ),
                          value: canCreateDisbursementOrders,
                          onChanged: saving
                              ? null
                              : (val) => setDialogState(
                                    () => canCreateDisbursementOrders = val,
                                  ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: passCtrl,
                          enabled: !saving,
                          obscureText: obscure,
                          onFieldSubmitted: (_) => submitEditUser(),
                          decoration: InputDecoration(
                            labelText: 'إعادة تعيين كلمة المرور (اختياري)',
                            hintText:
                                'اتركه فارغاً للإبقاء على كلمة المرور الحالية',
                            prefixIcon: const Icon(Icons.lock_reset_outlined),
                            suffixIcon: IconButton(
                              icon: Icon(
                                obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () =>
                                  setDialogState(() => obscure = !obscure),
                            ),
                          ),
                          validator: (v) {
                            if (v != null && v.isNotEmpty && v.length < 6) {
                              return 'يجب أن تكون 6 أحرف على الأقل';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('إلغاء'),
                ),
                FilledButton.icon(
                  onPressed: saving ? null : submitEditUser,
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: const Text('حفظ التعديلات'),
                ),
              ],
            ),
          );
        },
      ),
    );
    nameCtrl.dispose();
    passCtrl.dispose();

    if (updated != null && mounted) {
      setState(() {
        _users = _users.map((u) => u.id == updated.id ? updated : u).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تحديث بيانات المستخدم "${updated.fullName}" بنجاح.'),
        ),
      );
    }
  }

  Future<void> _downloadBackup(int id) async {
    try {
      final file = await widget.apiService.downloadBackup(id);
      if (kIsWeb) {
        WebFileHelper.downloadBytes(
          file.bytes,
          filename: file.filename ?? 'bunyan-backup-$id.json',
          mimeType: file.contentType,
        );
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم تجهيز ملف النسخة (${file.filename}) بحجم ${(file.bytes.length / 1024).toStringAsFixed(1)} KB',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.friendly(
              e,
              fallback: 'تعذر تنزيل النسخة الاحتياطية.',
            ),
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    widget.authController.removeListener(_handleAuthChanged);
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submitChangePassword() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final newToken = await widget.apiService.changePassword(
        currentPassword: _currentPasswordController.text,
        newPassword: _newPasswordController.text,
      );
      if (newToken != null && newToken.isNotEmpty) {
        await widget.apiService.client.setToken(newToken);
        final loginName = widget.authController.currentUser?.loginName;
        if (loginName != null && loginName.isNotEmpty) {
          await BiometricAuthService.updateTokenIfEnabled(
            loginName: loginName,
            token: newToken,
          );
        }
      }
      if (!mounted) return;
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      setState(() {
        _successMessage = 'تم تغيير كلمة المرور بنجاح';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تغيير كلمة المرور، حاول مرة أخرى',
        );
      });
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  String _roleLabel(String role) => userRoleLabel(role);

  Future<void> _loadUsers() async {
    setState(() {
      _loadingUsers = true;
      _usersError = null;
    });
    try {
      final results = await Future.wait([
        widget.apiService.listUsers(),
        widget.apiService.listProjects().catchError((_) => <ProjectModel>[]),
        widget.apiService
            .listContractors()
            .catchError((_) => <ContractorModel>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _users = results[0] as List<UserProfileModel>;
        _projects = results[1] as List<ProjectModel>;
        _contractors = results[2] as List<ContractorModel>;
        _loadingUsers = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _usersError = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل قائمة المستخدمين.',
        );
        _loadingUsers = false;
      });
    }
  }

  Future<void> _toggleUserActive(UserProfileModel target) async {
    if (_togglingUserIds.contains(target.id)) return;
    setState(() => _togglingUserIds.add(target.id));
    try {
      final updated = await widget.apiService.updateUser(
        target.id,
        isActive: !target.isActive,
      );
      if (!mounted) return;
      setState(() {
        _users = _users
            .map((u) => u.id == updated.id ? updated : u)
            .toList();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.friendly(
              e,
              fallback: 'تعذر تحديث حالة المستخدم.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _togglingUserIds.remove(target.id));
      }
    }
  }

  Future<void> _toggleCanCreateSupervisors(UserProfileModel target) async {
    if (_togglingUserIds.contains(target.id)) return;
    setState(() => _togglingUserIds.add(target.id));
    try {
      final updated = await widget.apiService.updateUser(
        target.id,
        canCreateSupervisors: !target.canCreateSupervisors,
      );
      if (!mounted) return;
      setState(() {
        _users = _users
            .map((u) => u.id == updated.id ? updated : u)
            .toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated.canCreateSupervisors
                ? 'تم تفعيل صلاحية إنشاء المشرفين لحساب "${updated.fullName}"'
                : 'تم إغلاق صلاحية إنشاء المشرفين لحساب "${updated.fullName}"',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.friendly(
              e,
              fallback: 'تعذر تحديث صلاحية إنشاء المشرفين.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _togglingUserIds.remove(target.id));
      }
    }
  }

  Future<void> _openAssignProjectsDialog(UserProfileModel target) async {
    if (_projects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد مشاريع مسجلة لتخصيصها.')),
      );
      return;
    }

    final selectedIds = target.assignedProjectIds
        .toSet()
        .intersection(_projects.map((p) => p.id).toSet());
    bool saving = false;
    String? dialogError;

    final updated = await showDialog<UserProfileModel>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> submitProjects() async {
            if (saving) return;
            setDialogState(() {
              saving = true;
              dialogError = null;
            });
            try {
              final res = await widget.apiService.updateUser(
                target.id,
                assignedProjectIds: selectedIds.toList(),
              );
              if (ctx.mounted) Navigator.of(ctx).pop(res);
            } catch (e) {
              setDialogState(() {
                dialogError = AppErrorMessages.friendly(
                  e,
                  fallback: 'تعذر حفظ المشاريع المخصصة.',
                );
                saving = false;
              });
            }
          }

          return KeyboardDialogScope(
            isSubmitting: saving,
            onSubmit: submitProjects,
            onCancel: () => Navigator.of(ctx).pop(),
            child: AlertDialog(
              title: Text('تحديد مشاريع المشرف: ${target.fullName}'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'اختر مشاريع الشركة الحالية لهذا المشرف. لن تُحذف تعييناته في الشركات الأخرى.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (dialogError != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Theme.of(ctx).colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            dialogError!,
                            style: TextStyle(
                              color: Theme.of(ctx).colorScheme.onErrorContainer,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      ..._projects.map((p) {
                        final checked = selectedIds.contains(p.id);
                        return CheckboxListTile(
                          value: checked,
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(
                            '${p.costCenterCode} - ${p.name}',
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          onChanged: saving
                              ? null
                              : (val) {
                                  setDialogState(() {
                                    if (val == true) {
                                      selectedIds.add(p.id);
                                    } else {
                                      selectedIds.remove(p.id);
                                    }
                                  });
                                },
                        );
                      }),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: saving ? null : submitProjects,
                  child: Text(saving ? 'جاري الحفظ...' : 'حفظ المشاريع'),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (updated != null && mounted) {
      setState(() {
        _users = _users
            .map((u) => u.id == updated.id ? updated : u)
            .toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم تحديث المشاريع المخصصة للمشرف "${updated.fullName}"',
          ),
        ),
      );
    }
  }

  Future<void> _openCreateUserDialog() async {
    final isAdmin = widget.authController.currentUser?.isAdmin ?? false;
    List<CompanySummary> companies = const [];
    if (isAdmin) {
      try {
        companies = await widget.apiService.listCompanies();
        if (companies.isEmpty) throw StateError('لا توجد شركات مصرّح بها.');
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppErrorMessages.friendly(
                  e,
                  fallback: 'تعذر تحميل الشركات المصرّح بها.',
                ),
              ),
            ),
          );
        }
        return;
      }
    }
    if (!mounted) return;
    final created = await showDialog<UserProfileModel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateUserDialog(
        apiService: widget.apiService,
        supervisorOnly: !isAdmin,
        companies: companies,
        projects: _projects,
        contractors: _contractors,
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAdmin
                ? 'تم إنشاء المستخدم "${created.fullName}" بنجاح'
                : 'تم إنشاء المشرف "${created.fullName}" بنجاح',
          ),
        ),
      );
      await _loadUsers();
    }
  }

  Future<void> _editCompany(CompanySummary company) async {
    final fields = <String, String?>{
      'الاسم الرسمي': company.legalName,
      'السجل التجاري': company.crNumber,
      'الرقم الضريبي': company.vatNumber,
      'العنوان': company.address,
      'الهاتف': company.phone,
    };
    const fieldIcons = <String, IconData>{
      'الاسم الرسمي': Icons.domain_rounded,
      'السجل التجاري': Icons.assignment_ind_outlined,
      'الرقم الضريبي': Icons.receipt_long_outlined,
      'العنوان': Icons.location_on_outlined,
      'الهاتف': Icons.phone_outlined,
    };
    const ltrFields = {'السجل التجاري', 'الرقم الضريبي', 'الهاتف'};

    var saving = false;
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          Future<void> saveCompany() async {
            if (saving) return;
            refresh(() {
              saving = true;
              error = null;
            });
            try {
              await widget.apiService.updateCompanyProfile(
                company.id,
                legalName: fields['الاسم الرسمي'],
                crNumber: fields['السجل التجاري'],
                vatNumber: fields['الرقم الضريبي'],
                address: fields['العنوان'],
                phone: fields['الهاتف'],
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            } catch (e) {
              if (ctx.mounted) {
                refresh(() {
                  saving = false;
                  error = AppErrorMessages.friendly(
                    e,
                    fallback: 'تعذر حفظ بيانات الشركة.',
                  );
                });
              }
            }
          }

          return KeyboardDialogScope(
            isSubmitting: saving,
            onSubmit: saveCompany,
            onCancel: () => Navigator.pop(ctx),
            child: AlertDialog(
              title: Text('بيانات الطباعة الرسمية: ${company.name}'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ActiveCompanyBanner(
                        company: company,
                        client: widget.apiService.client,
                        actionLabel:
                            'تُعتمد هذه البيانات في ترويسة السندات والمستخلصات وأوامر الصرف المطبوعة',
                      ),
                      const SizedBox(height: 12),
                      _PrintedVoucherHeaderPreview(
                        fallbackCompanyName: company.name,
                        companyCode: company.code,
                        legalName: fields['الاسم الرسمي'],
                        crNumber: fields['السجل التجاري'],
                        vatNumber: fields['الرقم الضريبي'],
                        address: fields['العنوان'],
                        phone: fields['الهاتف'],
                      ),
                      const SizedBox(height: 14),
                      if (error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.negativeContainer,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color:
                                  AppTheme.negativeColor.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            error!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.negativeColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      for (final label in fields.keys)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TextFormField(
                            enabled: !saving,
                            initialValue: fields[label],
                            textDirection: ltrFields.contains(label)
                                ? TextDirection.ltr
                                : null,
                            decoration: InputDecoration(
                              labelText: label,
                              prefixIcon: Icon(
                                fieldIcons[label] ?? Icons.info_outline,
                                size: 20,
                              ),
                            ),
                            onChanged: (value) => refresh(() {
                              fields[label] = value.trim();
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(ctx),
                  child: const Text('إلغاء'),
                ),
                FilledButton.icon(
                  onPressed: saving ? null : saveCompany,
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: Text(saving ? 'جاري الحفظ...' : 'حفظ'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (mounted && saved == true) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تحديث بيانات الشركة للطباعة.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.authController.currentUser;
    final company = widget.apiService.client.currentCompany;
    final theme = Theme.of(context);

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (user != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                child: Text(
                                  user.fullName.isNotEmpty
                                      ? user.fullName[0]
                                      : 'م',
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      user.fullName,
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      user.supervisorCode != null &&
                                              user.supervisorCode!.isNotEmpty
                                          ? 'اسم الدخول: ${user.loginName} • ${_roleLabel(user.role)} • كود: ${user.supervisorCode}'
                                          : 'اسم الدخول: ${user.loginName} • ${_roleLabel(user.role)}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'تغيير كلمة المرور',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 16),
                          if (_errorMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.errorContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  color: theme.colorScheme.onErrorContainer,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_successMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.green.shade300),
                              ),
                              child: Text(
                                _successMessage!,
                                style: TextStyle(color: Colors.green.shade900),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: _currentPasswordController,
                            obscureText: _obscureCurrent,
                            decoration: InputDecoration(
                              labelText: 'كلمة المرور الحالية',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscureCurrent
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () => setState(
                                  () => _obscureCurrent = !_obscureCurrent,
                                ),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'أدخل كلمة المرور الحالية';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _newPasswordController,
                            obscureText: _obscureNew,
                            decoration: InputDecoration(
                              labelText: 'كلمة المرور الجديدة',
                              prefixIcon: const Icon(Icons.lock_reset_outlined),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscureNew
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () => setState(
                                  () => _obscureNew = !_obscureNew,
                                ),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'أدخل كلمة المرور الجديدة';
                              }
                              if (value.length < 6) {
                                return 'يجب أن تكون 6 أحرف على الأقل';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _confirmPasswordController,
                            obscureText: _obscureConfirm,
                            decoration: InputDecoration(
                              labelText: 'تأكيد كلمة المرور الجديدة',
                              prefixIcon: const Icon(Icons.check_circle_outline),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscureConfirm
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () => setState(
                                  () => _obscureConfirm = !_obscureConfirm,
                                ),
                              ),
                            ),
                            validator: (value) {
                              if (value != _newPasswordController.text) {
                                return 'كلمتا المرور غير متطابقتين';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed:
                                _submitting ? null : _submitChangePassword,
                            icon: _submitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.save_outlined),
                            label: Text(
                              _submitting
                                  ? 'جاري الحفظ...'
                                  : 'حفظ كلمة المرور الجديدة',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (user?.isAdmin == true && company != null) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.business_outlined,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'بيانات الشركة الحالية الرسمية للطباعة',
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              FilledButton.tonalIcon(
                                onPressed: () => _editCompany(company),
                                icon:
                                    const Icon(Icons.edit_outlined, size: 18),
                                label: const Text('تعديل بيانات الطباعة'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ActiveCompanyBanner(
                            company: company,
                            client: widget.apiService.client,
                            compact: true,
                            actionLabel:
                                'تُطبع هذه الترويسة على السندات وأوامر الصرف والمستخلصات الخاصة بهذه الشركة',
                          ),
                          const SizedBox(height: 12),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _editCompany(company),
                            child: _PrintedVoucherHeaderPreview(
                              fallbackCompanyName: company.name,
                              companyCode: company.code,
                              legalName: company.legalName,
                              crNumber: company.crNumber,
                              vatNumber: company.vatNumber,
                              address: company.address,
                              phone: company.phone,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (user != null && user.canManageSupervisors) ...[
                  _buildUserManagementCard(theme, user),
                  const SizedBox(height: 16),
                ],
                _buildDeviceAndOfflineCard(theme),
                const SizedBox(height: 16),
                if (user != null && user.isAdmin) ...[
                  _buildBackupsCard(theme),
                  const SizedBox(height: 16),
                ],
                _buildSavedAccountsCard(theme, user),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => widget.authController.logout(),
                  icon: const Icon(Icons.logout),
                  label: const Text('تسجيل الخروج'),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const BrandLogo(size: 46, borderRadius: 12),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppConfig.appTitle,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'نظام إدارة حسابات المقاولات والمستخلصات والعهد النقدية',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'الإصدار 1.0.0',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceAndOfflineCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.tune_rounded, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'الأمان، الإشعارات، والعمل بدون إنترنت',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (kIsWeb)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.notifications_active_outlined),
                title: const Text('إشعارات المتصفح والآيفون (Web Push)'),
                subtitle: Text(
                  _webPushSupported
                      ? 'استلام تنبيهات السندات والطلبيات حتى عند إغلاق التبويب'
                      : 'المتصفح الحالي لا يدعم Web Push (على الآيفون ثبّت التطبيق كـ PWA أولاً)',
                  style: const TextStyle(fontSize: 12),
                ),
                value: _webPushSubscribed,
                onChanged: (_webPushSupported && !_webPushBusy)
                    ? _toggleWebPush
                    : null,
              ),
            if (!kIsWeb)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.fingerprint_rounded),
                title: const Text('الدخول بالبصمة / الوجه'),
                subtitle: Text(
                  _biometricSupported
                      ? 'تفعيل تسجيل الدخول السريع بالبصمة على هذا الجهاز'
                      : 'البصمة أو قفل الشاشة غير مفعّل في إعدادات هذا الجهاز',
                  style: const TextStyle(fontSize: 12),
                ),
                value: _biometricEnabled,
                onChanged: (_biometricSupported && !_biometricBusy)
                    ? _toggleBiometric
                    : null,
              ),
            ListenableBuilder(
              listenable: OfflineQueueService.forApi(widget.apiService),
              builder: (context, _) {
                final count = OfflineQueueService.forApi(widget.apiService).pendingCount;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cloud_off_rounded),
                  title: const Text('المسودات المحفوظة بدون إنترنت'),
                  subtitle: Text(
                    count == 0
                        ? 'لا توجد مسودات بانتظار المزامنة'
                        : 'يوجد $count مسودة بانتظار المزامنة عند توفر الاتصال',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: OutlinedButton.icon(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => OfflineQueueDialog(
                        apiService: widget.apiService,
                      ),
                    ),
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: Text(count > 0 ? 'مزامنة ($count)' : 'عرض'),
                  ),
                );
              },
            ),
            if ((widget.authController.currentUser?.isAdmin ?? false) ||
                (widget.authController.currentUser?.isTreasury ?? false))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.notifications_paused_outlined),
                title: const Text('تنبيهات الشيكات والطلبيات المستحقة'),
                subtitle: const Text(
                  'تعمل تلقائياً كل يوم، ويمكنك فحصها يدوياً الآن',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: OutlinedButton.icon(
                  onPressed: _runningAlerts ? null : _runDueAlertsNow,
                  icon: _runningAlerts
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text(_runningAlerts ? 'جاري الفحص...' : 'فحص الآن'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _switchToSavedAccount(SavedAccount account) async {
    if (_switchingAccount) return;
    final passCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool obscure = true;
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void submitSwitch() {
            if (formKey.currentState?.validate() ?? false) {
              Navigator.of(ctx).pop(passCtrl.text);
            }
          }

          return KeyboardDialogScope(
            onSubmit: submitSwitch,
            onCancel: () => Navigator.of(ctx).pop(),
            child: AlertDialog(
              title: Text('التبديل إلى ${account.fullName}'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'اسم الدخول: ${account.loginName}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: passCtrl,
                        obscureText: obscure,
                        autofocus: true,
                        onFieldSubmitted: (_) => submitSwitch(),
                        decoration: InputDecoration(
                          labelText: 'كلمة المرور *',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setDialogState(() => obscure = !obscure),
                          ),
                        ),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'كلمة المرور مطلوبة'
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: submitSwitch,
                  child: const Text('تأكيد التبديل'),
                ),
              ],
            ),
          );
        },
      ),
    );
    passCtrl.dispose();
    if (password == null || !mounted) return;

    setState(() => _switchingAccount = true);
    try {
      await widget.authController.login(
        loginName: account.loginName,
        password: password,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم التبديل إلى حساب "${account.fullName}"')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.friendly(
              e,
              fallback: 'تعذر التبديل إلى الحساب المحدد.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _switchingAccount = false);
    }
  }

  Future<void> _openAddAccountDialog() async {
    final formKey = GlobalKey<FormState>();
    final loginCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    bool obscure = true;
    bool submitting = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> submitAddAccount() async {
            if (submitting) return;
            if (!(formKey.currentState?.validate() ?? false)) return;
            setDialogState(() {
              submitting = true;
              dialogError = null;
            });
            try {
              await widget.authController.login(
                loginName: loginCtrl.text.trim(),
                password: passCtrl.text,
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
            } catch (e) {
              setDialogState(() {
                submitting = false;
                dialogError = AppErrorMessages.friendly(
                  e,
                  fallback: 'تعذر تسجيل الدخول بهذا الحساب.',
                );
              });
            }
          }

          return KeyboardDialogScope(
            isSubmitting: submitting,
            onSubmit: submitAddAccount,
            onCancel: () => Navigator.of(ctx).pop(),
            child: AlertDialog(
              title: const Text('إضافة حساب آخر والدخول إليه'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'أدخل اسم المستخدم وكلمة المرور للحساب الآخر (مثل حساب مشرف أو حارس). سيبقى حسابك الحالي محفوظاً للتبديل السريع.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (dialogError != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Theme.of(ctx).colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            dialogError!,
                            style: TextStyle(
                              color: Theme.of(ctx).colorScheme.onErrorContainer,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      TextFormField(
                        controller: loginCtrl,
                        enabled: !submitting,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'اسم المستخدم *',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'أدخل اسم المستخدم'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: passCtrl,
                        enabled: !submitting,
                        obscureText: obscure,
                        onFieldSubmitted: (_) => submitAddAccount(),
                        decoration: InputDecoration(
                          labelText: 'كلمة المرور *',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setDialogState(() => obscure = !obscure),
                          ),
                        ),
                        validator: (v) =>
                            (v == null || v.isEmpty) ? 'أدخل كلمة المرور' : null,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('إلغاء'),
                ),
                FilledButton.icon(
                  onPressed: submitting ? null : submitAddAccount,
                  icon: submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.login_rounded, size: 18),
                  label: const Text('دخول وحفظ'),
                ),
              ],
            ),
          );
        },
      ),
    );
    loginCtrl.dispose();
    passCtrl.dispose();
  }

  Widget _buildSavedAccountsCard(ThemeData theme, UserModel? currentUser) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.switch_account_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'الحسابات المحفوظة وتبديل الحساب',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                OutlinedButton.icon(
                  onPressed: _switchingAccount ? null : _openAddAccountDialog,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: const Text('إضافة حساب آخر'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'يمكنك الدخول لأي حساب آخر (مثل حساب المشرف) من جهازك والعودة لحسابك بضغطة واحدة.',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: SavedAccountsService.instance,
              builder: (context, _) {
                final accounts = SavedAccountsService.instance.accounts;
                if (accounts.isEmpty) {
                  return const Text(
                    'سجّل الدخول بحساب جديد عبر "إضافة حساب آخر" ليتم حفظه هنا للتبديل السريع.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final acc in accounts) ...[
                      Builder(
                        builder: (context) {
                          final isCurrent = currentUser?.loginName
                                  .toLowerCase() ==
                              acc.loginName.toLowerCase();
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? AppTheme.primaryColor.withValues(alpha: 0.06)
                                  : AppTheme.surfaceBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isCurrent
                                    ? AppTheme.primaryColor.withValues(alpha: 0.4)
                                    : AppTheme.borderColor,
                              ),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 17,
                                  backgroundColor: AppTheme.primaryColor
                                      .withValues(alpha: 0.12),
                                  child: Text(
                                    acc.fullName.isNotEmpty
                                        ? acc.fullName.characters.first
                                        : '?',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        acc.fullName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      Text(
                                        '${acc.loginName} • ${userRoleLabel(acc.role)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isCurrent)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.positiveColor
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: const Text(
                                      'الحالي',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.positiveColor,
                                      ),
                                    ),
                                  )
                                else ...[
                                  FilledButton.tonal(
                                    onPressed: _switchingAccount
                                        ? null
                                        : () => _switchToSavedAccount(acc),
                                    child: const Text('دخول'),
                                  ),
                                  IconButton(
                                    tooltip: 'إزالة من القائمة',
                                    onPressed: _switchingAccount
                                        ? null
                                        : () => SavedAccountsService.instance
                                            .removeAccount(acc.loginName),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackupsCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.backup_outlined, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      'النسخ الاحتياطي التلقائي لقاعدة البيانات',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                FilledButton.icon(
                  onPressed: _runningBackup ? null : _runBackup,
                  icon: _runningBackup
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.cloud_upload_outlined, size: 18),
                  label: Text(_runningBackup ? 'جاري النسخ...' : 'نسخة احتياطية الآن'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'يتم أخذ نسخة احتياطية تلقائياً كل يوم الساعة 02:00 UTC والاحتفاظ بآخر 14 نسخة.',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            if (_loadingBackups)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_backups.isEmpty)
              const Text(
                'لا توجد نسخ احتياطية مسجلة بعد.',
                style: TextStyle(color: AppTheme.textSecondary),
              )
            else
              for (final b in _backups.take(6)) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        b['backupType'] == 'scheduled'
                            ? Icons.schedule_rounded
                            : Icons.save_alt_rounded,
                        size: 18,
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'نسخة #${b['id']} (${b['backupType'] == 'scheduled' ? 'تلقائية' : 'يدوية'})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              'الحجم: ${(((b['sizeBytes'] as num?) ?? 0) / 1024).toStringAsFixed(1)} KB • ${b['createdAt']?.toString().substring(0, 16) ?? ''}',
                              style: AppTypography.tabular(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'تنزيل JSON',
                        onPressed: () =>
                            _downloadBackup((b['id'] as num).toInt()),
                        icon: const Icon(Icons.download_rounded),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildUserManagementCard(ThemeData theme, UserModel currentUser) {
    final isAdmin = currentUser.isAdmin;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Text(
                  isAdmin ? 'إدارة المستخدمين والصلاحيات' : 'إدارة مشرفي المشاريع',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    IconButton(
                      tooltip: 'تحديث القائمة',
                      onPressed: _loadingUsers ? null : _loadUsers,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    FilledButton.icon(
                      onPressed: _openCreateUserDialog,
                      icon: const Icon(Icons.person_add_outlined, size: 18),
                      label: Text(isAdmin ? 'إضافة مستخدم' : 'إضافة مشرف'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_usersError != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _usersError!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _loadUsers,
                      child: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              )
            else if (_loadingUsers)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_users.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    isAdmin
                        ? 'لا يوجد مستخدمون مسجلون حاليًا'
                        : 'لا يوجد مشرفون مسجلون حاليًا',
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _users.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final u = _users[index];
                  final isSelf = u.id == currentUser.id;
                  final isBusy = _togglingUserIds.contains(u.id);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        leading: CircleAvatar(
                          backgroundColor: u.isActive
                              ? AppTheme.primaryColor.withValues(alpha: 0.12)
                              : AppTheme.borderColor,
                          child: Text(
                            u.fullName.isNotEmpty ? u.fullName[0] : 'م',
                            style: TextStyle(
                              color: u.isActive
                                  ? AppTheme.primaryColor
                                  : AppTheme.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                u.fullName,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: u.isActive
                                      ? AppTheme.textPrimary
                                      : AppTheme.textSecondary,
                                ),
                              ),
                            ),
                            if (u.supervisorCode != null &&
                                u.supervisorCode!.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '#${u.supervisorCode}',
                                  style: AppTypography.code(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          '${u.loginName} • ${userRoleLabel(u.role)}'
                          '${u.cashCustody != null ? ' • ${u.cashCustody!.name}' : ''}'
                          ' • ${u.pushEnabled ? 'إشعارات مفعّلة' : 'بدون إشعارات'}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: isAdmin
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'تعديل الصلاحيات أو كلمة المرور',
                                    onPressed: isBusy
                                        ? null
                                        : () => _openEditUserDialog(u),
                                    icon: const Icon(
                                      Icons.manage_accounts_outlined,
                                      size: 20,
                                    ),
                                  ),
                                  Text(
                                    u.isActive ? 'نشط' : 'معطل',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: u.isActive
                                          ? AppTheme.positiveColor
                                          : AppTheme.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Switch(
                                    value: u.isActive,
                                    onChanged: (isSelf || isBusy)
                                        ? null
                                        : (_) => _toggleUserActive(u),
                                  ),
                                ],
                              )
                            : Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: (u.isActive
                                          ? AppTheme.positiveColor
                                          : AppTheme.textSecondary)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  u.isActive ? 'نشط' : 'معطل',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: u.isActive
                                        ? AppTheme.positiveColor
                                        : AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                      ),
                      if (u.role == 'supervisor' || u.role == 'guard')
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.apartment_outlined,
                                    size: 18,
                                    color: u.assignedProjects.isNotEmpty
                                        ? AppTheme.primaryColor
                                        : AppTheme.warningColor,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      u.assignedProjects.isEmpty
                                          ? 'المشاريع المخصصة: لم يتم تحديد مشاريع بعد'
                                          : 'المشاريع: ${u.assignedProjects.map((p) => p.name).join(' • ')}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: u.assignedProjects.isNotEmpty
                                            ? AppTheme.textPrimary
                                            : AppTheme.warningColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (isAdmin)
                                TextButton.icon(
                                  onPressed: isBusy
                                      ? null
                                      : () => _openAssignProjectsDialog(u),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('تحديد المشاريع'),
                                ),
                            ],
                          ),
                        ),
                      if (isAdmin && u.role == 'treasury')
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.supervisor_account_outlined,
                                size: 18,
                                color: u.canCreateSupervisors
                                    ? AppTheme.primaryColor
                                    : AppTheme.textSecondary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'صلاحية إنشاء مشرفين',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      u.canCreateSupervisors
                                          ? 'مفتوحة — يمكن للصندوق إضافة مشرفين جدد'
                                          : 'مغلقة — المحاسب العام فقط ينشئ المشرفين',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: u.canCreateSupervisors,
                                onChanged: isBusy
                                    ? null
                                    : (_) => _toggleCanCreateSupervisors(u),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _CreateUserDialog extends StatefulWidget {
  const _CreateUserDialog({
    required this.companies,
    required this.apiService,
    this.supervisorOnly = false,
    this.projects = const [],
    this.contractors = const [],
  });

  final ApiService apiService;
  final bool supervisorOnly;
  final List<CompanySummary> companies;
  final List<ProjectModel> projects;
  final List<ContractorModel> contractors;

  @override
  State<_CreateUserDialog> createState() => _CreateUserDialogState();
}

class _CreateUserDialogState extends State<_CreateUserDialog> {
  static final RegExp _twoDigitRegex = RegExp(r'^\d{2}$');
  static final RegExp _moneyRegex = RegExp(r'^\d+(\.\d{1,2})?$');

  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _loginNameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _supervisorCodeController = TextEditingController();
  final _openingAmountController = TextEditingController();
  final _custodyNameController = TextEditingController();

  String _role = 'supervisor';
  int? _contractorId;
  bool _canCreateSupervisors = false;
  bool _canCreateDisbursementOrders = false;
  final Set<int> _selectedProjectIds = {};
  late final Set<int> _companyIds = {
    for (final company in widget.companies)
      if (company.id == widget.apiService.client.companyId) company.id,
  };
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _fullNameController.dispose();
    _loginNameController.dispose();
    _passwordController.dispose();
    _supervisorCodeController.dispose();
    _openingAmountController.dispose();
    _custodyNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!widget.supervisorOnly && _companyIds.isEmpty) {
      setState(() => _error = 'يجب اختيار شركة واحدة على الأقل للمستخدم.');
      return;
    }
    if (!widget.supervisorOnly && !_companyIds.contains(widget.apiService.client.companyId) &&
        (_selectedProjectIds.isNotEmpty || _openingAmountController.text.trim().isNotEmpty || _custodyNameController.text.trim().isNotEmpty)) {
      setState(() => _error = 'اختر الشركة الحالية ضمن الصلاحيات لإسناد مشاريعها أو فتح عهدة فيها.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final openingAmount = _openingAmountController.text.trim();
      final custodyName = _custodyNameController.text.trim();
      final effectiveRole = widget.supervisorOnly ? 'supervisor' : _role;
      final created = await widget.apiService.createUser(
        companyIds: widget.supervisorOnly ? null : _companyIds.toList(),
        fullName: _fullNameController.text.trim(),
        loginName: _loginNameController.text.trim(),
        password: _passwordController.text,
        role: effectiveRole,
        supervisorCode: _supervisorCodeController.text.trim(),
        contractorId: effectiveRole == 'contractor' ? _contractorId : null,
        canCreateSupervisors: (!widget.supervisorOnly && effectiveRole == 'treasury')
            ? _canCreateSupervisors
            : null,
        canCreateDisbursementOrders:
            !widget.supervisorOnly ? _canCreateDisbursementOrders : null,
        assignedProjectIds:
            (effectiveRole == 'supervisor' || effectiveRole == 'guard')
                ? _selectedProjectIds.toList()
                : null,
        openingAmount: openingAmount.isEmpty ? null : openingAmount,
        custodyName: custodyName.isEmpty
            ? (openingAmount.isNotEmpty
                ? (effectiveRole == 'supervisor'
                    ? 'عهدة مصاريف المشرف - ${_fullNameController.text.trim()}'
                    : 'عهدة ${_fullNameController.text.trim()}')
                : null)
            : custodyName,
        openedOn: openingAmount.isNotEmpty ? AppFormatters.todayIso() : null,
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر إنشاء المستخدم. يرجى المحاولة مرة أخرى.',
        );
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      isSubmitting: _submitting,
      onSubmit: _submit,
      onCancel: () => Navigator.of(context).pop(),
      child: AlertDialog(
        title: Text(
          widget.supervisorOnly
              ? 'إضافة مشرف مشاريع جديد'
              : 'إضافة مستخدم جديد',
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (!widget.supervisorOnly) ...[
                  const Text('الشركات المصرّح بها *'),
                  for (final company in widget.companies)
                    CheckboxListTile(
                      title: Text(company.name),
                      value: _companyIds.contains(company.id),
                      onChanged: _submitting ? null : (value) => setState(() {
                        if (value == true) {
                          _companyIds.add(company.id);
                        } else {
                          _companyIds.remove(company.id);
                        }
                      }),
                    ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _fullNameController,
                  enabled: !_submitting,
                  decoration: const InputDecoration(
                    labelText: 'الاسم الكامل *',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'أدخل الاسم الكامل' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _loginNameController,
                  enabled: !_submitting,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'اسم الدخول *',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'أدخل اسم الدخول' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordController,
                  enabled: !_submitting,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'كلمة المرور *',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'أدخل كلمة المرور';
                    if (v.length < 6) return 'يجب أن تكون 6 أحرف على الأقل';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                if (!widget.supervisorOnly) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _role,
                    decoration: const InputDecoration(
                      labelText: 'الدور والصلاحية *',
                      prefixIcon: Icon(Icons.admin_panel_settings_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'admin',
                        child: Text('المحاسب العام (admin)'),
                      ),
                      DropdownMenuItem(
                        value: 'treasury',
                        child: Text('الصندوق (treasury)'),
                      ),
                      DropdownMenuItem(
                        value: 'supervisor',
                        child: Text('مشرف مشاريع (supervisor)'),
                      ),
                      DropdownMenuItem(
                        value: 'board_member',
                        child: Text('عضو مجلس إدارة (board_member)'),
                      ),
                      DropdownMenuItem(
                        value: 'contractor',
                        child: Text('مقاول (contractor)'),
                      ),
                      DropdownMenuItem(
                        value: 'guard',
                        child: Text('حارس مشروع (guard)'),
                      ),
                      DropdownMenuItem(
                        value: 'procurement',
                        child: Text('مسؤول المشتريات (procurement)'),
                      ),
                    ],
                    onChanged: _submitting
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() {
                                _role = v;
                                if (_role != 'treasury') {
                                  _canCreateSupervisors = false;
                                }
                                if (_role != 'contractor') {
                                  _contractorId = null;
                                }
                              });
                            }
                          },
                  ),
                  if (_role == 'contractor') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int?>(
                      initialValue: _contractorId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'المقاول المرتبط *',
                        prefixIcon: Icon(Icons.engineering_outlined),
                      ),
                      items: widget.contractors
                          .map(
                            (c) => DropdownMenuItem<int?>(
                              value: c.id,
                              child: Text(
                                c.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _submitting
                          ? null
                          : (v) {
                              setState(() {
                                _contractorId = v;
                                if (v != null &&
                                    _fullNameController.text.trim().isEmpty) {
                                  final c = widget.contractors
                                      .where((x) => x.id == v)
                                      .firstOrNull;
                                  if (c != null) {
                                    _fullNameController.text = c.name;
                                  }
                                }
                              });
                            },
                      validator: (v) => _role == 'contractor' && v == null
                          ? 'يرجى اختيار المقاول'
                          : null,
                    ),
                  ],
                  if (_role == 'treasury') ...[
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      value: _canCreateSupervisors,
                      onChanged: _submitting
                          ? null
                          : (val) =>
                              setState(() => _canCreateSupervisors = val),
                      title: const Text(
                        'صلاحية إنشاء مشرفين',
                        style: TextStyle(fontSize: 14),
                      ),
                      subtitle: const Text(
                        'السماح لحساب الصندوق بإضافة مشرفي مشاريع جدد',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ] else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderColor),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.engineering_outlined,
                          size: 18,
                          color: AppTheme.primaryColor,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'الدور: مشرف مشاريع (supervisor)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                if (!widget.supervisorOnly) ...[
                  const SizedBox(height: 6),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('صلاحية إنشاء أوامر الصرف'),
                    subtitle: const Text(
                      'السماح للمستخدم بإصدار أوامر صرف لأي مستفيد',
                    ),
                    value: _canCreateDisbursementOrders,
                    onChanged: _submitting
                        ? null
                        : (val) => setState(
                              () => _canCreateDisbursementOrders = val,
                            ),
                  ),
                ],
                if ((widget.supervisorOnly ||
                        _role == 'supervisor' ||
                        _role == 'guard') &&
                    widget.projects.isNotEmpty) ...[
                  Text(
                    _role == 'guard'
                        ? 'المشاريع المخصصة للحارس'
                        : 'المشاريع المخصصة للمشرف',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: widget.projects.map((p) {
                      final selected = _selectedProjectIds.contains(p.id);
                      return FilterChip(
                        label: Text(
                          '${p.costCenterCode} - ${p.name}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: selected,
                        onSelected: _submitting
                            ? null
                            : (val) {
                                setState(() {
                                  if (val) {
                                    _selectedProjectIds.add(p.id);
                                  } else {
                                    _selectedProjectIds.remove(p.id);
                                  }
                                });
                              },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _supervisorCodeController,
                  enabled: !_submitting,
                  textDirection: TextDirection.ltr,
                  maxLength: 2,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'كود المشرف (رقمين - اختياري)',
                    hintText: 'مثال: 02',
                    counterText: '',
                    prefixIcon: Icon(Icons.tag_outlined),
                  ),
                  validator: (v) {
                    final raw = v?.trim() ?? '';
                    if (raw.isEmpty) return null;
                    if (!_twoDigitRegex.hasMatch(raw)) {
                      return 'يجب أن يتكون الكود من رقمين (00 - 99)';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _openingAmountController,
                  enabled: !_submitting,
                  textDirection: TextDirection.ltr,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'رصيد عهدة افتتاحي (اختياري)',
                    hintText: '0.00',
                    prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                  ),
                  validator: (v) {
                    final raw = v?.trim() ?? '';
                    if (raw.isEmpty) return null;
                    if (!_moneyRegex.hasMatch(raw)) {
                      return 'أدخل مبلغًا صحيحًا غير سالب';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _custodyNameController,
                  enabled: !_submitting,
                  decoration: const InputDecoration(
                    labelText: 'اسم العهدة (اختياري)',
                    hintText: 'مثال: عهدة مصاريف المشرف',
                    prefixIcon: Icon(Icons.description_outlined),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(
            _submitting
                ? 'جاري الإنشاء...'
                : (widget.supervisorOnly ? 'إنشاء المشرف' : 'إنشاء المستخدم'),
          ),
        ),
      ],
      ),
    );
  }
}

class _PrintedVoucherHeaderPreview extends StatelessWidget {
  const _PrintedVoucherHeaderPreview({
    required this.fallbackCompanyName,
    this.companyCode,
    this.legalName,
    this.crNumber,
    this.vatNumber,
    this.address,
    this.phone,
  });

  final String fallbackCompanyName;
  final String? companyCode;
  final String? legalName;
  final String? crNumber;
  final String? vatNumber;
  final String? address;
  final String? phone;

  String _clean(String? raw) => raw?.trim() ?? '';

  @override
  Widget build(BuildContext context) {
    final resolvedName = _clean(legalName).isNotEmpty
        ? _clean(legalName)
        : fallbackCompanyName;
    final cr = _clean(crNumber);
    final vat = _clean(vatNumber);
    final addr = _clean(address);
    final tel = _clean(phone);
    final code = _clean(companyCode);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderStrong),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.print_outlined,
                size: 15,
                color: AppTheme.primaryColor,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'معاينة مصغّرة لترويسة السند المطبوع',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
              if (code.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceBg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Text(
                    code.toUpperCase(),
                    style: AppTypography.code(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BrandLogo(size: 36, borderRadius: 8),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      resolvedName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        _buildMetaItem(
                          label: 'س.ت',
                          value: cr.isNotEmpty ? cr : 'غير محدد',
                          isSet: cr.isNotEmpty,
                          isCode: true,
                        ),
                        _buildMetaItem(
                          label: 'الرقم الضريبي',
                          value: vat.isNotEmpty ? vat : 'غير محدد',
                          isSet: vat.isNotEmpty,
                          isCode: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        addr.isNotEmpty ? addr : 'العنوان: غير محدد',
                        tel.isNotEmpty ? 'هاتف: $tel' : 'الهاتف: غير محدد',
                      ].join(' • '),
                      style: AppTypography.tabular(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: (addr.isNotEmpty || tel.isNotEmpty)
                            ? AppTheme.textSecondary
                            : AppTheme.textSecondary.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetaItem({
    required String label,
    required String value,
    required bool isSet,
    bool isCode = false,
  }) {
    final valueStyle = isCode
        ? AppTypography.code(
            fontSize: 12,
            fontWeight: isSet ? FontWeight.w700 : FontWeight.w500,
            color: isSet
                ? AppTheme.textPrimary
                : AppTheme.textSecondary.withValues(alpha: 0.65),
          )
        : TextStyle(
            fontSize: 12,
            fontWeight: isSet ? FontWeight.w600 : FontWeight.w500,
            color: isSet
                ? AppTheme.textPrimary
                : AppTheme.textSecondary.withValues(alpha: 0.65),
          );

    return Text.rich(
      TextSpan(
        text: '$label: ',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppTheme.textSecondary,
        ),
        children: [
          TextSpan(text: value, style: valueStyle),
        ],
      ),
    );
  }
}
