// lib/src/features/nfc/presentation/register/register_nfc_screen.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/di/app_scope.dart';
import '../../../../design/tokens/app_colors.dart';
import '../../../../shared/widgets/hwb_logo.dart';
import '../../../../shared/widgets/locale_switcher.dart';
import '../../../../shared/widgets/screen_bottom_handle.dart';
import '../../domain/patient_record.dart';
import '../../domain/register_draft.dart';
import '../../../../core/nfc/nfc_payload_codec.dart';
import '../../../../core/nfc/nfc_triage_payload.dart';
import '../../../../core/nfc/nfc_payload_service.dart';
import '../../../../core/nfc/nfc_service.dart';
import '../../../../core/utils/app_logger.dart';
import '../nfc_guided_write.dart';
import '../add_consultation_screen.dart';
import '../add_vaccine_screen.dart';
import 'steps/step2_guardian.dart';
import 'steps/step3_patient_data.dart';
import 'steps/step4_background.dart';
import 'steps/step5_review.dart';
import 'steps/step6_success.dart';
import '../../../../core/i18n/app_strings.dart';

class RegisterNfcScreen extends StatefulWidget {
  const RegisterNfcScreen({super.key});

  @visibleForTesting
  static Future<HwbChipReadResult> Function()? overrideReadHwbChip;

  @visibleForTesting
  static NfcPayloadService Function(NfcPayloadCodec codec)?
  overrideServiceBuilder;
  @override
  State<RegisterNfcScreen> createState() => _RegisterNfcScreenState();
}

class _RegisterNfcScreenState extends State<RegisterNfcScreen> {
  int _step = 0;
  final RegisterDraft _draft = RegisterDraft();

  late final String _patientId = const Uuid().v4();

  PatientFullRecord? _savedRecord;
  String? _lastConsultationTime;
  String? _lastVaccineTime;

  /// The devices the last write left unwritten, and why. Empty once all are.
  List<UnwrittenDevice> _unwritten = const <UnwrittenDevice>[];

  /// What the patient-data step has typed but not yet saved to the draft.
  final UnsavedInputProbe _patientDataInput = UnsavedInputProbe();

  /// Tells the step on screen that the system back is leaving it, so it keeps
  /// what was entered, as its own "Atrás" does.
  final _SystemBack _systemBack = _SystemBack();

  @override
  void dispose() {
    _systemBack.dispose();
    super.dispose();
  }

  bool get _isMinor {
    final dob = _draft.dob;
    if (dob == null) return true;
    final today = DateTime.now();
    var age = today.year - dob.year;
    if (today.month < dob.month ||
        (today.month == dob.month && today.day < dob.day)) {
      age--;
    }
    return age < 18;
  }

  void _next() {
    if (_step < 4) setState(() => _step++);
  }

  void _stepBack() async {
    if (_step > 0) {
      setState(() => _step--);
    } else {
      await _goToHomeDirectly();
    }
  }

  Future<void> _handleSystemPop() async {
    if (_step >= 5) {
      Navigator.of(context).pop();
      return;
    }

    if (_step == 4) {
      await _confirmLeaveHub();
      return;
    }

    if (_step > 0) {
      _systemBack.notify();
      setState(() => _step--);
    } else {
      await _goToHomeDirectly();
    }
  }

  /// The hub after "Confirmar" is not the end: the record is on this phone,
  /// but no device has its data yet. Leaving asks first and offers to write.
  Future<void> _confirmLeaveHub() async {
    final s = AppStrings.of(context);
    final bool? writeNow = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.devicesNotWrittenTitle),
        content: Text(s.devicesNotWrittenBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.leaveWithoutWriting),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.writeNow),
          ),
        ],
      ),
    );
    if (writeNow == null || !mounted) return;
    if (writeNow) {
      await _finalize();
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<bool> _confirmDiscard() async {
    if (_savedRecord != null || _step >= 4) {
      return true;
    }

    final s = AppStrings.of(context);
    final isEs = s.isEs;

    // What the patient-data step shows is in the draft only after
    // "Continuar": ask about it too.
    if (_draft.firstName.isEmpty &&
        _draft.documentNumber.isEmpty &&
        !_patientDataInput.hasUnsavedInput) {
      return true;
    }

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEs ? '¿Descartar registro?' : 'Discard registration?'),
        content: Text(
          isEs
              ? 'Si regresa ahora, se perderán todos los datos ingresados en el formulario.'
              : 'If you leave now, all entered information will be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              isEs ? 'Descartar' : 'Discard',
              style: const TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  Future<void> _goToHomeDirectly() async {
    final canLeave = await _confirmDiscard();
    if (!canLeave || !mounted) return;

    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _confirm() async {
    final draftRecord = _draft.toRecord();
    final record = PatientFullRecord(
      patientId: _patientId,
      deviceUid: draftRecord.deviceUid,
      patientInfo: draftRecord.patientInfo,
      guardianInfo: draftRecord.guardianInfo,
      guardian2Info: draftRecord.guardian2Info,
      backgroundHistory: draftRecord.backgroundHistory,
      allergies: draftRecord.allergies,
      medicalHistory: draftRecord.medicalHistory,
      vaccinationRecord: draftRecord.vaccinationRecord,
    );

    final scope = AppScope.of(context);
    var currentUser = scope.authRepository.currentUser;
    currentUser ??= await scope.authRepository.restoreSession();

    try {
      await scope.localDatabase.savePatient(
        record,
        ownerUserId: currentUser?.id,
        organizationId: currentUser?.organizationId,
        isSynced: false,
      );
    } catch (_) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      final isEs = s.isEs;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.error,
          content: Text(
            isEs
                ? 'No se pudo guardar el registro en este dispositivo.'
                : 'The record could not be saved on this device.',
          ),
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      _savedRecord = record;
      _step = 4;
    });
  }

  Future<void> _addConsultation() async {
    if (_savedRecord == null) return;
    final result = await Navigator.of(context).push<MedicalHistoryItem>(
      MaterialPageRoute(
        builder: (_) => AddConsultationScreen(
          patient: _savedRecord!,
          returnToProfile: true,
        ),
      ),
    );
    if (result != null) {
      final updated = PatientFullRecord(
        patientId: _savedRecord!.patientId,
        deviceUid: _savedRecord!.deviceUid,
        patientInfo: _savedRecord!.patientInfo,
        guardianInfo: _savedRecord!.guardianInfo,
        guardian2Info: _savedRecord!.guardian2Info,
        backgroundHistory: _savedRecord!.backgroundHistory,
        allergies: _savedRecord!.allergies,
        medicalHistory: [..._savedRecord!.medicalHistory, result],
        vaccinationRecord: _savedRecord!.vaccinationRecord,
      );
      await _persistLocally(updated);
      if (!mounted) return;
      setState(() => _lastConsultationTime = _formatTimeNow(context));
      final s = AppStrings.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.consultationSaved),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  Future<void> _addVaccine() async {
    if (_savedRecord == null) return;
    final result = await Navigator.of(context)
        .push<List<VaccinationRecordItem>>(
          MaterialPageRoute(
            builder: (_) =>
                AddVaccineScreen(patient: _savedRecord!, returnToProfile: true),
          ),
        );
    if (result != null && result.isNotEmpty) {
      final updated = PatientFullRecord(
        patientId: _savedRecord!.patientId,
        deviceUid: _savedRecord!.deviceUid,
        patientInfo: _savedRecord!.patientInfo,
        guardianInfo: _savedRecord!.guardianInfo,
        guardian2Info: _savedRecord!.guardian2Info,
        backgroundHistory: _savedRecord!.backgroundHistory,
        allergies: _savedRecord!.allergies,
        medicalHistory: _savedRecord!.medicalHistory,
        vaccinationRecord: [..._savedRecord!.vaccinationRecord, ...result],
      );
      await _persistLocally(updated);
      if (!mounted) return;
      setState(() => _lastVaccineTime = _formatTimeNow(context));
      final s = AppStrings.of(context);
      final isEs = s.isEs;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.length == 1
                ? s.vaccineSaved
                : (isEs
                      ? '${result.length} vacunas guardadas exitosamente ✓'
                      : '${result.length} vaccines saved successfully ✓'),
          ),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  Future<void> _persistLocally(PatientFullRecord record) async {
    final scope = AppScope.of(context);
    var currentUser = scope.authRepository.currentUser;
    currentUser ??= await scope.authRepository.restoreSession();

    try {
      final existingRecords = await scope.localDatabase.getAllRecords(
        ownerUserId: currentUser?.id,
      );
      final existing = existingRecords.where(
        (e) => e.patientId == record.patientId,
      );
      final bool alreadySynced = existing.isNotEmpty
          ? existing.first.isSynced
          : false;

      await scope.localDatabase.savePatient(
        record,
        ownerUserId: currentUser?.id,
        organizationId: currentUser?.organizationId,
        isSynced: alreadySynced,
      );
      if (mounted) setState(() => _savedRecord = record);
    } catch (_) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      final isEs = s.isEs;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.error,
          content: Text(
            isEs
                ? 'No se pudo actualizar el registro en este dispositivo.'
                : 'Could not update the record on this device.',
          ),
        ),
      );
    }
  }

  @visibleForTesting
  Future<void> finalizeForTest() => _finalize();

  /// "Grabar ahora" on the final screen: only the devices still unwritten.
  Future<void> _writeUnwrittenDevices() => _finalize(
    only: <RegisterDevice>{
      for (final UnwrittenDevice unwritten in _unwritten) unwritten.device,
    },
  );

  /// Writes the patient's devices, or with [only] just those, and goes to the
  /// final screen, which says which were left unwritten and why.
  Future<void> _finalize({Set<RegisterDevice>? only}) async {
    final scope = AppScope.of(context);
    final record = _savedRecord;
    if (record == null) {
      await _goToHomeDirectly();
      return;
    }

    final guardian1Uid = (record.guardianInfo.deviceUid ?? '').trim();
    final guardian2Uid = (record.guardian2Info?.deviceUid ?? '').trim();
    final hasTwoGuardians = guardian1Uid.isNotEmpty && guardian2Uid.isNotEmpty;
    final RegisterDevice guardian1 = hasTwoGuardians
        ? RegisterDevice.guardian1
        : RegisterDevice.guardian;
    final List<RegisterDevice> devices = <RegisterDevice>[
      RegisterDevice.patient,
      if (guardian1Uid.isNotEmpty) guardian1,
      if (guardian2Uid.isNotEmpty) RegisterDevice.guardian2,
    ].where((RegisterDevice d) => only == null || only.contains(d)).toList();

    List<UnwrittenDevice> noneWritten(
      DeviceWriteFailure why,
    ) => <UnwrittenDevice>[
      for (final RegisterDevice device in devices) UnwrittenDevice(device, why),
    ];

    final keyring = await scope.authRepository.getNfcKeyring();
    if (!mounted) return;

    if (keyring == null || !keyring.canWrite) {
      // Finishing silently looks like the chips were written. Say so, or the
      // patient leaves with a blank device nobody knows is blank.
      final bool expired = await scope.authRepository.isNfcSessionExpired();
      if (!mounted) return;
      _warnChipsNotWritten(
        expired
            ? (AppStrings.of(context).isEs
                  ? 'Su sesión expiró: el registro se guardó, pero los '
                        'dispositivos NFC no se grabaron. Inicie sesión y '
                        'grábelos desde el perfil.'
                  : 'Your session expired: the record was saved, but the NFC '
                        'devices were not written. Log in and write them from '
                        'the profile.')
            : (AppStrings.of(context).isEs
                  ? 'No hay clave NFC disponible: el registro se guardó, pero '
                        'los dispositivos no se grabaron.'
                  : 'No NFC key available: the record was saved, but the '
                        'devices were not written.'),
      );
      _completeFinalize(
        noneWritten(
          expired
              ? DeviceWriteFailure.sessionExpired
              : DeviceWriteFailure.noKey,
        ),
      );
      return;
    }

    final NfcPayloadCodec codec;
    try {
      codec = NfcPayloadCodec.fromKeyring(keyring: keyring);
    } catch (e, stack) {
      AppLogger.e('Anillo de llaves NFC inválido', error: e, stackTrace: stack);
      if (!mounted) return;
      _warnChipsNotWritten(
        AppStrings.of(context).isEs
            ? 'La clave NFC no es válida: el registro se guardó, pero los '
                  'dispositivos no se grabaron. Contacte al administrador.'
            : 'The NFC key is invalid: the record was saved, but the devices '
                  'were not written. Contact your administrator.',
      );
      _completeFinalize(noneWritten(DeviceWriteFailure.invalidKey));
      return;
    }
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    NfcPayloadService makeService() =>
        RegisterNfcScreen.overrideServiceBuilder?.call(codec) ??
        NfcPayloadService(
          codec: codec,
          onWritten: scope.localDatabase.recordNfcWriteMetric,
        );

    final List<UnwrittenDevice> unwritten = <UnwrittenDevice>[];

    if (devices.contains(RegisterDevice.patient)) {
      final patientOk = await showNfcGuidedWrite(
        context,
        title: isEs ? 'Dispositivo del paciente' : 'Patient device',
        instruction: isEs
            ? 'Acerque el dispositivo del paciente al teléfono'
            : 'Bring the patient device to the phone',
        write: () => makeService().writeTriagePayload(
          NfcTriagePayload.buildPatientPayload(record: record),
          expectedUid: record.deviceUid,
          newDevice: true,
        ),
      );
      if (!mounted) return;
      if (patientOk) {
        await scope.localDatabase.clearChipsDirty(
          record.patientId,
          patient: true,
        );
        if (!mounted) return;
      } else {
        unwritten.add(
          const UnwrittenDevice(
            RegisterDevice.patient,
            DeviceWriteFailure.notCompleted,
          ),
        );
      }
    }

    /// Writes one guardian device: null once written, else why it was not.
    Future<DeviceWriteFailure?> writeGuardianCard({
      required String expectedUid,
      required String title,
      required String instruction,
    }) async {
      // Check before asking for the tap, with the same payload budget the
      // write uses, on the smaller chip ADR-004 supports.
      final fitBuilder = guardianFitBuilder(record: record, codec: codec);
      final int ntag215Budget = guardianPayloadBudget(kNtag215NdefCapacity);
      final preFit = fitBuilder(ntag215Budget);

      if (!preFit.fits) {
        // The whole NDEF message, so it compares with the chip's capacity.
        final int neededBytes =
            preFit.estimatedBytes + (kNtag215NdefCapacity - ntag215Budget);
        final alertText = isEs
            ? 'El registro del menor supera la capacidad de un dispositivo '
                  'NTAG215 ($neededBytes B requeridos > '
                  '$kNtag215NdefCapacity B). Utilice un dispositivo NTAG216 '
                  'como dispositivo del cuidador.'
            : 'The minor\'s record exceeds the capacity of an NTAG215 device '
                  '($neededBytes B needed > $kNtag215NdefCapacity B). '
                  'Please use an NTAG216 device as the guardian device.';

        final useLargerCard = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              isEs
                  ? 'Se requiere un dispositivo NTAG216'
                  : 'NTAG216 device required',
            ),
            content: Text(alertText),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(isEs ? 'Omitir' : 'Skip'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(isEs ? 'Tengo NTAG216' : 'I have NTAG216'),
              ),
            ],
          ),
        );

        if (useLargerCard != true) return DeviceWriteFailure.needsNtag216;
        if (!mounted) return DeviceWriteFailure.notCompleted;
      }

      final ok = await showNfcGuidedWrite(
        context,
        title: title,
        instruction: instruction,
        write: () => makeService().writeGuardianRecord(
          buildFit: fitBuilder,
          expectedUid: expectedUid,
          patientId: record.patientId,
          newDevice: true,
        ),
      );
      return ok ? null : DeviceWriteFailure.notCompleted;
    }

    if (devices.contains(guardian1)) {
      final DeviceWriteFailure? failure = await writeGuardianCard(
        expectedUid: guardian1Uid,
        title: hasTwoGuardians
            ? (isEs ? 'Dispositivo del cuidador 1' : 'Guardian device 1')
            : (isEs ? 'Dispositivo del cuidador' : 'Guardian device'),
        instruction: hasTwoGuardians
            ? (isEs
                  ? 'Acerque el dispositivo del cuidador 1 al teléfono'
                  : 'Bring guardian device 1 to the phone')
            : (isEs
                  ? 'Acerque el dispositivo del cuidador al teléfono'
                  : 'Bring the guardian device to the phone'),
      );
      if (!mounted) return;
      if (failure != null) unwritten.add(UnwrittenDevice(guardian1, failure));
    }

    if (devices.contains(RegisterDevice.guardian2)) {
      final DeviceWriteFailure? failure = await writeGuardianCard(
        expectedUid: guardian2Uid,
        title: isEs ? 'Dispositivo del cuidador 2' : 'Guardian device 2',
        instruction: isEs
            ? 'Acerque el dispositivo del cuidador 2 al teléfono'
            : 'Bring guardian device 2 to the phone',
      );
      if (!mounted) return;
      if (failure != null) {
        unwritten.add(UnwrittenDevice(RegisterDevice.guardian2, failure));
      }
    }

    // One mark covers every guardian device: clear it only once none is left
    // unwritten, or the one still blank would stop showing as pending.
    final bool triedGuardians = devices.any(
      (RegisterDevice d) => d != RegisterDevice.patient,
    );
    final bool guardiansLeft = unwritten.any(
      (UnwrittenDevice u) => u.device != RegisterDevice.patient,
    );
    if (triedGuardians && !guardiansLeft) {
      await scope.localDatabase.clearChipsDirty(
        record.patientId,
        guardian: true,
      );
      if (!mounted) return;
    }

    _completeFinalize(unwritten);
  }

  /// Reads the device about to be this new patient's guardian device. Each
  /// minor needs one of their own: it holds a single copy, and offline it
  /// opens that copy. See [_readNewDevice].
  Future<String?> _readNewGuardianDevice() =>
      _readNewDevice(forGuardianDevice: true);

  /// Reads the device about to be this new patient's patient device. See
  /// [_readNewDevice].
  Future<String?> _readNewPatientDevice() =>
      _readNewDevice(forGuardianDevice: false);

  /// Reads a device about to be this new patient's, and returns its UID. With
  /// the NFC key the device's data is checked: one that already belongs to a
  /// patient (a patient device, another minor's guardian device) or holds HWB
  /// data no key in the ring can open is refused: null, with a message.
  /// Without the key only the UID is read; the write at the end refuses it
  /// then.
  Future<String?> _readNewDevice({required bool forGuardianDevice}) async {
    final keyring = await AppScope.of(context).authRepository.getNfcKeyring();
    if (keyring == null || keyring.isEmpty) return NfcService.readDeviceUid();
    final HwbChipReadResult chip =
        await (RegisterNfcScreen.overrideReadHwbChip?.call() ??
            NfcPayloadService(
              codec: NfcPayloadCodec.fromKeyring(keyring: keyring),
            ).readHwbChip());
    if (chip.kind == HwbChipKind.none) return chip.uid;
    if (!mounted) return null;
    final bool isEs = AppStrings.of(context).isEs;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.error,
        duration: const Duration(seconds: 6),
        content: Text(
          deviceInUseMessage(
            isEs: isEs,
            // In the guardian step any HWB device gets the guardian wording:
            // each minor needs a device of their own.
            patientDevice:
                !forGuardianDevice && chip.kind == HwbChipKind.triage,
            unreadable: chip.kind == HwbChipKind.unreadable,
          ),
        ),
      ),
    );
    return null;
  }

  /// Tells the user the record was saved but the chips were not written.
  ///
  /// The chips stay marked dirty, so they can be written later from the
  /// patient profile; what must not happen is finishing in silence.
  void _warnChipsNotWritten(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  /// Goes to the final screen: sealed only if [unwritten] is empty.
  void _completeFinalize(List<UnwrittenDevice> unwritten) {
    final scope = AppScope.of(context);
    unawaited(scope.syncEngine.syncAll());
    if (mounted) {
      setState(() {
        _unwritten = unwritten;
        _step = 5;
      });
    }
  }

  String _formatTimeNow(BuildContext context) {
    final s = AppStrings.of(context);
    final n = DateTime.now();
    final h = n.hour;
    final m = n.minute.toString().padLeft(2, '0');
    final period = h < 12 ? s.timeAm : s.timePm;
    final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '${s.today}, $h12:$m $period';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final onSuccess = _step >= 4;

    // On the hub (4) the devices are not written yet: ask before leaving.
    final canPopDirectly = _step >= 5;

    return PopScope(
      canPop: canPopDirectly,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;
        await _handleSystemPop();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F8FB),
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _WizardHeader(
                    title: s.newPatient,
                    onBack: onSuccess ? null : _goToHomeDirectly,
                    stepText: onSuccess ? null : '${_step + 1}/4',
                  ),
                  if (!onSuccess) _ProgressBar(step: _step, total: 4),
                  Expanded(child: _buildStep()),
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
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case 0:
        return Step3PatientData(
          draft: _draft,
          onBack: _stepBack,
          onContinue: _next,
          unsavedInput: _patientDataInput,
          readDevice: _readNewPatientDevice,
        );
      case 1:
        return Step2Guardian(
          draft: _draft,
          requiredForMinor: _isMinor,
          onBack: _stepBack,
          onContinue: _next,
          readDevice: _readNewGuardianDevice,
          systemBack: _systemBack,
        );
      case 2:
        return Step4Background(
          draft: _draft,
          onBack: _stepBack,
          onContinue: _next,
          systemBack: _systemBack,
        );
      case 3:
        return Step5Review(
          draft: _draft,
          onBack: _stepBack,
          onConfirm: _confirm,
        );
      case 4:
        final role = AppScope.of(context).authRepository.currentUser?.role;
        return Step6Success(
          patient: _savedRecord!,
          onAddConsultation: _addConsultation,
          onAddVaccine: _addVaccine,
          onFinish: _finalize,
          lastConsultationTime: _lastConsultationTime,
          lastVaccineTime: _lastVaccineTime,
          canAddConsultation: role?.canAddConsultation ?? true,
        );
      case 5:
        // "Sellados" only when every device was written; otherwise the
        // devices left unwritten, why, and "Grabar ahora" for just those.
        return Step6Success(
          patient: _savedRecord!,
          sealed: _unwritten.isEmpty,
          unwritten: _unwritten,
          onGoHome: _goToHomeDirectly,
          onAddConsultation: () {},
          onAddVaccine: () {},
          onFinish: _writeUnwrittenDevices,
          lastConsultationTime: _lastConsultationTime,
          lastVaccineTime: _lastVaccineTime,
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _SystemBack extends ChangeNotifier {
  void notify() => notifyListeners();
}

class _WizardHeader extends StatelessWidget {
  const _WizardHeader({required this.title, this.onBack, this.stepText});
  final String title;
  final VoidCallback? onBack;
  final String? stepText;
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
      child: Row(
        children: [
          if (onBack != null)
            Material(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: onBack,
                borderRadius: BorderRadius.circular(10),
                child: const SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    Icons.arrow_back,
                    color: AppColors.white,
                    size: 20,
                  ),
                ),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.all(4),
              child: HwbLogo(size: 32, onDark: true),
            ),
          const SizedBox(width: 8),
          if (onBack != null) const HwbLogo(size: 38, onDark: true),
          Expanded(
            child: Center(
              child: Text(
                title,
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (stepText != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                stepText!,
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          const LocaleSwitcher(),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.step, required this.total});
  final int step;
  final int total;
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 6,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: List.generate(
          total,
          (i) => Expanded(
            child: Container(
              margin: EdgeInsets.only(right: i == total - 1 ? 0 : 4),
              decoration: BoxDecoration(
                color: i <= step ? AppColors.primary : const Color(0xFFE3E5EA),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
