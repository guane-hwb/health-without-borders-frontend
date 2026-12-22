// lib/src/features/nfc/presentation/read_nfc_screen.dart

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error_codes.dart';
import '../../../core/nfc/nfc_guardian_payload.dart';
import '../../../core/nfc/nfc_keyring.dart';
import '../../../core/nfc/nfc_payload_codec.dart';
import '../../../core/nfc/nfc_payload_service.dart' as payload;
import '../../../core/nfc/nfc_service.dart';
import '../../../core/nfc/nfc_session_types.dart'
    show
        NfcBusyException,
        NfcCancelledException,
        NfcDisabledException,
        NfcInterruptedException,
        NfcSessionException,
        NfcTagAlreadyPresentException,
        NfcTimeoutException,
        normalizeTypedNfcUid;
import '../../../core/nfc/nfc_session_manager.dart' show normalizeNfcUid;
import '../../../core/nfc/nfc_triage_payload.dart';
import '../../../design/tokens/app_colors.dart';
import '../domain/patient_record.dart';
import 'loss_of_wristband_screen.dart';
import 'pending_copy.dart';
import 'profile/patient_profile_screen.dart';
import 'shared_read_nfc_header.dart';

class ReadNfcScreen extends StatefulWidget {
  const ReadNfcScreen({super.key});

  @visibleForTesting
  static bool? debugExpandManualPanelOverride;

  @visibleForTesting
  static Future<payload.HwbChipReadResult> Function({
    required String alertMessage,
  })?
  overrideReadHwbChip;

  @visibleForTesting
  static payload.NfcPayloadService Function(NfcKeyring keyring)
  payloadServiceFactory = createPayloadService;

  @visibleForTesting
  static payload.NfcPayloadService createPayloadService(NfcKeyring keyring) =>
      payload.NfcPayloadService(
        codec: NfcPayloadCodec.fromKeyring(keyring: keyring),
      );

  @override
  State<ReadNfcScreen> createState() => _ReadNfcScreenState();
}

class _ReadNfcScreenState extends State<ReadNfcScreen> {
  bool _step2 = false;

  TriageSummary? _onlineTriage;
  TriageSummary? _offlineTriage;
  bool _offlineGuardianRequired = false;
  bool _scanning = false;
  bool _nfcListening = false;
  String? _errorMessage;

  bool _nfcSessionExpired = false;

  late bool _manualPanelExpanded =
      ReadNfcScreen.debugExpandManualPanelOverride ?? kIsWeb;

  String? _patientDeviceUid;

  final _patientUidCtrl = TextEditingController();
  final _guardianUidCtrl = TextEditingController();

  @override
  void dispose() {
    NfcService.stopSession();
    _patientUidCtrl.dispose();
    _guardianUidCtrl.dispose();
    super.dispose();
  }

  void _cancelScan() {
    NfcService.stopSession();
    if (mounted) {
      setState(() {
        _scanning = false;
        _nfcListening = false;
      });
    }
  }

  /// Returns a localized message for an NFC session error, or `null` when the
  /// user cancelled / interrupted the scan (not an error to display).
  String? _nfcSessionErrorMessage(NfcSessionException e) {
    final s = AppStrings.of(context);
    if (e is NfcCancelledException || e is NfcInterruptedException) {
      return null;
    }
    if (e is NfcTimeoutException) return s.nfcErrorTimeout;
    if (e is NfcDisabledException) return s.nfcErrorDisabled;
    if (e is NfcTagAlreadyPresentException) return s.nfcErrorAlreadyPresent;
    if (e is NfcBusyException) return s.nfcErrorBusy;
    return s.nfcErrorGeneric;
  }

  Future<void> _recordChipKeyVersion(payload.HwbChipReadResult chip) async {
    final int? version = chip.keyVersion;
    if (version == null || chip.uid.isEmpty) return;
    if (!mounted) return;
    await AppScope.of(context).localDatabase.recordNfcKeyVersion(
      deviceUid: chip.uid,
      deviceRole: chip.kind == payload.HwbChipKind.guardian
          ? 'guardian'
          : 'patient',
      keyVersion: version,
      hadHeader: chip.hadHeader ?? false,
    );
  }

  Future<void> _scanPatient() async {
    setState(() {
      _scanning = true;
      _nfcListening = true;
      _errorMessage = null;
    });
    _nfcSessionExpired = false;

    payload.HwbChipReadResult? chip;
    try {
      final authRepository = AppScope.of(context).authRepository;
      final alertMessage = _nfcAlert(guardian: false);
      final keyring = await authRepository.getNfcKeyring();
      if (keyring != null && keyring.isNotEmpty) {
        chip = ReadNfcScreen.overrideReadHwbChip != null
            ? await ReadNfcScreen.overrideReadHwbChip!(
                alertMessage: alertMessage,
              )
            : await ReadNfcScreen.payloadServiceFactory(
                keyring,
              ).readHwbChip(alertMessage: alertMessage);
        await _recordChipKeyVersion(chip);
      } else {
        _nfcSessionExpired = await authRepository.isNfcSessionExpired();
      }
    } on payload.NfcNotAvailableException {
      if (mounted) {
        setState(() {
          _scanning = false;
          _nfcListening = false;
          _manualPanelExpanded = true;
          _errorMessage = AppStrings.of(context).nfcNotAvailableHint;
        });
      }
      return;
    } on NfcSessionException catch (e) {
      if (mounted) {
        setState(() {
          _scanning = false;
          _nfcListening = false;
          _errorMessage = _nfcSessionErrorMessage(e);
        });
      }
      return;
    } catch (_) {
      chip = null;
    }

    String uid;
    if (chip != null && chip.uid.isNotEmpty) {
      uid = chip.uid;
    } else {
      try {
        uid = await NfcService.readDeviceUid(
          alertMessage: _nfcAlert(guardian: false),
        );
      } on NfcNotAvailableException {
        if (mounted) {
          setState(() {
            _scanning = false;
            _nfcListening = false;
            _manualPanelExpanded = true;
            _errorMessage = AppStrings.of(context).nfcNotAvailableHint;
          });
        }
        return;
      } on NfcSessionException catch (e) {
        if (mounted) {
          setState(() {
            _scanning = false;
            _nfcListening = false;
            _errorMessage = _nfcSessionErrorMessage(e);
          });
        }
        return;
      }
    }

    if (!mounted) return;

    if (chip != null && chip.kind == payload.HwbChipKind.guardian) {
      final s = AppStrings.of(context);
      final isEs = s.isEs;
      setState(() {
        _scanning = false;
        _nfcListening = false;
        _errorMessage = isEs
            ? 'Este es el dispositivo del cuidador. Escanee primero el dispositivo del paciente.'
            : 'This is the guardian device. Scan the patient device first.';
      });
      return;
    }

    _patientUidCtrl.text = uid;
    await _submitPatient(uid, chip: chip);
  }

  Future<void> _submitPatientFromForm() async {
    final raw = _patientUidCtrl.text.trim();
    if (raw.isEmpty) return;
    final normalized = normalizeTypedNfcUid(raw);
    _patientUidCtrl.text = normalized;
    await _submitPatient(normalized);
  }

  Future<void> _submitPatient(
    String deviceUid, {
    payload.HwbChipReadResult? chip,
  }) async {
    setState(() {
      _scanning = true;
      _nfcListening = false;
      _errorMessage = null;
      _patientDeviceUid = deviceUid;
    });
    try {
      final scope = AppScope.of(context);
      await sendPendingFirst(scope, deviceUid: deviceUid);
      final patient = await scope.patientRepository.scanDevice(deviceUid);
      if (!mounted) return;
      await _openWithPending(patient);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 403 && _isGuardianCheck(e)) {
        setState(() {
          _scanning = false;
          _step2 = true;
          _onlineTriage = chip?.triage;
          _errorMessage = null;
        });
      } else {
        final String? retired = _retiredTagMessage(e);
        if (retired != null) await _rememberRetired(deviceUid);
        if (!mounted) return;
        setState(() {
          _scanning = false;
          _errorMessage = retired ?? _apiErrorMessage(e);
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (chip != null && chip.kind == payload.HwbChipKind.triage) {
        if (await _refuseIfRetired(chip.uid, patientDevice: true)) return;
        if (!mounted) return;
        final triage = chip.triage;

        if (triage != null && triage.isMinor) {
          setState(() {
            _scanning = false;
            _offlineTriage = triage;
            _offlineGuardianRequired = true;
            _errorMessage = null;
          });
          return;
        }

        final record = NfcGuardianPayload.reconstruct(
          triage: triage,
          guardianRecord: null,
          patientDeviceUid: chip.uid,
        );
        await _warnIfRetiredListMissing();
        if (!mounted) return;
        await _openWithPending(record, readOnly: true, offline: true);
      } else {
        final s = AppStrings.of(context);
        final isEs = s.isEs;
        setState(() {
          _scanning = false;
          _errorMessage = _nfcSessionExpired
              ? (isEs
                    ? 'Sin conexión y su sesión expiró: inicie sesión de nuevo para leer el respaldo del chip.'
                    : 'Offline and your session expired: log in again to read the chip backup.')
              : (isEs
                    ? 'Sin conexión y sin respaldo legible en el chip.'
                    : 'Offline and no readable backup on the chip.');
        });
      }
    }
  }

  String _nfcAlert({required bool guardian}) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    if (guardian) {
      return isEs
          ? 'Acerque el dispositivo del cuidador'
          : 'Hold the guardian device near the phone';
    }
    return isEs
        ? 'Acerque el dispositivo del paciente'
        : 'Hold the patient device near the phone';
  }

  Future<void> _scanGuardianOffline() async {
    final triage = _offlineTriage;
    if (triage == null) return;

    setState(() {
      _scanning = true;
      _nfcListening = true;
      _errorMessage = null;
    });

    final s = AppStrings.of(context);
    final isEs = s.isEs;
    try {
      final authRepository = AppScope.of(context).authRepository;
      final keyring = await authRepository.getNfcKeyring();
      if (keyring == null || keyring.isEmpty) {
        final bool expired = await authRepository.isNfcSessionExpired();
        if (!mounted) return;
        setState(() {
          _scanning = false;
          _nfcListening = false;
          _errorMessage = expired
              ? (isEs
                    ? 'Su sesión expiró. Inicie sesión de nuevo para leer dispositivos NFC.'
                    : 'Your session expired. Log in again to read NFC devices.')
              : (isEs
                    ? 'No hay llave NFC disponible.'
                    : 'No NFC key available.');
        });
        return;
      }
      final chip = ReadNfcScreen.overrideReadHwbChip != null
          ? await ReadNfcScreen.overrideReadHwbChip!(
              alertMessage: _nfcAlert(guardian: true),
            )
          : await ReadNfcScreen.payloadServiceFactory(
              keyring,
            ).readHwbChip(alertMessage: _nfcAlert(guardian: true));
      await _recordChipKeyVersion(chip);
      if (!mounted) return;
      if (await _refuseIfRetired(chip.uid, patientDevice: false)) return;
      if (!mounted) return;

      final expected = <String>[
        triage.guardianDeviceUid,
        if (triage.guardian2DeviceUid != null) triage.guardian2DeviceUid!,
      ].where((String u) => u.trim().isNotEmpty).map(normalizeNfcUid).toSet();

      if (expected.isEmpty || !expected.contains(normalizeNfcUid(chip.uid))) {
        setState(() {
          _scanning = false;
          _nfcListening = false;
          _errorMessage = isEs
              ? 'Ese dispositivo no corresponde al cuidador de este paciente.'
              : 'That device does not belong to this patient\'s guardian.';
        });
        return;
      }

      if (chip.kind != payload.HwbChipKind.guardian ||
          chip.guardianRecord == null) {
        setState(() {
          _scanning = false;
          _nfcListening = false;
          _errorMessage = isEs
              ? 'El dispositivo del cuidador está vacío o no se pudo leer.'
              : 'The guardian device is blank or could not be read.';
        });
        return;
      }

      final String patientUid = _patientDeviceUid ?? '';
      final PatientFullRecord copy = NfcGuardianPayload.reconstructFromGuardian(
        chip.guardianRecord!,
      );
      final bool ownCopy =
          patientUid.isNotEmpty &&
          normalizeNfcUid(copy.deviceUid) == normalizeNfcUid(patientUid);
      await _warnIfRetiredListMissing();
      if (!mounted) return;
      if (!ownCopy) {
        await _openWithPending(
          NfcGuardianPayload.reconstructFromTriage(
            triage,
            deviceUid: patientUid,
          ),
          readOnly: true,
          offline: true,
          noticeAsRead: isEs
              ? 'El dispositivo del cuidador no tiene la información de '
                    'este paciente (es de otro menor o está '
                    'desactualizado). Se muestran solo los datos del '
                    'dispositivo del paciente, sin editar.'
              : "The guardian device does not hold this patient's "
                    "information (it is another minor's or out of date). "
                    "Only the patient device's data is shown, read-only.",
        );
        return;
      }
      await _openWithPending(copy, offline: true);
    } on NfcNotAvailableException {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _nfcListening = false;
        _errorMessage = AppStrings.of(context).nfcNotAvailableHint;
      });
    } on NfcSessionException catch (e) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _nfcListening = false;
        _errorMessage = _nfcSessionErrorMessage(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _nfcListening = false;
        _errorMessage = isEs
            ? 'No se pudo leer el dispositivo del cuidador.'
            : 'Could not read the guardian device.';
      });
    }
  }

  String? _retiredTagMessage(ApiException e) {
    if (e.statusCode != 410) return null;
    final Object? detail = e.detail;
    if (detail is! Map || detail['code'] != 'device_retired') return null;

    final bool isEs = AppStrings.of(context).isEs;
    final String? reason = detail['reason']?.toString();
    final String reasonLabel = switch (reason) {
      'lost' => isEs ? 'perdido' : 'lost',
      'damaged' => isEs ? 'dañado' : 'damaged',
      'replaced' => isEs ? 'reemplazado' : 'replaced',
      _ => isEs ? 'retirado' : 'retired',
    };
    return isEs
        ? 'Este dispositivo fue retirado ($reasonLabel) y ya no pertenece a HWB.'
        : 'This device was retired ($reasonLabel) and no longer belongs to HWB.';
  }

  Future<void> _rememberRetired(String uid) =>
      AppScope.of(context).localDatabase.markDevicesRetired(<String>[uid]);

  Future<bool> _refuseIfRetired(
    String uid, {
    required bool patientDevice,
  }) async {
    final bool retired = await AppScope.of(
      context,
    ).localDatabase.isDeviceRetired(uid);
    if (!retired || !mounted) return retired;
    final bool isEs = AppStrings.of(context).isEs;
    setState(() {
      _scanning = false;
      _nfcListening = false;
      if (patientDevice) {
        _offlineTriage = null;
        _offlineGuardianRequired = false;
      }
      _errorMessage = isEs
          ? 'Este dispositivo fue retirado y ya no pertenece a HWB.'
          : 'This device was retired and no longer belongs to HWB.';
    });
    return true;
  }

  Future<void> _warnIfRetiredListMissing() async {
    final String? syncedAt = await AppScope.of(
      context,
    ).localDatabase.retiredDevicesSyncedAt();
    if (syncedAt != null || !mounted) return;
    final bool isEs = AppStrings.of(context).isEs;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text(
          isEs
              ? 'No se pudo comprobar si este dispositivo sigue activo: '
                    'sincronice con conexión para descargar la lista de '
                    'dispositivos retirados.'
              : 'Could not check whether this device is still active: '
                    'sync while online to download the list of retired '
                    'devices.',
        ),
      ),
    );
  }

  Future<void> _confirmEmergencyAccess() async {
    final s = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(s.emergencyAccessTitle),
        content: Text(s.emergencyAccessDialogBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              s.continueBtn,
              style: const TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await _emergencyAccess();
  }

  Future<void> _emergencyAccess() async {
    final triage = _offlineTriage ?? _onlineTriage;
    if (triage == null) return;

    final bool isOfflineFlow = _offlineGuardianRequired;
    final scope = AppScope.of(context);
    final user = scope.authRepository.currentUser;
    if (isOfflineFlow) {
      await scope.localDatabase.logEmergencyAccess(
        patientUid: _patientDeviceUid ?? '',
        patientName: '${triage.firstName} ${triage.lastName}'.trim(),
        userId: user?.id,
        ownerUserId: user?.id,
        organizationId: user?.organizationId,
      );
    } else {
      await scope.localDatabase.logEmergencyAccess(
        patientUid: _patientDeviceUid ?? '',
        patientName: '${triage.firstName} ${triage.lastName}'.trim(),
        userId: user?.id,
        ownerUserId: user?.id,
        organizationId: user?.organizationId,
        reason: 'online_emergency',
      );
    }

    final record = NfcGuardianPayload.reconstruct(
      triage: triage,
      guardianRecord: null,
      patientDeviceUid: _patientDeviceUid ?? '',
    );
    if (isOfflineFlow) {
      await _warnIfRetiredListMissing();
      if (!mounted) return;
    }
    await _openProfile(
      record,
      readOnly: true,
      offline: isOfflineFlow,
      emergency: true,
    );
  }

  Future<String?> _askManualGuardianReason() async {
    final bool isEs = AppStrings.of(context).isEs;
    String selected = 'nfc_unavailable';
    final options = <(String, String)>[
      (
        'nfc_unavailable',
        isEs ? 'Equipo sin NFC o web' : 'Device without NFC or web',
      ),
      (
        'card_unreadable',
        isEs
            ? 'Dispositivo del cuidador ilegible'
            : 'Guardian device unreadable',
      ),
      ('emergency', isEs ? 'Emergencia clínica' : 'Clinical emergency'),
    ];

    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            isEs ? 'Ingreso manual de cuidador' : 'Manual guardian entry',
          ),
          content: RadioGroup<String>(
            groupValue: selected,
            onChanged: (v) {
              if (v != null) setDialogState(() => selected = v);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEs
                      ? 'Ingresar el UID del cuidador sin escanear su dispositivo queda registrado como acceso excepcional. Seleccione el motivo:'
                      : 'Entering the guardian UID without scanning the device is logged as exceptional access. Select a reason:',
                ),
                const SizedBox(height: 12),
                for (final (code, label) in options)
                  RadioListTile<String>(
                    value: code,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(label, style: const TextStyle(fontSize: 13)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text(isEs ? 'Cancelar' : 'Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(selected),
              child: Text(isEs ? 'Continuar' : 'Continue'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _scanGuardian() async {
    setState(() {
      _scanning = true;
      _nfcListening = true;
      _errorMessage = null;
    });
    try {
      final uid = await NfcService.readDeviceUid(
        alertMessage: _nfcAlert(guardian: true),
      );
      _guardianUidCtrl.text = uid;
      await _submitGuardian(uid);
    } on NfcNotAvailableException {
      if (mounted) {
        setState(() {
          _scanning = false;
          _nfcListening = false;
          _manualPanelExpanded = true;
          _errorMessage = AppStrings.of(context).nfcNotAvailableHint;
        });
      }
    } on NfcSessionException catch (e) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _nfcListening = false;
        _errorMessage = _nfcSessionErrorMessage(e);
      });
    }
  }

  Future<void> _submitGuardianFromForm() async {
    final raw = _guardianUidCtrl.text.trim();
    if (raw.isEmpty) return;

    final String? reason = await _askManualGuardianReason();
    if (reason == null || !mounted) return;

    final normalized = normalizeTypedNfcUid(raw);
    _guardianUidCtrl.text = normalized;

    final scope = AppScope.of(context);
    final user = scope.authRepository.currentUser;
    await scope.localDatabase.logEmergencyAccess(
      patientUid: _patientDeviceUid ?? '',
      userId: user?.id,
      ownerUserId: user?.id,
      organizationId: user?.organizationId,
      reason: 'manual_guardian_uid: $reason',
    );
    if (!mounted) return;

    await _submitGuardian(normalized);
  }

  Future<void> _submitGuardian(String guardianUid) async {
    if (_patientDeviceUid == null || _patientDeviceUid!.isEmpty) {
      final isEs = AppStrings.of(context).isEs;
      setState(() {
        _scanning = false;
        _nfcListening = false;
        _errorMessage = isEs
            ? 'No se ha leído el dispositivo del paciente. Vuelva al paso 1.'
            : 'Patient device has not been read. Return to step 1.';
      });
      return;
    }

    setState(() {
      _scanning = true;
      _nfcListening = false;
      _errorMessage = null;
    });
    try {
      final patient = await AppScope.of(context).patientRepository.scanDevice(
        _patientDeviceUid!,
        guardianDeviceUid: guardianUid,
      );
      if (!mounted) return;
      await _openWithPending(patient);
    } on ApiException catch (e) {
      if (!mounted) return;
      final String? retired = _retiredTagMessage(e);
      if (retired != null) await _rememberRetired(_patientDeviceUid!);
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _errorMessage = retired ?? _apiErrorMessage(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _errorMessage = AppStrings.of(context).nfcApiGenericError;
      });
    }
  }

  static bool _isGuardianCheck(ApiException e) =>
      ApiErrorCode.isGuardianCheck(e.code);

  String _apiErrorMessage(ApiException e) {
    final s = AppStrings.of(context);
    final described = ApiErrorCode.describe(e.code, isEs: s.isEs);
    if (described != null) return described;
    if (e.statusCode == 404) return s.nfcApiNotFound;
    if (e.statusCode == 401 || e.statusCode == 403) {
      return s.nfcApiUnauthorized;
    }
    if (e.statusCode != null && e.statusCode! >= 500) {
      return s.nfcApiServerError;
    }
    return s.nfcApiGenericError;
  }

  /// Opens the profile with this user's unsent copy of the patient when there
  /// is one, instead of the copy just read (see [chooseProfileCopy]).
  /// [noticeAsRead] is shown when it opens with the copy just read.
  Future<void> _openWithPending(
    PatientFullRecord read, {
    bool readOnly = false,
    bool offline = false,
    String? noticeAsRead,
  }) async {
    final ProfileCopy copy = await chooseProfileCopy(
      AppScope.of(context),
      read,
      readOnly: readOnly,
    );
    if (!mounted) return;
    if (noticeAsRead != null && identical(copy.record, read)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(noticeAsRead),
        ),
      );
    }
    showPendingNotice(context, copy.notice);
    await _openProfile(copy.record, readOnly: copy.readOnly, offline: offline);
  }

  Future<void> _openProfile(
    PatientFullRecord patient, {
    bool readOnly = false,
    bool offline = false,
    bool emergency = false,
  }) async {
    setState(() {
      _scanning = false;
      _nfcListening = false;
    });
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PatientProfileScreen(
          patient: patient,
          readOnly: readOnly,
          offline: offline,
          emergency: emergency,
        ),
      ),
    );
    if (mounted) _resetToStep1(keepPatientUid: false);
  }

  void _backToStep1() => _resetToStep1(keepPatientUid: true);

  void _resetToStep1({required bool keepPatientUid}) {
    setState(() {
      _step2 = false;
      _onlineTriage = null;
      _offlineTriage = null;
      _offlineGuardianRequired = false;
      _patientDeviceUid = null;
      if (!keepPatientUid) _patientUidCtrl.clear();
      _guardianUidCtrl.clear();
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                SharedReadNfcHeader(
                  title: (_step2 || _offlineGuardianRequired)
                      ? s.scanGuardianTitle
                      : s.readWristbandTitle,
                  onBack: _step2
                      ? _backToStep1
                      : () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: _offlineGuardianRequired
                      ? _buildOfflineGuardianGate(s)
                      : (_step2 ? _buildGuardianStep(s) : _buildPatientStep(s)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCancelButton(AppStrings s) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: OutlinedButton(
        onPressed: _cancelScan,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.white,
          side: const BorderSide(color: AppColors.white),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Text(s.cancel),
      ),
    );
  }

  Widget _buildPatientStep(AppStrings s) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 36, 20, 24),
      child: Column(
        children: [
          _NfcButton(
            scanning: _scanning,
            onTap: _scanning ? null : _scanPatient,
          ),
          const SizedBox(height: 28),
          Text(
            _scanning ? s.scanning : s.scanPatientHeadline,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _scanning ? s.nfcScanningHint : s.scanPatientHint,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (_nfcListening) _buildCancelButton(s),

          if (_errorMessage != null) ...[
            const SizedBox(height: 16),
            _ErrorBanner(message: _errorMessage!),
          ],

          const SizedBox(height: 28),

          _ManualUidPanel(
            label: s.manualPatientUidLabel,
            hint: s.manualPatientUidHint,
            controller: _patientUidCtrl,
            expanded: _manualPanelExpanded,
            onToggle: () =>
                setState(() => _manualPanelExpanded = !_manualPanelExpanded),
            onSubmit: _scanning ? null : _submitPatientFromForm,
          ),
        ],
      ),
    );
  }

  Widget _buildEmergencyAccessCard(AppStrings s) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: _scanning ? null : _confirmEmergencyAccess,
              icon: const Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: AppColors.white,
              ),
              label: Text(
                s.emergencyAccessTitle,
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            s.emergencyAccessSummaryHint,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 12,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOfflineGuardianGate(AppStrings s) {
    final isEs = s.isEs;
    final triage = _offlineTriage;
    final name = triage == null
        ? ''
        : '${triage.firstName} ${triage.lastName}'.trim();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle,
                  color: AppColors.white,
                  size: 14,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    s.patientWristbandReady,
                    style: const TextStyle(
                      color: AppColors.white,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _NfcButton(
            scanning: _scanning,
            onTap: _scanning ? null : _scanGuardianOffline,
            color: AppColors.accent,
            iconColor: AppColors.white,
          ),
          const SizedBox(height: 28),
          Text(
            _scanning ? s.scanning : s.scanGuardianHeadline,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _scanning
                ? s.nfcScanningHint
                : (isEs
                      ? '$name es menor de edad. Se requiere el dispositivo del cuidador para ver la historia completa.'
                      : '$name is a minor. The guardian device is required to see the full record.'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 14,
              height: 1.35,
            ),
          ),
          if (_nfcListening) _buildCancelButton(s),

          if (_errorMessage != null) ...[
            const SizedBox(height: 16),
            _ErrorBanner(message: _errorMessage!),
          ],

          const SizedBox(height: 28),

          _buildEmergencyAccessCard(s),
        ],
      ),
    );
  }

  Widget _buildGuardianStep(AppStrings s) {
    final isEs = s.isEs;
    final triage = _onlineTriage;
    final name = triage == null
        ? ''
        : '${triage.firstName} ${triage.lastName}'.trim();
    final subtitle = _scanning
        ? s.nfcScanningHint
        : (name.isNotEmpty
              ? (isEs
                    ? '$name es menor de edad. Para ver su historia, acerque el dispositivo del acudiente.'
                    : '$name is a minor. Hold the guardian device near the device to view the record.')
              : (isEs
                    ? 'Este paciente es menor de edad. Para ver su historia, acerque el dispositivo del acudiente.'
                    : 'This patient is a minor. Hold the guardian device near the device to view the record.'));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle,
                  color: AppColors.white,
                  size: 14,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    s.patientWristbandReady,
                    style: const TextStyle(
                      color: AppColors.white,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _NfcButton(
            scanning: _scanning,
            onTap: _scanning ? null : _scanGuardian,
            color: AppColors.accent,
            iconColor: AppColors.white,
          ),
          const SizedBox(height: 28),
          Text(
            _scanning ? s.scanning : s.scanGuardianHeadline,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (_nfcListening) _buildCancelButton(s),

          if (_errorMessage != null) ...[
            const SizedBox(height: 16),
            _ErrorBanner(message: _errorMessage!),
          ],

          const SizedBox(height: 28),

          _ManualUidPanel(
            label: s.manualGuardianUidLabel,
            hint: s.manualGuardianUidHint,
            controller: _guardianUidCtrl,
            expanded: _manualPanelExpanded,
            onToggle: () =>
                setState(() => _manualPanelExpanded = !_manualPanelExpanded),
            onSubmit: _scanning ? null : _submitGuardianFromForm,
          ),

          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: _scanning
                ? null
                : () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LossOfWristbandScreen(),
                      ),
                    );
                  },
            icon: const Icon(Icons.search, size: 18, color: AppColors.white),
            label: Text(
              isEs
                  ? '¿El acudiente no tiene su dispositivo NFC? Buscar paciente'
                  : 'Guardian does not have their NFC device? Search patient',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.white,
              ),
            ),
          ),

          if (_onlineTriage != null) ...[
            const SizedBox(height: 16),
            _buildEmergencyAccessCard(s),
          ],
        ],
      ),
    );
  }
}

class _NfcButton extends StatelessWidget {
  const _NfcButton({
    required this.scanning,
    required this.onTap,
    this.color = AppColors.warningStrong,
    this.iconColor = AppColors.white,
  });

  final bool scanning;
  final VoidCallback? onTap;
  final Color color;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: scanning ? s.scanning : s.scanWristband,
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.07),
              ),
            ),
            Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.45),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: scanning
                  ? Center(
                      child: SizedBox(
                        width: 38,
                        height: 38,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: iconColor,
                        ),
                      ),
                    )
                  : Icon(Icons.nfc, size: 50, color: iconColor),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManualUidPanel extends StatelessWidget {
  const _ManualUidPanel({
    required this.label,
    required this.hint,
    required this.controller,
    required this.expanded,
    required this.onToggle,
    required this.onSubmit,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            expanded: expanded,
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.keyboard_outlined,
                      size: 18,
                      color: AppColors.white,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: AppColors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    label: label,
                    child: TextField(
                      controller: controller,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                      decoration: InputDecoration(
                        constraints: const BoxConstraints(minHeight: 48),
                        hintText: hint,
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontSize: 13,
                          fontFamily: 'monospace',
                        ),
                        filled: true,
                        fillColor: Colors.black.withValues(alpha: 0.14),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: AppColors.white,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: double.infinity,
                      minHeight: 48,
                    ),
                    child: OutlinedButton(
                      onPressed: onSubmit,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        side: const BorderSide(color: AppColors.white),
                      ),
                      child: Text(
                        AppStrings.of(context).useManualUid,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.riskRed,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.white.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.white, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.white, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
