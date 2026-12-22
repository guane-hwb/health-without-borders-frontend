// lib/src/features/nfc/presentation/profile/patient_profile_screen.dart

import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/app_scope.dart';
import '../../../../core/i18n/app_strings.dart';
import '../../../../core/nfc/nfc_keyring.dart';
import '../../../../core/nfc/nfc_payload_codec.dart';
import '../../../../core/nfc/nfc_triage_payload.dart';
import '../../../../core/storage/local_database.dart';
import '../../../../core/sync/sync_engine.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../design/tokens/app_colors.dart';
import '../../../auth/domain/user_session.dart';
import '../../domain/patient_record.dart';
import '../add_consultation_screen.dart';
import '../add_vaccine_screen.dart';
import 'patient_profile_helpers.dart';
import 'patient_profile_sheets.dart';
import 'state/patient_draft_controller.dart';
import 'tabs/profile_tab_consultations.dart';
import 'tabs/profile_tab_summary.dart';
import 'tabs/profile_tab_vaccines.dart';
import 'widgets/profile_banners.dart';
import 'widgets/profile_header.dart';
import 'widgets/profile_nfc_actions.dart';
import 'widgets/profile_tabs_bar.dart';
import 'widgets/reassign_device_dialog.dart';
import 'widgets/sync_conflict_banner.dart';

/// Canonical patient profile screen.
class PatientProfileScreen extends StatefulWidget {
  const PatientProfileScreen({
    super.key,
    required this.patient,
    this.lastSyncedAt,
    this.readOnly = false,
    this.offline = false,
    this.emergency = false,
    this.allowReassign = false,
  });

  final PatientFullRecord patient;
  final String? lastSyncedAt;
  final bool readOnly;
  final bool offline;
  final bool emergency;
  final bool allowReassign;

  @visibleForTesting
  static Future<List<ConnectivityResult>> Function() checkConnectivityImpl =
      () => Connectivity().checkConnectivity();

  @visibleForTesting
  static Stream<List<ConnectivityResult>> Function() connectivityStreamImpl =
      () => Connectivity().onConnectivityChanged;

  @visibleForTesting
  static Future<ReassignSelection?> Function(
    BuildContext context, {
    required bool isEs,
    required bool hasG1,
    required bool hasG2,
  })
  showReassignDeviceDialogImpl = showReassignDeviceDialog;

  @visibleForTesting
  static Future<bool> Function({
    required BuildContext context,
    required PatientFullRecord record,
    required NfcKeyring keyring,
    required bool patientChipDirty,
    required bool guardianChipDirty,
  })
  executeUpdateNfcChipsImpl = executeUpdateNfcChips;

  @visibleForTesting
  static Future<PatientFullRecord?> Function({
    required BuildContext context,
    required ReassignTarget target,
    required PatientFullRecord record,
    required NfcPayloadCodec codec,
    required bool isEs,
    required void Function(String message, {bool error}) showSnack,
  })
  executeReassignOneImpl = executeReassignOne;

  @override
  State<PatientProfileScreen> createState() => _PatientProfileScreenState();
}

class _PatientProfileScreenState extends State<PatientProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late PatientDraftController _draftController;
  PatientFullRecord get _draft => _draftController.draft;
  PatientFullRecord get _original => _draftController.original;
  bool _isSyncing = false;
  bool _hasInternet = true;
  NfcChipStatus? _chipStatus;
  bool _chipStatusLoaded = false;
  bool _isUpdatingChips = false;

  bool _lastSaveFailed = false;
  late StreamSubscription<List<ConnectivityResult>> _connectivitySubscription;
  StreamSubscription<RecordSyncResult>? _savedRecordsSub;
  SyncResultEffect? _conflictEffect;

  bool _conflictsDuringSync = false;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _undoSnack;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _draftController = PatientDraftController(widget.patient)
      ..addListener(_onDraftChanged);

    _checkInitialConnectivity();
    _subscribeToConnectivity();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_chipStatusLoaded) {
      _chipStatusLoaded = true;
      _loadChipStatus(AppScope.of(context).localDatabase);
      _savedRecordsSub = AppScope.of(
        context,
      ).syncEngine.savedRecords.listen(_onRecordSaved);
    }
  }

  @override
  void dispose() {
    // It outlives the profile, and there is nothing to undo from outside it.
    _undoSnack?.close();
    _tabController.dispose();
    _connectivitySubscription.cancel();
    _savedRecordsSub?.cancel();
    _draftController.removeListener(_onDraftChanged);
    _draftController.dispose();
    super.dispose();
  }

  void _onDraftChanged() {
    if (mounted) setState(() {});
  }

  /// Every save here writes the whole draft, so it also keeps a change whose
  /// own save failed: leaving no longer needs the warning.
  void _onDraftSaved() {
    if (_lastSaveFailed && mounted) setState(() => _lastSaveFailed = false);
  }

  void _onRecordSaved(RecordSyncResult result) {
    if (!mounted) return;
    final effect = _draftController.applySyncResult(result);
    final scope = AppScope.of(context);
    if (result.hasConflicts && effect != SyncResultEffect.ignored) {
      _conflictsDuringSync = true;
      setState(() => _conflictEffect = effect);
      unawaited(_loadChipStatus(scope.localDatabase));
    } else if (effect == SyncResultEffect.resaveDraft && !widget.readOnly) {
      final user = scope.authRepository.currentUser;
      unawaited(resavePendingDraft(scope.localDatabase, user, _draft));
    }
  }

  Future<void> _checkInitialConnectivity() async {
    final result = await PatientProfileScreen.checkConnectivityImpl();
    if (!mounted) return;
    _updateConnectivityStatus(result);
  }

  void _subscribeToConnectivity() {
    _connectivitySubscription = PatientProfileScreen.connectivityStreamImpl()
        .listen((List<ConnectivityResult> results) {
          if (!mounted) return;
          _updateConnectivityStatus(results);
        });
  }

  void _updateConnectivityStatus(List<ConnectivityResult> results) {
    if (!mounted) return;
    final hasNet = hasInternetConnection(results);
    if (_hasInternet != hasNet) {
      setState(() => _hasInternet = hasNet);
      if (_hasInternet && _hasUnsyncedChanges) _sync(silent: true);
    }
  }

  bool get _hasUnsyncedChanges => _draft != _original;

  UserRole get _currentRole =>
      AppScope.of(context).authRepository.currentUser?.role ?? UserRole.unknown;

  Future<void> _markNfcChipsDirtyIfChanged(LocalDatabase db) async {
    if (_draft.patientId.isEmpty || _original == _draft) return;
    final triageChanged =
        jsonEncode(NfcTriagePayload.buildPatientPayload(record: _original)) !=
        jsonEncode(NfcTriagePayload.buildPatientPayload(record: _draft));
    await db.markChipsDirty(
      _draft.patientId,
      patient: triageChanged,
      guardian: true,
    );
    await _loadChipStatus(db);
  }

  Future<void> _loadChipStatus(LocalDatabase db) async {
    NfcChipStatus? status;
    try {
      status = await db.getChipStatus(_draft.patientId);
    } catch (_) {
      status = null;
    }
    if (!mounted) return;
    setState(() => _chipStatus = status);
  }

  Future<void> _updateNfcChips() async {
    if (_isUpdatingChips) return;
    final scope = AppScope.of(context);
    final isEs = AppStrings.of(context).isEs;

    final keyring = await scope.authRepository.getNfcKeyring();
    if (!mounted) return;
    if (keyring == null || !keyring.canWrite) {
      final bool expired = await scope.authRepository.isNfcSessionExpired();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            expired
                ? (isEs
                      ? 'Su sesión expiró. Inicie sesión de nuevo para grabar.'
                      : 'Your session expired. Log in again to write.')
                : (isEs
                      ? 'No hay clave NFC disponible para grabar.'
                      : 'No NFC key available to write.'),
          ),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final status = _chipStatus;
    if (status == null || !status.anyDirty) return;

    setState(() => _isUpdatingChips = true);

    try {
      final ok = await PatientProfileScreen.executeUpdateNfcChipsImpl(
        context: context,
        record: _draft,
        keyring: keyring,
        patientChipDirty: status.patientChipDirty,
        guardianChipDirty: status.guardianChipDirty,
      );

      if (!mounted) return;
      if (ok) {
        await scope.localDatabase.clearChipsDirty(
          _draft.patientId,
          patient: status.patientChipDirty,
          guardian: status.guardianChipDirty,
        );
      }

      await _loadChipStatus(scope.localDatabase);
    } finally {
      if (mounted) setState(() => _isUpdatingChips = false);
    }
  }

  Future<void> _reassignDevices() async {
    final isEs = AppStrings.of(context).isEs;
    if (_isUpdatingChips || widget.readOnly || !_currentRole.canSyncPatient) {
      if (!_currentRole.canSyncPatient && mounted) {
        _showReassignSnack(
          isEs
              ? 'Tu rol no permite reasignar o sincronizar dispositivos.'
              : 'Your role is not authorized to reassign or sync devices.',
          error: true,
        );
      }
      return;
    }
    final scope = AppScope.of(context);

    final hasG1 = (_draft.guardianInfo.deviceUid ?? '').trim().isNotEmpty;
    final hasG2 = (_draft.guardian2Info?.deviceUid ?? '').trim().isNotEmpty;

    final selection = await PatientProfileScreen.showReassignDeviceDialogImpl(
      context,
      isEs: isEs,
      hasG1: hasG1,
      hasG2: hasG2,
    );
    if (!mounted || selection == null || selection.targets.isEmpty) return;

    final keyring = await scope.authRepository.getNfcKeyring();
    if (!mounted) return;
    if (keyring == null || !keyring.canWrite) {
      final bool expired = await scope.authRepository.isNfcSessionExpired();
      if (!mounted) return;
      _showReassignSnack(
        expired
            ? (isEs
                  ? 'Su sesión expiró. Inicie sesión de nuevo para grabar.'
                  : 'Your session expired. Log in again to write.')
            : (isEs
                  ? 'No hay clave NFC disponible para grabar.'
                  : 'No NFC key available to write.'),
        error: true,
      );
      return;
    }
    final NfcPayloadCodec codec;
    try {
      codec = NfcPayloadCodec.fromKeyring(keyring: keyring);
    } catch (e, stack) {
      AppLogger.e('Anillo de llaves NFC inválido', error: e, stackTrace: stack);
      _showReassignSnack(
        isEs
            ? 'La clave NFC no es válida. Contacte al administrador.'
            : 'The NFC key is invalid. Contact your administrator.',
        error: true,
      );
      return;
    }

    setState(() => _isUpdatingChips = true);
    var record = _draft;
    final List<ReassignTarget> done = <ReassignTarget>[];

    for (final target in selection.targets) {
      final updated = await PatientProfileScreen.executeReassignOneImpl(
        context: context,
        target: target,
        record: record,
        codec: codec,
        isEs: isEs,
        showSnack: _showReassignSnack,
      );
      if (!mounted) return;
      if (updated == null) break;
      record = updated;
      done.add(target);
    }

    if (!mounted) return;
    final bool patientDone = done.contains(ReassignTarget.patient);
    final bool guardianDone = done.any((t) => t != ReassignTarget.patient);
    if (!patientDone && !guardianDone) {
      setState(() => _isUpdatingChips = false);
      return;
    }

    try {
      final currentUser = scope.authRepository.currentUser;
      await scope.localDatabase.savePatient(
        record,
        ownerUserId: currentUser?.id,
        organizationId: currentUser?.organizationId,
        retiredDeviceReason: selection.reason,
      );
      _onDraftSaved();
      await scope.localDatabase.clearChipsDirty(
        record.patientId,
        patient: patientDone,
        guardian: guardianDone,
      );
      // The devices that were not written still name the old one.
      final g1 = (record.guardianInfo.deviceUid ?? '').trim().isNotEmpty;
      final g2 = (record.guardian2Info?.deviceUid ?? '').trim().isNotEmpty;
      final stale = devicesStaleAfterReassign(
        done: done,
        hasGuardianDevice: g1 || g2,
        hasTwoGuardianDevices: g1 && g2,
      );
      await scope.localDatabase.markChipsDirty(
        record.patientId,
        patient: stale.patient,
        guardian: stale.guardian,
      );
      // Refused offline from now on, before the server's list brings them.
      await scope.localDatabase.markDevicesRetired(
        devicesReplacedByReassign(before: _draft, after: record),
      );
      if (!mounted) return;
      setState(() {
        _draftController.reset(record);
        _isUpdatingChips = false;
      });
      await _loadChipStatus(scope.localDatabase);
      if (!mounted) return;
      if (_hasInternet) await scope.syncEngine.syncAll();
      if (!mounted) return;
      _showReassignSnack(
        isEs ? 'Dispositivo reasignado.' : 'Device reassigned.',
      );
      if ((stale.patient || stale.guardian) &&
          await confirmRewriteOtherDevices(context, isEs: isEs)) {
        await _updateNfcChips();
      }
    } catch (e, stack) {
      AppLogger.e('Fallo al reasignar', error: e, stackTrace: stack);
      if (!mounted) return;
      setState(() => _isUpdatingChips = false);
      _showReassignSnack(
        isEs
            ? 'No se pudo guardar la reasignación.'
            : 'Could not save the reassignment.',
        error: true,
      );
    }
  }

  void _showReassignSnack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppColors.error : null,
      ),
    );
  }

  /// [notice] is shown once the change is safe on this device, with an undo
  /// if there is one.
  Future<void> _saveAndPendingSync({
    String? notice,
    VoidCallback? onUndo,
  }) async {
    final scope = AppScope.of(context);
    var currentUser = scope.authRepository.currentUser;
    currentUser ??= await scope.authRepository.restoreSession();

    if (currentUser == null) {
      if (!mounted) return;
      // Nothing was saved, so leaving must warn as after a failed save.
      setState(() => _lastSaveFailed = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.of(context).sessionInactiveRelogin),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      await scope.localDatabase.savePatient(
        _draft,
        ownerUserId: currentUser.id,
        organizationId: currentUser.organizationId,
      );
      _onDraftSaved();
      if (mounted) {
        final snack = showSavedNotice(context, notice: notice, onUndo: onUndo);
        if (onUndo != null) {
          _undoSnack = snack;
          unawaited(snack.closed.then((_) => _undoSnack = null));
        }
      }
      await _markNfcChipsDirtyIfChanged(scope.localDatabase);
      if (_hasInternet) await _sync(silent: true);
    } catch (e, stack) {
      AppLogger.e('Error local_database', error: e, stackTrace: stack);
      if (!mounted) return;

      setState(() => _lastSaveFailed = true);
      final isEs = AppStrings.of(context).isEs;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEs
                ? 'El cambio NO está a salvo en este dispositivo.'
                : 'The change is NOT safe on this device.',
          ),
          backgroundColor: AppColors.error,
          action: SnackBarAction(
            label: isEs ? 'Reintentar' : 'Retry',
            textColor: Colors.white,
            onPressed: () =>
                unawaited(_saveAndPendingSync(notice: notice, onUndo: onUndo)),
          ),
        ),
      );
    }
  }

  void _updateVitalSigns({
    double? weight,
    double? height,
    double? muac,
    String? bloodType,
    bool isBloodTypeCertified = false,
  }) {
    _draftController.updateVitalSigns(
      weight: weight,
      height: height,
      muac: muac,
      bloodType: bloodType,
      isBloodTypeCertified: isBloodTypeCertified,
    );
    unawaited(_saveAndPendingSync());
  }

  void _updateAddress(Address address) {
    _draftController.updateAddress(address);
    unawaited(_saveAndPendingSync());
  }

  void _updateBackground({
    List<ChronicConditionItem>? chronicConditions,
    String? personalHistory,
  }) {
    _draftController.updateBackground(
      chronicConditions: chronicConditions,
      personalHistory: personalHistory,
    );
    unawaited(_saveAndPendingSync());
  }

  void _addChronicCondition(ChronicConditionItem item) {
    _draftController.addChronicCondition(item);
    unawaited(_saveAndPendingSync());
  }

  void _saveRemoval(RemovedItem removed) => unawaited(
    _saveAndPendingSync(
      notice: AppStrings.of(context).removedItem(removed.name),
      onUndo: () {
        removed.restore();
        unawaited(_saveAndPendingSync());
      },
    ),
  );

  void _removeChronicCondition(int index) =>
      _saveRemoval(_draftController.removeChronicCondition(index));

  void _addMedication(MedicationStatementItem item) {
    _draftController.addMedication(item);
    unawaited(_saveAndPendingSync());
  }

  void _removeMedication(int index) =>
      _saveRemoval(_draftController.removeMedication(index));

  void _addFamilyHistory(FamilyHistoryItem item) {
    _draftController.addFamilyHistory(item);
    unawaited(_saveAndPendingSync());
  }

  void _removeFamilyHistory(int index) =>
      _saveRemoval(_draftController.removeFamilyHistory(index));

  void _addAllergy(AllergyInfo allergy) {
    _draftController.addAllergy(allergy);
    unawaited(_saveAndPendingSync());
  }

  void _removeAllergy(int index) =>
      _saveRemoval(_draftController.removeAllergy(index));

  void _addVaccines(List<VaccinationRecordItem> vaccines) {
    _draftController.addVaccines(vaccines);
    unawaited(_saveAndPendingSync());
  }

  void _addConsultation(MedicalHistoryItem consultation) {
    _draftController.addConsultation(consultation);
    unawaited(_saveAndPendingSync());
  }

  Future<void> _sync({bool silent = false}) async {
    if (widget.readOnly || _isSyncing) return;
    final isEs = AppStrings.of(context).isEs;

    if (!_hasInternet && !silent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEs
                ? 'Sin conexión. Se sincronizará al reconectar.'
                : 'Offline. It will sync once reconnected.',
          ),
          backgroundColor: Colors.orange.shade800,
        ),
      );
      return;
    }

    if (!silent) setState(() => _isSyncing = true);
    try {
      final scope = AppScope.of(context);
      final currentUser = scope.authRepository.currentUser;

      await scope.localDatabase.savePatient(
        _draft,
        ownerUserId: currentUser?.id,
        organizationId: currentUser?.organizationId,
      );
      _onDraftSaved();

      await _markNfcChipsDirtyIfChanged(scope.localDatabase);
      _conflictsDuringSync = false;
      final syncResult = await scope.syncEngine.syncAll();
      if (!mounted) return;
      final bool hadConflicts = _conflictsDuringSync;

      if (syncResult.isFullyClean) {
        _draftController.reset(_draft);
      }
      setState(() => _isSyncing = false);

      if (!silent) {
        if (syncResult.isFullyClean) {
          if (!hadConflicts) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppStrings.of(context).savedChangesMsg),
                backgroundColor: AppColors.success,
              ),
            );
          }
        } else if (syncResult.hasBlockedOnly) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isEs
                    ? 'El registro quedó retenido con conflicto permanente (ej. 409). Revise la cola de sincronización.'
                    : 'Record blocked due to permanent error (e.g. 409). Check the sync queue.',
              ),
              backgroundColor: Colors.orange.shade800,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isEs
                    ? 'No se pudo completar la sincronización. Se reintentará automáticamente.'
                    : 'Sync incomplete. It will retry automatically.',
              ),
              backgroundColor: AppColors.error,
            ),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isEs ? 'Fallo al sincronizar.' : 'Sync failed.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _navigateAddConsultation() async {
    if (widget.readOnly) return;
    if (!_currentRole.canAddConsultation) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.of(context).notAuthorizedConsultations),
        ),
      );
      return;
    }
    final result = await Navigator.of(context).push<MedicalHistoryItem>(
      MaterialPageRoute(
        builder: (_) =>
            AddConsultationScreen(patient: _draft, returnToProfile: true),
      ),
    );
    if (!mounted) return;
    if (result != null) {
      _addConsultation(result);
      await _loadChipStatus(AppScope.of(context).localDatabase);
    }
  }

  Future<void> _navigateAddVaccine() async {
    if (widget.readOnly) return;
    final result = await Navigator.of(context)
        .push<List<VaccinationRecordItem>>(
          MaterialPageRoute(
            builder: (_) =>
                AddVaccineScreen(patient: _draft, returnToProfile: true),
          ),
        );
    if (result != null && result.isNotEmpty) _addVaccines(result);
  }

  void _openAllergiesSheet() {
    if (widget.readOnly) return;
    PatientProfileSheets.openAllergiesSheet(
      context,
      draft: _draft,
      onRemove: _removeAllergy,
      onAddAllergy: _addAllergy,
    );
  }

  void _openBackgroundSheet() {
    if (widget.readOnly) return;
    PatientProfileSheets.openBackgroundSheet(
      context,
      draft: _draft,
      onAddChronic: _addChronicCondition,
      onRemoveChronic: _removeChronicCondition,
      onEditPersonal: (text) => _updateBackground(personalHistory: text),
      onAddFamily: _addFamilyHistory,
      onRemoveFamily: _removeFamilyHistory,
      onAddMedication: _addMedication,
      onRemoveMedication: _removeMedication,
    );
  }

  /// The system back warns, as the header's arrow does, before it discards a
  /// change whose local save failed (iOS turns its edge swipe off meanwhile).
  /// Confirmed, it pops only this route, as it does with nothing to lose:
  /// the screen below expects to be returned to (the NFC reading goes back
  /// to its first step).
  Future<void> _onSystemBack(bool didPop, Object? result) async {
    if (didPop || !await confirmProfileExit(context, _lastSaveFailed)) return;
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !_lastSaveFailed,
      onPopInvokedWithResult: _onSystemBack,
      child: _buildProfile(context),
    );
  }

  Widget _buildProfile(BuildContext context) {
    final p = _draft;
    final scaledTitle = MediaQuery.textScalerOf(context).scale(17);
    final appBarHeight = (scaledTitle * 2.6).clamp(kToolbarHeight, 108.0);

    return Scaffold(
      backgroundColor: const Color(0xFFF2F6FA),
      body: SafeArea(
        child: Stack(
          children: [
            NestedScrollView(
              headerSliverBuilder: (context, innerBoxIsScrolled) => [
                SliverAppBar(
                  pinned: true,
                  automaticallyImplyLeading: false,
                  backgroundColor: AppColors.primary,
                  elevation: 0,
                  toolbarHeight: appBarHeight,
                  titleSpacing: 4,
                  title: ProfileHeader(
                    patient: p,
                    hasUnsyncedChanges: !_hasInternet && _hasUnsyncedChanges,
                    lastSyncedAt: widget.lastSyncedAt,
                    isSyncing: _isSyncing,
                    compact: true,
                    onSync: widget.readOnly ? null : () => _sync(),
                    onBack: () async {
                      if (await confirmProfileExit(context, _lastSaveFailed)) {
                        if (!context.mounted) return;
                        await Navigator.of(context).maybePop();
                      }
                    },
                  ),
                ),
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      ProfileHeaderDetails(
                        patient: p,
                        hasUnsyncedChanges:
                            !_hasInternet && _hasUnsyncedChanges,
                      ),
                      ProfileTabsBar(controller: _tabController, draft: _draft),
                      if (widget.emergency) const EmergencyBanner(),
                      if (!_hasInternet || widget.offline)
                        OfflineBanner(
                          isDynamicDisconnect: !_hasInternet,
                          readOnly: widget.readOnly,
                        ),
                      if (!widget.readOnly &&
                          (_chipStatus?.anyDirty ?? false) &&
                          _conflictEffect != SyncResultEffect.conflictsKept)
                        NfcStaleBanner(
                          isUpdating: _isUpdatingChips,
                          onUpdate: _updateNfcChips,
                        ),
                      if (_draft.patientId.isNotEmpty)
                        SyncConflictBanner(
                          patientId: _draft.patientId,
                          serverCopyShown:
                              _conflictEffect ==
                                  SyncResultEffect.replacedByServer ||
                              (_conflictEffect == null &&
                                  !widget.offline &&
                                  !widget.readOnly),
                        ),
                    ],
                  ),
                ),
              ],
              body: TabBarView(
                controller: _tabController,
                children: [
                  ProfileTabSummary(
                    draft: _draft,
                    original: _original,
                    canEdit:
                        !widget.readOnly &&
                        (_currentRole.canAddConsultation ||
                            _currentRole.canAddVaccine),
                    onEditVitalSigns: () =>
                        PatientProfileSheets.openVitalSignsSheet(
                          context,
                          draft: _draft,
                          original: _original,
                          onConfirm: _updateVitalSigns,
                        ),
                    onEditAddress: () => PatientProfileSheets.openAddressSheet(
                      context,
                      address: _draft.patientInfo.address,
                      onConfirm: _updateAddress,
                    ),
                    onEditGuardian: (i) =>
                        PatientProfileSheets.openGuardianSheet(
                          context,
                          draft: _draft,
                          guardianIndex: i,
                          onConfirm: (updated) {
                            _draftController.updateGuardian(i, updated);
                            unawaited(_saveAndPendingSync());
                          },
                        ),
                    onOpenAllergies: _openAllergiesSheet,
                    onOpenBackground: _openBackgroundSheet,
                    onReassignDevice: (widget.allowReassign && !widget.readOnly)
                        ? _reassignDevices
                        : null,
                  ),
                  ProfileTabConsultations(
                    draft: _draft,
                    canAdd: !widget.readOnly && _currentRole.canAddConsultation,
                    onAdd: _navigateAddConsultation,
                  ),
                  ProfileTabVaccines(
                    draft: _draft,
                    canEdit: !widget.readOnly && _currentRole.canAddVaccine,
                    onAdd: _navigateAddVaccine,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
