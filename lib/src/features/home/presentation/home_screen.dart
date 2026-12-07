// lib/src/features/home/presentation/home_screen.dart

import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/storage/web_storage.dart' as web_storage;
import '../../../core/sync/sync_engine.dart';
import '../../../design/tokens/app_colors.dart';
import '../../../shared/widgets/hwb_logo.dart';
import '../../../shared/widgets/locale_switcher.dart';
import '../../../shared/widgets/screen_bottom_handle.dart';
import '../../auth/domain/user_session.dart';
import '../../auth/presentation/change_password_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @visibleForTesting
  static bool? debugIsWebOverride;

  static bool get _isWeb => debugIsWebOverride ?? kIsWeb;

  @visibleForTesting
  static DateTime Function()? debugNowOverride;

  static String _greeting(AppStrings s) {
    final hour = (debugNowOverride?.call() ?? DateTime.now()).hour;
    if (hour < 12) return s.goodMorning;
    if (hour < 18) return s.goodAfternoon;
    return s.goodEvening;
  }

  /// Asks before signing out, warning about records still pending.
  static Future<void> confirmLogout(BuildContext context) async {
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    final scope = AppScope.of(context);
    final name = scope.currentUser?.fullName ?? '';
    final dialogContext = context;

    if (!dialogContext.mounted) return;

    if (_isWeb) {
      try {
        await scope.syncEngine.syncAll().timeout(const Duration(seconds: 20));
      } catch (_) {}
    }

    int pendingPatients = 0;
    int pendingLogs = 0;
    // On a phone another user's pending rows stay after this logout and wait
    // for them; on the web the logout erases everything, so all of it counts.
    final String? owner = _isWeb ? null : scope.currentUser?.id;
    try {
      pendingPatients = await scope.localDatabase.getUnsyncedCount(
        ownerUserId: owner,
      );
      pendingLogs = await scope.localDatabase.getUnsyncedEmergencyLogCount(
        ownerUserId: owner,
      );
    } catch (_) {}

    if (!dialogContext.mounted) return;

    final totalPending = pendingPatients + pendingLogs;

    final confirmed = await showDialog<bool>(
      context: dialogContext,
      builder: (_) => AlertDialog(
        title: Text(s.logoutTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.logoutConfirm(name)),
            if (totalPending > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3CD),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFFEEBA)),
                ),
                child: Text(
                  _isWeb
                      ? (isEs
                            ? 'Atención: $totalPending registro(s) no se pudieron sincronizar. Al cerrar sesión se ELIMINARÁN de este navegador y no se podrán recuperar.'
                            : 'Warning: $totalPending record(s) could not be synced. Signing out will DELETE them from this browser and they cannot be recovered.')
                      : (isEs
                            ? 'Atención: Hay $totalPending registro(s) pendiente(s) por sincronizar en este dispositivo.'
                            : 'Warning: There are $totalPending pending record(s) on this device.'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF856404),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              s.logout,
              style: const TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && dialogContext.mounted) {
      unawaited(
        showDialog<void>(
          context: dialogContext,
          barrierDismissible: false,
          builder: (_) => const PopScope(
            canPop: false,
            child: Center(
              child: Card(
                shape: CircleBorder(),
                elevation: 4,
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              ),
            ),
          ),
        ),
      );

      await scope.authRepository.logout();

      if (dialogContext.mounted) {
        await Navigator.of(
          dialogContext,
        ).pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
      }
    }
  }

  void _navigateToLossWristband(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    final scope = AppScope.of(context);
    final isOnline = scope.syncEngine.isOnline.value;

    if (!isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                color: AppColors.white,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isEs
                      ? 'Sin conexión a Internet. Por favor, conéctese a una red para realizar búsquedas.'
                      : 'No Internet connection. Please connect to a network to perform searches.',
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    unawaited(Navigator.of(context).pushNamed(AppRoutes.lossWristband));
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final user = scope.currentUser;
    if (user == null) {
      final ModalRoute<Object?>? route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Under another screen, replacing the top route would drop that
        // screen (a form, or the password asked again after an expired
        // session, see reauthenticateOverCurrentScreen) without asking.
        if (!context.mounted || route?.isCurrent == false) return;
        Navigator.of(context).pushReplacementNamed(AppRoutes.login);
      });
      return const SizedBox.shrink();
    }
    if (user.mustChangePassword) {
      return const ChangePasswordScreen(mandatory: true);
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _Header(
                  user: user,
                  greeting: _greeting(AppStrings.of(context)),
                ),
                Expanded(child: _buildBody(context, user)),
              ],
            ),
            const Positioned(
              left: 116,
              right: 116,
              bottom: 14,
              child: ScreenBottomHandle(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, UserSession user) {
    return switch (user.role) {
      UserRole.superadmin => _buildSuperadminBody(context),
      UserRole.orgAdmin => _buildOrgAdminBody(context),
      UserRole.doctor || UserRole.nurse => _buildClinicalBody(context, user),
      UserRole.unknown => _buildUnknownRoleBody(context),
    };
  }

  Widget _buildUnknownRoleBody(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 48, color: AppColors.error),
            const SizedBox(height: 16),
            Text(
              isEs
                  ? 'Rol no soportado en esta versión'
                  : 'Unsupported role in this version',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isEs
                  ? 'Por favor, comuníquese con el administrador para verificar sus permisos o actualice la app.'
                  : 'Please contact an administrator to verify your permissions or update the app.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            _AccountButtons(onLogout: () => unawaited(confirmLogout(context))),
          ],
        ),
      ),
    );
  }

  Widget _buildSuperadminBody(BuildContext context) {
    final s = AppStrings.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 80),
      children: [
        _ActionCard(
          icon: Icons.business_outlined,
          iconBg: const Color(0xFFE8F5E9),
          iconColor: const Color(0xFF2E7D32),
          title: s.manageOrgsTitle,
          subtitle: s.manageOrgsSubtitle,
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.manageOrgs),
        ),
        const SizedBox(height: 14),
        _ActionCard(
          icon: Icons.bar_chart_rounded,
          iconBg: const Color(0xFFE3F2FD),
          iconColor: const Color(0xFF1565C0),
          title: s.brigadeStatsTitle,
          subtitle: s.brigadeStatsSubtitle,
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.brigadeStats),
        ),
        const SizedBox(height: 28),
        _AccountButtons(onLogout: () => unawaited(confirmLogout(context))),
      ],
    );
  }

  Widget _buildOrgAdminBody(BuildContext context) {
    final s = AppStrings.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 80),
      children: [
        _ActionCard(
          icon: Icons.people_alt_outlined,
          iconBg: const Color(0xFFE8F5E9),
          iconColor: const Color(0xFF2E7D32),
          title: s.adminManageUsers,
          subtitle: s.adminManageUsersSub,
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.manageUsers),
        ),
        const SizedBox(height: 14),
        _ActionCard(
          icon: Icons.search_rounded,
          iconBg: const Color(0xFFE3F2FD),
          iconColor: const Color(0xFF1565C0),
          title: s.actionSearchPatient,
          subtitle: s.actionSearchPatientSubAdmin,
          onTap: () => _navigateToLossWristband(context),
        ),
        const SizedBox(height: 14),
        _ActionCard(
          icon: Icons.bar_chart_rounded,
          iconBg: const Color(0xFFEDE7F6),
          iconColor: const Color(0xFF5E35B1),
          title: s.brigadeStatsTitle,
          subtitle: s.brigadeStatsSubtitle,
          onTap: () =>
              Navigator.of(context).pushNamed(AppRoutes.brigadeStatsOrg),
        ),
        const SizedBox(height: 28),
        _AccountButtons(onLogout: () => unawaited(confirmLogout(context))),
      ],
    );
  }

  Widget _buildClinicalBody(BuildContext context, UserSession user) {
    final s = AppStrings.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 80),
      children: [
        _ActionCard(
          icon: Icons.nfc_rounded,
          iconBg: const Color(0xFFE2F4FB),
          iconColor: const Color(0xFF1CABE2),
          title: s.actionReadNfc,
          subtitle: s.actionReadNfcSub,
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.readNfc),
        ),
        const SizedBox(height: 14),
        if (user.role.canRegisterPatient) ...[
          _ActionCard(
            icon: Icons.person_add_alt_1_rounded,
            iconBg: const Color(0xFFE5E7E8),
            iconColor: const Color(0xFF37474F),
            title: s.actionNewPatient,
            subtitle: s.actionNewPatientSub,
            onTap: () => Navigator.of(context).pushNamed(AppRoutes.registerNfc),
          ),
          const SizedBox(height: 14),
        ],
        _ActionCard(
          icon: Icons.search_rounded,
          iconBg: const Color(0xFFFCF4E1),
          iconColor: const Color(0xFFE6A817),
          title: s.actionSearchPatient,
          subtitle: s.actionSearchPatientSub,
          onTap: () => _navigateToLossWristband(context),
        ),
        const SizedBox(height: 14),
        _SyncCard(
          onTap: () async {
            await Navigator.of(context).pushNamed(AppRoutes.syncQueue);
            if (context.mounted) {
              await AppScope.of(context).syncEngine.refreshPendingCount();
            }
          },
        ),
        const SizedBox(height: 28),
        _AccountButtons(onLogout: () => unawaited(confirmLogout(context))),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.user, required this.greeting});
  final UserSession user;
  final String greeting;

  String _roleLabel(BuildContext context, UserRole r) {
    final s = AppStrings.of(context);
    return switch (r) {
      UserRole.superadmin => s.roleSuperadmin,
      UserRole.orgAdmin => s.roleOrgAdmin,
      UserRole.doctor => s.roleDoctor,
      UserRole.nurse => s.roleNurse,
      UserRole.unknown => s.isEs ? 'Desconocido' : 'Unknown',
    };
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primaryStrong, AppColors.primaryStrong],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const HwbLogo(size: 38, onDark: true),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppStrings.of(context).appName,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              const LocaleSwitcher(),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '$greeting,',
            style: const TextStyle(color: AppColors.white, fontSize: 14),
          ),
          const SizedBox(height: 2),
          Text(
            user.fullName,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),

          ValueListenableBuilder<bool>(
            valueListenable: scope.syncEngine.isOnline,
            builder: (context, isOnline, _) {
              return Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.shield_outlined,
                          size: 13,
                          color: AppColors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _roleLabel(context, user.role),
                          style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (!isOnline)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warningStrong,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.wifi_off_rounded,
                            size: 13,
                            color: AppColors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            AppStrings.of(context).offlineModeBadge,
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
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
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE8ECF0), width: 1),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 24, color: iconColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncCard extends StatefulWidget {
  const _SyncCard({required this.onTap});
  final Future<void> Function() onTap;

  @override
  State<_SyncCard> createState() => _SyncCardState();
}

class _SyncCardState extends State<_SyncCard> {
  int _pendingCount = 0;
  int _blockedCount = 0;
  int _noticeCount = 0;
  bool _initialized = false;
  SyncEngine? _engineRef;

  void Function(int)? _previousSyncStatusCallback;
  void Function(String, bool, String?)? _previousRecordSyncedCallback;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _setupListenersAndRefresh();
    }
  }

  void _setupListenersAndRefresh() {
    final scope = AppScope.of(context);
    _engineRef = scope.syncEngine;

    if (_engineRef == null) return;

    _previousSyncStatusCallback = _engineRef!.onSyncStatusChanged;
    _previousRecordSyncedCallback = _engineRef!.onRecordSynced;

    _engineRef!.onSyncStatusChanged = (int count) {
      _previousSyncStatusCallback?.call(count);
      unawaited(_fetchCount());
    };

    _engineRef!.onRecordSynced = (String id, bool success, String? err) {
      _previousRecordSyncedCallback?.call(id, success, err);
      unawaited(_fetchCount());
    };

    _engineRef!.pendingCount.addListener(_onPendingChanged);
    _engineRef!.blockedCount.addListener(_onPendingChanged);
    unawaited(_fetchCount());
  }

  void _onPendingChanged() {
    unawaited(_fetchCount());
  }

  @override
  void dispose() {
    if (HomeScreen._isWeb) {
      web_storage.setWebBeforeUnloadWarning(false);
    }
    if (_engineRef != null) {
      _engineRef!.pendingCount.removeListener(_onPendingChanged);
      _engineRef!.blockedCount.removeListener(_onPendingChanged);
      _engineRef!.onSyncStatusChanged = _previousSyncStatusCallback;
      _engineRef!.onRecordSynced = _previousRecordSyncedCallback;
    }
    super.dispose();
  }

  Future<void> _fetchCount() async {
    if (!mounted) return;
    final scope = AppScope.of(context);
    int pending = scope.syncEngine.pendingCount.value;
    int blocked = scope.syncEngine.blockedCount.value;

    int notices = _noticeCount;

    try {
      final String? owner = scope.authRepository.currentUser?.id;
      pending = await scope.localDatabase.getRetryablePendingCount(
        ownerUserId: owner,
      );
      blocked = await scope.localDatabase.getBlockedCount(ownerUserId: owner);
    } catch (_) {}
    try {
      notices = (await scope.localDatabase.getSyncNotices(
        ownerUserId: scope.authRepository.currentUser?.id,
      )).length;
    } catch (_) {}

    if (mounted) {
      if (HomeScreen._isWeb) {
        web_storage.setWebBeforeUnloadWarning(pending + blocked > 0);
      }
      setState(() {
        _pendingCount = pending;
        _blockedCount = blocked;
        _noticeCount = notices;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final s = AppStrings.of(context);

    final String queue = switch ((_pendingCount, _blockedCount)) {
      (0, 0) => s.actionPendingSyncEmpty,
      (0, _) => '$_blockedCount requieren intervención',
      (_, 0) => s.actionPendingSyncCount(_pendingCount),
      _ =>
        '${s.actionPendingSyncCount(_pendingCount)} · $_blockedCount requieren intervención',
    };
    final String subtitle = switch (_noticeCount) {
      0 => queue,
      1 => '$queue · ${s.isEs ? '1 aviso' : '1 notice'}',
      _ => '$queue · $_noticeCount ${s.isEs ? 'avisos' : 'notices'}',
    };

    final hasTotalPending = _pendingCount > 0 || _blockedCount > 0;
    final totalBadge = _pendingCount + _blockedCount;

    final card = Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16),
      elevation: 0,
      child: InkWell(
        onTap: () async {
          await widget.onTap();

          if (mounted) {
            await scope.syncEngine.refreshPendingCount();
            await _fetchCount();
          }
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE8ECF0), width: 1),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _blockedCount > 0
                      ? AppColors.error.withValues(alpha: 0.12)
                      : const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  hasTotalPending
                      ? Icons.cloud_upload_outlined
                      : Icons.cloud_done_outlined,
                  size: 24,
                  color: _blockedCount > 0
                      ? AppColors.error
                      : const Color(0xFF4CAF50),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.actionPendingSync,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: _blockedCount > 0
                            ? AppColors.riskRed
                            : (_pendingCount > 0
                                  ? AppColors.warningText
                                  : AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              if (hasTotalPending)
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _blockedCount > 0
                        ? AppColors.riskRed
                        : AppColors.warningStrong,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$totalBadge',
                    style: const TextStyle(
                      color: AppColors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                  size: 22,
                ),
            ],
          ),
        ),
      ),
    );

    if (!HomeScreen._isWeb || !hasTotalPending) return card;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF3CD),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFFFEEBA)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 20,
                color: Color(0xFF856404),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.isEs
                      ? 'Hay $totalBadge cambio(s) sin enviar: no cierre esta pestaña hasta sincronizar.'
                      : 'There are $totalBadge unsent change(s): do not close this tab until synced.',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF856404),
                  ),
                ),
              ),
            ],
          ),
        ),
        card,
      ],
    );
  }
}

class _AccountButtons extends StatelessWidget {
  const _AccountButtons({required this.onLogout});
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    const TextStyle style = TextStyle(
      color: AppColors.textSecondary,
      fontSize: 13,
    );
    return Column(
      children: [
        TextButton.icon(
          onPressed: () =>
              Navigator.of(context).pushNamed(AppRoutes.changePassword),
          icon: const Icon(
            Icons.lock_reset,
            size: 16,
            color: AppColors.textSecondary,
          ),
          label: Text(
            AppStrings.of(context).isEs
                ? 'Cambiar contraseña'
                : 'Change password',
            style: style,
          ),
        ),
        TextButton.icon(
          onPressed: onLogout,
          icon: const Icon(
            Icons.logout_rounded,
            size: 16,
            color: AppColors.textSecondary,
          ),
          label: Text(AppStrings.of(context).logout, style: style),
        ),
      ],
    );
  }
}
