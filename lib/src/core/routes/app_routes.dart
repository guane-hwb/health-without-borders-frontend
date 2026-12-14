// lib/src/core/routes/app_routes.dart

import 'package:flutter/material.dart';

import '../../features/admin/presentation/brigade_stats_screen.dart';
import '../../features/admin/presentation/manage_organizations_screen.dart';
import '../../features/admin/presentation/manage_users_screen.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/presentation/change_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/nfc/presentation/loss_of_wristband_screen.dart';
import '../../features/nfc/presentation/read_nfc_screen.dart';
import '../../features/nfc/presentation/register/register_nfc_screen.dart';
import '../../features/sync/presentation/sync_queue_screen.dart';
import '../di/app_scope.dart';
import '../i18n/app_strings.dart';

abstract class AppRoutes {
  static const String home = '/home';
  static const String login = '/login';
  static const String manageOrgs = '/admin/manage-orgs';
  static const String manageUsers = '/admin/manage-users';
  static const String brigadeStats = '/admin/brigade-stats';
  static const String brigadeStatsOrg = '/admin/brigade-stats-org';
  static const String readNfc = '/nfc/read';
  static const String registerNfc = '/nfc/register';
  static const String lossWristband = '/nfc/loss-wristband';
  static const String syncQueue = '/sync/queue';
  static const String changePassword = '/account/password';

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (BuildContext context) {
        final authRepo = AppScope.of(context).authRepository;
        return _buildGuardedScreen(context, settings.name, authRepo);
      },
    );
  }

  static Widget _buildGuardedScreen(
    BuildContext context,
    String? routeName,
    AuthRepository authRepo,
  ) {
    if (routeName == login) {
      return const LoginScreen();
    }

    final currentUser = authRepo.currentUser;
    if (currentUser == null) {
      return const LoginScreen();
    }

    // A password an administrator set: nothing else until it is changed.
    if (currentUser.mustChangePassword) {
      return const ChangePasswordScreen(mandatory: true);
    }

    final role = currentUser.role;

    switch (routeName) {
      case home:
        return const HomeScreen();

      case changePassword:
        return const ChangePasswordScreen();

      case readNfc:
        // Reading a device decrypts it offline with the NFC keyring and opens
        // the offline emergency path, which only doctor and nurse may use (the
        // backend's /emergency-access refuses org_admin, so it would never be
        // logged). org_admin reads records online, through the device-loss flow.
        if (role.canScanNfc) {
          return const ReadNfcScreen();
        }
        return _forbiddenScreen(context);

      case registerNfc:
        if (role.canRegisterPatient) {
          return const RegisterNfcScreen();
        }
        return _forbiddenScreen(context);

      case lossWristband:
        if (role.canSearchPatient) {
          return const LossOfWristbandScreen();
        }
        return _forbiddenScreen(context);

      case syncQueue:
        if (role.canSyncPatient) {
          return const SyncQueueScreen();
        }
        return _forbiddenScreen(context);

      case manageOrgs:
        if (role.isSuperadmin) {
          return const ManageOrganizationsScreen();
        }
        return _forbiddenScreen(context);

      case manageUsers:
        if (role.canManageUsers) {
          return const ManageUsersScreen();
        }
        return _forbiddenScreen(context);

      case brigadeStats:
        if (role.isSuperadmin) {
          return const BrigadeStatsScreen();
        }
        return _forbiddenScreen(context);

      case brigadeStatsOrg:
        if (role.canViewAnalytics) {
          return const BrigadeStatsScreen(scopeToOwnOrganization: true);
        }
        return _forbiddenScreen(context);

      default:
        return const HomeScreen();
    }
  }

  static Widget _forbiddenScreen(BuildContext context) {
    final hasLocale =
        context.dependOnInheritedWidgetOfExactType<AppLocale>() != null;
    final title = hasLocale
      ? AppStrings.of(context).accessRestrictedTitle
      : 'Acceso restringido';
    final message = hasLocale
      ? AppStrings.of(context).accessRestrictedMessage
      : 'No tienes permiso para acceder a esta pantalla.';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.gpp_maybe_rounded, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
