// lib/src/features/sync/presentation/sync_queue_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/network/api_error_codes.dart';
import '../../../core/storage/local_database.dart';
import '../../../core/sync/sync_conflicts.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/utils/app_logger.dart';
import '../../../design/tokens/app_colors.dart';
import '../../../shared/widgets/locale_switcher.dart';
import '../../nfc/domain/identity_correction.dart';
import '../../nfc/domain/patient_record.dart';
import '../../nfc/presentation/profile/patient_profile_screen.dart';
import 'correct_identity_sheet.dart';

class SyncQueueScreen extends StatefulWidget {
  const SyncQueueScreen({super.key});
  @override
  State<SyncQueueScreen> createState() => _SyncQueueScreenState();
}

class _SyncQueueScreenState extends State<SyncQueueScreen> {
  List<LocalPatientEntry> _entries = [];
  List<MapEntry<String, String>> _quarantinedEntries = [];
  List<SyncNotice> _notices = [];
  bool _loading = true, _syncing = false;
  int _syncedSoFar = 0;
  int _syncTotal = 0;
  int _foreignPendingCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final scope = AppScope.of(context);
    final currentUserId = scope.authRepository.currentUser?.id;

    final e = await scope.localDatabase.getUnsyncedRecords(
      ownerUserId: currentUserId,
    );
    final q = await scope.localDatabase.getWebQuarantinedEntries();
    final notices = await scope.localDatabase.getSyncNotices(
      ownerUserId: currentUserId,
    );

    final totalAllUnsynced = await scope.localDatabase.getUnsyncedCount();
    final foreignCount = (totalAllUnsynced - e.length).clamp(
      0,
      totalAllUnsynced,
    );

    if (mounted) {
      setState(() {
        _entries = e;
        _quarantinedEntries = q;
        _foreignPendingCount = foreignCount;
        _notices = notices;
        _loading = false;
      });
      await scope.syncEngine.refreshPendingCount();
    }
  }

  Future<void> _syncAll() async {
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    final messenger = ScaffoldMessenger.of(context);
    final scope = AppScope.of(context);

    final netResult = await Connectivity().checkConnectivity();
    final reachable =
        !netResult.contains(ConnectivityResult.none) &&
        await scope.reachability.probe();

    if (!reachable) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              isEs
                  ? 'Sin conexión a Internet. Conéctese a una red para sincronizar.'
                  : 'No internet connection. Connect to a network to sync.',
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    setState(() {
      _syncing = true;
      _syncedSoFar = 0;
      _syncTotal = _entries.length;
    });

    scope.syncEngine.onRecordSynced =
        (String patientId, bool success, String? _) {
          if (!mounted) return;
          setState(() => _syncedSoFar++);
        };

    try {
      final syncResult = await scope.syncEngine.syncAll();
      await _load();
      if (mounted) {
        if (syncResult.isFullyClean && _quarantinedEntries.isEmpty) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(s.syncedSuccessfully),
              backgroundColor: AppColors.success,
            ),
          );
        } else if (syncResult.hasBlockedOnly ||
            _quarantinedEntries.isNotEmpty) {
          final blockedTotal =
              syncResult.remainingBlocked + _quarantinedEntries.length;
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                isEs
                    ? 'Quedan $blockedTotal registro(s) bloqueados/en cuarentena. Revise o gestione estos registros.'
                    : '$blockedTotal record(s) remain blocked/quarantined. Review or manage them.',
              ),
              backgroundColor: Colors.orange.shade800,
            ),
          );
        } else {
          final totalPending =
              syncResult.remainingRetryable +
              syncResult.remainingBlocked +
              _quarantinedEntries.length;
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                isEs
                    ? 'Quedan $totalPending registros pendientes por sincronizar.'
                    : '$totalPending records remain pending.',
              ),
              backgroundColor: Colors.orange.shade800,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              isEs
                  ? 'Fallo al sincronizar. Intente de nuevo más tarde.'
                  : 'Sync failed. Please try again later.',
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      scope.syncEngine.onRecordSynced = null;
      if (mounted) {
        setState(() => _syncing = false);
      }
    }
  }

  Future<void> _syncOne(String id) async {
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    final messenger = ScaffoldMessenger.of(context);
    final scope = AppScope.of(context);

    final netResult = await Connectivity().checkConnectivity();
    final reachable =
        !netResult.contains(ConnectivityResult.none) &&
        await scope.reachability.probe();

    if (!reachable) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              isEs ? 'Sin conexión a Internet.' : 'No internet connection.',
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    final result = await scope.syncEngine.syncOne(id);
    if (mounted) {
      final (String message, Color color) = switch (result) {
        SyncOneResult.success => (s.syncedSuccessfully, AppColors.success),
        SyncOneResult.notFound => (
          isEs
              ? 'El registro ya no se encuentra pendiente.'
              : 'The record is no longer pending.',
          AppColors.secondary,
        ),
        SyncOneResult.busy => (s.synchronizing, AppColors.secondary),
        SyncOneResult.failure => (s.syncFailedRetry, AppColors.error),
      };
      messenger.showSnackBar(
        SnackBar(content: Text(message), backgroundColor: color),
      );
      await _load();
    }
  }

  /// Corrects who the patient is while the server does not have them, and sends
  /// the record again.
  Future<void> _correct(LocalPatientEntry e) async {
    final record = e.toPatientRecord();
    if (record == null) return;
    final identity = await CorrectIdentitySheet.show(context, record);
    if (identity == null || !mounted) return;

    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final scope = AppScope.of(context);
    final db = scope.localDatabase;
    void say(String text, Color color) => messenger.showSnackBar(
      SnackBar(content: Text(text), backgroundColor: color),
    );
    try {
      // It may have been sent while the sheet was open.
      final LocalPatientEntry? row = await db.pendingFor(
        patientId: e.patientId,
      );
      final PatientFullRecord? current = row?.toPatientRecord();
      if (current == null ||
          row!.isSavedOnServer ||
          !canCorrectIdentity(current)) {
        say(s.correctIdentityAlreadySent, AppColors.error);
        await _load();
        return;
      }
      await db.savePatient(
        withIdentity(current, identity),
        ownerUserId: scope.authRepository.currentUser?.id,
      );
      await db.markChipsDirty(
        e.patientId,
        patient: true,
        guardian: (current.guardianInfo.deviceUid ?? '').trim().isNotEmpty,
      );
    } catch (error, stack) {
      AppLogger.e(
        'Error corrigiendo la identidad de ${e.patientId}',
        error: error,
        stackTrace: stack,
      );
      say(s.correctIdentityFailed, AppColors.error);
      return;
    }
    say(s.correctIdentitySaved, AppColors.success);
    await _load();
    if (mounted) await _syncOne(e.patientId);
  }

  void _review(LocalPatientEntry e) {
    final r = e.toPatientRecord();
    if (r == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PatientProfileScreen(patient: r, readOnly: true),
      ),
    );
  }

  Future<void> _delete(LocalPatientEntry e) async {
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    final scope = AppScope.of(context);
    final db = scope.localDatabase;
    final record = e.toPatientRecord();

    final hasClinicalData =
        record != null &&
        (record.medicalHistory.isNotEmpty ||
            record.vaccinationRecord.isNotEmpty);

    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _DeleteRecordDialog(
        entry: e,
        s: s,
        isEs: isEs,
        hasClinicalData: hasClinicalData,
      ),
    );

    if (reason != null && mounted) {
      if (hasClinicalData) {
        final currentUser = scope.authRepository.currentUser;
        await db.logEmergencyAccess(
          patientUid: e.deviceUid,
          patientName: e.patientName,
          userId: currentUser?.id,
          ownerUserId: currentUser?.id,
          organizationId: currentUser?.organizationId,
          reason: 'discard_clinical_data: $reason',
        );
      }
      await db.deleteRecord(e.patientId);
      await _load();
    }
  }

  Future<void> _dismissNotice(SyncNotice notice) async {
    await AppScope.of(
      context,
    ).localDatabase.dismissSyncNotice(notice.patientId);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    return Scaffold(
      backgroundColor: const Color(0xFFEBF2F8),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Container(
                  color: AppColors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: s.back,
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.white,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          s.syncTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const LocaleSwitcher(),
                    ],
                  ),
                ),
                if (_entries.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                    child: SizedBox(
                      width: double.infinity,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: ElevatedButton.icon(
                          onPressed: _syncing ? null : _syncAll,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            disabledBackgroundColor: AppColors.disabled,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                          ),
                          icon: _syncing
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.cloud_upload,
                                  size: 18,
                                  color: AppColors.white,
                                ),
                          label: Text(
                            _syncing && _syncTotal > 0
                                ? '$_syncedSoFar / $_syncTotal'
                                : s.syncAll,
                            textAlign: TextAlign.center,
                            softWrap: true,
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : (_entries.isEmpty &&
                            _quarantinedEntries.isEmpty &&
                            _notices.isEmpty)
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.cloud_done,
                                size: 80,
                                color: AppColors.success.withValues(alpha: 0.6),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                s.allSynced,
                                style: const TextStyle(
                                  fontSize: 18,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                s.noRecordsPending,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              if (_foreignPendingCount > 0) ...[
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.black12),
                                  ),
                                  child: Text(
                                    isEs
                                        ? 'Nota: Existen $_foreignPendingCount registro(s) pendiente(s) de otro usuario en este dispositivo.'
                                        : 'Note: There are $_foreignPendingCount pending record(s) from another user on this device.',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 60),
                          children: [
                            ..._notices.map(
                              (notice) => _SyncNoticeCard(
                                notice: notice,
                                onDismiss: () => _dismissNotice(notice),
                              ),
                            ),
                            if (_foreignPendingCount > 0)
                              Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE8F0FE),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(0xFFD2E3FC),
                                  ),
                                ),
                                child: Text(
                                  isEs
                                      ? 'Existen $_foreignPendingCount registro(s) pendiente(s) pertenecientes a otro usuario en este dispositivo. Inicie sesión con la cuenta correspondiente para sincronizarlos.'
                                      : 'There are $_foreignPendingCount pending record(s) belonging to another user on this device. Log in with that account to sync them.',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF1967D2),
                                  ),
                                ),
                              ),
                            if (_quarantinedEntries.isNotEmpty)
                              ..._quarantinedEntries.map(
                                (entry) => _QuarantineCard(
                                  keyName: entry.key,
                                  rawData: entry.value,
                                  isEs: isEs,
                                ),
                              ),
                            ..._entries.map(
                              (e) => _SyncCard(
                                entry: e,
                                s: s,
                                onSync: () => _syncOne(e.patientId),
                                onReview: () => _review(e),
                                onCorrect: () => _correct(e),
                                onDelete: () => _delete(e),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuarantineCard extends StatelessWidget {
  const _QuarantineCard({
    required this.keyName,
    required this.rawData,
    required this.isEs,
  });

  final String keyName;
  final String rawData;
  final bool isEs;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3CD),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFEEBA)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x18000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: Color(0xFF856404),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isEs
                      ? 'Registro Web en Cuarentena'
                      : 'Quarantined Web Record',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF856404),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isEs
                ? 'Este registro no se pudo descifrar o procesar. Se preservó de forma segura para evitar pérdida de datos.'
                : 'This record could not be decrypted or processed. It was safely preserved to avoid data loss.',
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF856404),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Clave: $keyName',
            style: const TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncCard extends StatelessWidget {
  const _SyncCard({
    required this.entry,
    required this.s,
    required this.onSync,
    required this.onReview,
    required this.onCorrect,
    required this.onDelete,
  });
  final LocalPatientEntry entry;
  final AppStrings s;
  final VoidCallback onSync, onReview, onCorrect, onDelete;

  @override
  Widget build(BuildContext context) {
    final isConflict = entry.syncErrorCode == 409;
    final isNonRetryable =
        isConflict || entry.syncErrorCode == 403 || entry.syncErrorCode == 422;
    final hasErr = entry.syncError?.isNotEmpty == true;
    final bool showsError =
        hasErr && !ApiErrorCode.isTransient(entry.syncError);
    final isEs = s.isEs;
    final String? codedMessage = ApiErrorCode.describe(
      entry.syncError,
      isEs: isEs,
    );
    final bool isDuplicate =
        isConflict &&
        entry.syncError != ApiErrorCode.identityMismatch &&
        entry.syncError != ApiErrorCode.deviceRetired;

    final PatientFullRecord? record = entry.toPatientRecord();
    final bool correctable =
        record != null && !entry.isSavedOnServer && canCorrectIdentity(record);

    String? errorMessage;
    if (hasErr) {
      if (codedMessage != null) {
        errorMessage =
            correctable && entry.syncError == ApiErrorCode.duplicateIdentity
            ? '$codedMessage ${s.duplicateIdentityWhatToDo}'
            : codedMessage;
      } else if (isConflict) {
        final bool isDocumentDuplicate =
            entry.syncError == ApiErrorCode.duplicateIdentity;

        if (isDocumentDuplicate) {
          errorMessage = isEs
              ? 'Ya existe un paciente registrado con este número de documento. Busque al paciente en el sistema e ingrese la consulta directamente en su perfil.'
              : 'A patient is already registered with this identity document. Search for the patient in the system and record the consultation directly on their profile.';
        } else {
          errorMessage = isEs
              ? 'Este dispositivo ya está registrado para otro paciente. Registra al paciente con un dispositivo nuevo.'
              : 'This device is already registered to another patient. Register the patient with a new device.';
        }
      } else if (entry.syncErrorCode == 403) {
        errorMessage = s.syncErrorForbidden;
      } else if (entry.syncErrorCode == 422) {
        errorMessage = s.syncErrorValidation;
      } else {
        errorMessage = _friendlyNetworkError(entry, isEs);
      }
    }

    final String badgeLabel = showsError
        ? (isDuplicate
              ? (isEs ? 'Duplicado' : 'Duplicate')
              : isConflict
              ? (isEs ? 'Conflicto' : 'Conflict')
              : (isEs ? 'Error' : 'Error'))
        : s.pending;

    final date = entry.createdAt.contains('T')
        ? entry.createdAt.split('T').first
        : entry.createdAt;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: showsError
            ? Border.all(color: AppColors.error.withValues(alpha: 0.4))
            : null,
        boxShadow: const [
          BoxShadow(
            color: Color(0x18000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: Color(0xFF90CAF9),
                  child: Icon(Icons.person, size: 22, color: Color(0xFF1A237E)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.maskedName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                      Text(
                        date,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: showsError
                        ? const Color(0xFFFEE2E2)
                        : const Color(0xFFFFF3CD),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badgeLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: showsError
                          ? AppColors.error
                          : const Color(0xFF856404),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (errorMessage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    showsError ? Icons.error_outline : Icons.schedule,
                    size: 15,
                    color: showsError
                        ? AppColors.error
                        : const Color(0xFF856404),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      errorMessage,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: showsError
                            ? AppColors.error
                            : const Color(0xFF856404),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 8, 10),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (!isNonRetryable)
                    _btn(
                      Icons.cloud_upload,
                      s.syncNow,
                      AppColors.primary,
                      onSync,
                    ),
                  _btn(
                    Icons.visibility,
                    s.review,
                    isNonRetryable ? AppColors.primary : AppColors.secondary,
                    onReview,
                  ),
                  if (correctable)
                    _btn(
                      Icons.edit_outlined,
                      s.correctIdentity,
                      AppColors.primary,
                      onCorrect,
                    ),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: AppColors.error,
                    ),
                    onPressed: onDelete,
                    tooltip: s.delete,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _friendlyNetworkError(LocalPatientEntry entry, bool isEs) {
    if (entry.syncErrorCode == null) {
      return isEs
          ? 'No se pudo contactar el servidor. Verifique la conexión a la red.'
          : 'Could not reach the server. Please check network connection.';
    }
    return entry.syncError ?? '';
  }

  Widget _btn(IconData icon, String label, Color color, VoidCallback onTap) =>
      ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          elevation: 0,
          minimumSize: const Size(48, 36),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppColors.white),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
}

class _SyncNoticeCard extends StatelessWidget {
  const _SyncNoticeCard({required this.notice, required this.onDismiss});

  final SyncNotice notice;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final bool isEs = AppStrings.of(context).isEs;
    final String date =
        DateTime.tryParse(
          notice.createdAt,
        )?.toLocal().toIso8601String().split('T').first ??
        '';
    const TextStyle style = TextStyle(
      fontSize: 12,
      height: 1.3,
      color: Color(0xFF7A4F00),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFB26A00)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline,
                size: 18,
                color: Color(0xFFB26A00),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  notice.patientName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
              Text(
                date,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          for (final String line in SyncConflictCode.describe(
            notice.codes,
            isEs: isEs,
          ))
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 6),
              child: Text(line, style: style),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 6),
            child: Text(
              SyncConflictCode.nextStep(serverCopyShown: false, isEs: isEs),
              style: style.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onDismiss,
              child: Text(
                isEs ? 'Entendido' : 'Got it',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeleteRecordDialog extends StatefulWidget {
  const _DeleteRecordDialog({
    required this.entry,
    required this.s,
    required this.isEs,
    required this.hasClinicalData,
  });

  final LocalPatientEntry entry;
  final AppStrings s;
  final bool isEs;
  final bool hasClinicalData;

  @override
  State<_DeleteRecordDialog> createState() => _DeleteRecordDialogState();
}

class _DeleteRecordDialogState extends State<_DeleteRecordDialog> {
  static const int _maxDiscardReasonLength = 40;

  final _reasonCtrl = TextEditingController();
  String? _validationError;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return AlertDialog(
      title: Text(s.deleteRecord),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${s.deleteRecordConfirm}\n\n${widget.entry.maskedName}'),
            if (widget.hasClinicalData) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3CD),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFFEEBA)),
                ),
                child: Text(
                  widget.isEs
                      ? 'Atención: Este registro contiene consultas médicas o vacunas que no se han sincronizado. Se requiere justificación clínica para descartarlo.'
                      : 'Warning: This record contains unsynced medical consultations or vaccines. Clinical justification is required to discard it.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF856404),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _reasonCtrl,
                maxLines: 2,
                maxLength: _maxDiscardReasonLength,
                inputFormatters: <TextInputFormatter>[
                  LengthLimitingTextInputFormatter(_maxDiscardReasonLength),
                ],
                decoration: InputDecoration(
                  labelText: s.deleteRecordReasonLabel,
                  hintText: s.deleteRecordReasonHint,
                  errorText: _validationError,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (_) {
                  if (_validationError != null) {
                    setState(() => _validationError = null);
                  }
                },
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(s.cancel),
        ),
        TextButton(
          onPressed: () {
            final trimmed = _reasonCtrl.text.trim();
            if (widget.hasClinicalData && trimmed.isEmpty) {
              setState(() {
                _validationError = s.deleteRecordReasonRequired;
              });
              return;
            }
            Navigator.of(context).pop(trimmed);
          },
          child: Text(s.delete, style: const TextStyle(color: AppColors.error)),
        ),
      ],
    );
  }
}
