// lib/src/features/nfc/presentation/add_consultation_screen.dart
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/nfc/nfc_service.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error_codes.dart';
import '../../../core/utils/clinical_time.dart';
import '../../../design/tokens/app_colors.dart';
import '../../../shared/widgets/discard_changes_dialog.dart';
import '../domain/patient_record.dart';
import 'shared_read_nfc_header.dart';
import './profile/shared/voice_text_area.dart';
import 'patient_allergy_banner.dart';

/// Screen for adding a medical consultation (MedicalHistoryItem) to a patient.
/// Covers every field of MedicalHistoryItem from patient.py.
/// diagnosis[] is always sent as [] — the backend LLM fills it.
class AddConsultationScreen extends StatefulWidget {
  const AddConsultationScreen({
    super.key,
    this.patient,
    this.returnToProfile = false,
  });

  final PatientFullRecord? patient;
  final bool returnToProfile;

  @override
  State<AddConsultationScreen> createState() => _AddConsultationScreenState();
}

class _AddConsultationScreenState extends State<AddConsultationScreen> {
  PatientFullRecord? _patient;
  MedicalHistoryItem? _createdConsultation;
  bool _scanning = false;
  String? _scanError;
  bool _isSaving = false;
  bool _saved = false;

  // ── Encounter metadata ────────────────────────────────────────────────────
  DateTime _startDateTime = DateTime.now();
  DateTime? _endDateTime;
  String _careModality = '01';
  String _serviceGroup = '01';
  String _careEnvironment = '05';

  // ── Practitioner (Res. 866 Elems. 49.1, 49.2) ────────────────────────────
  String _practitionerDocType = 'CC';
  final _practitionerDocCtrl = TextEditingController();
  final _practitionerNameCtrl = TextEditingController();
  bool _practitionerPrefilled = false;

  // ── Provider (Res. 866 Elem. 16) ─────────────────────────────────────────
  final _providerRepsCtrl = TextEditingController();
  final _providerNameCtrl = TextEditingController();

  // ── Payer (Res. 866 Elems. 15.1, 15.2) ───────────────────────────────────
  final TextEditingController _payerNameCtrl = TextEditingController();

  // ── Clinical evaluation ───────────────────────────────────────────────────
  final _historyCtrl = TextEditingController(); // historyOfCurrentIllness
  final _physicalExamCtrl =
      TextEditingController(); // generalPhysicalExamination
  final _systemsCtrl = TextEditingController(); // systemsExamination
  final _treatmentCtrl = TextEditingController(); // treatmentPlanObservations

  // ── Diagnosis type ────────────────────────────────────────────────────────
  String _diagnosisType = '01';

  // ── Discharge disposition (Elem. 41) ─────────────────────────────────────
  String? _dischargeDisposition;

  // ── Prescriptions (MedicationRequestRDA) ─────────────────────────────────
  final List<_PrescriptionDraft> _prescriptions = <_PrescriptionDraft>[];

  /// After a save stopped by a medication without a name: mark the empty ones.
  bool _prescriptionsChecked = false;

  // ── Leaving with something written ───────────────────────────────────────
  /// The fields typed into, which [_formValues] compares with the choices.
  late final List<TextEditingController> _textFields = <TextEditingController>[
    _practitionerDocCtrl,
    _practitionerNameCtrl,
    _providerRepsCtrl,
    _providerNameCtrl,
    _payerNameCtrl,
    _historyCtrl,
    _physicalExamCtrl,
    _systemsCtrl,
    _treatmentCtrl,
  ];
  late final Listenable _textEdits = Listenable.merge(_textFields);

  /// How the form opened, once the practitioner and the payer were filled in.
  List<Object?>? _initialForm;

  @override
  void initState() {
    super.initState();
    _patient = widget.patient;
    _historyCtrl.addListener(_onHistoryChanged);
  }

  void _addPrescription() {
    setState(() => _prescriptions.add(_PrescriptionDraft()));
  }

  void _removePrescription(int index) {
    setState(() => _prescriptions.removeAt(index).dispose());
  }

  bool _hasValidDocumentNumber(String? rawDoc) {
    final doc = rawDoc?.trim() ?? '';
    if (doc.isEmpty || doc == '0') return false;
    if (RegExp(r'^10{5,}\d+$').hasMatch(doc)) return false;
    if (RegExp(r'^(\d)\1{5,}$').hasMatch(doc)) return false;
    return true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_payerNameCtrl.text.isEmpty) {
      final s = AppStrings.of(context);
      final isEs = s.isEs;
      _payerNameCtrl.text = isEs ? 'No asegurado' : 'Uninsured';
    }

    if (!_practitionerPrefilled) {
      _practitionerPrefilled = true;
      final user = AppScope.of(context).authRepository.currentUser;
      if (user != null) {
        const validDocTypes = {'CC', 'CE', 'PA', 'TI', 'RC', 'MS'};
        if (validDocTypes.contains(user.documentType)) {
          _practitionerDocType = user.documentType;
        }
        if (_practitionerDocCtrl.text.isEmpty &&
            _hasValidDocumentNumber(user.documentNumber)) {
          _practitionerDocCtrl.text = user.documentNumber!.trim();
        }
        if (_practitionerNameCtrl.text.isEmpty && user.fullName.isNotEmpty) {
          _practitionerNameCtrl.text = user.fullName;
        }
        if (_providerNameCtrl.text.isEmpty &&
            user.organizationName != null &&
            user.organizationName!.trim().isNotEmpty) {
          _providerNameCtrl.text = user.organizationName!.trim();
        }
      }
    }
    _initialForm ??= _formValues();
  }

  /// Everything the clinician can write or choose, to compare with
  /// [_initialForm].
  List<Object?> _formValues() => <Object?>[
    _startDateTime,
    _endDateTime,
    _careModality,
    _serviceGroup,
    _careEnvironment,
    _practitionerDocType,
    _diagnosisType,
    _dischargeDisposition,
    for (final TextEditingController c in _textFields) c.text.trim(),
  ];

  /// Something written or chosen that leaving now would lose. Once the
  /// consultation is saved, nothing is.
  bool get _hasUnsavedChanges =>
      !_saved &&
      (_prescriptions.any((_PrescriptionDraft p) => p.hasText) ||
          !listEquals(_formValues(), _initialForm));

  Future<void> _confirmLeave() async {
    final s = AppStrings.of(context);
    final bool discard = await confirmDiscardChanges(
      context,
      title: s.discardWrittenTitle,
      message: s.discardConsultationMsg,
    );
    if (discard && mounted) Navigator.of(context).pop(_createdConsultation);
  }

  void _onHistoryChanged() => setState(() {});

  @override
  void dispose() {
    _historyCtrl.removeListener(_onHistoryChanged);
    _practitionerDocCtrl.dispose();
    _practitionerNameCtrl.dispose();
    _providerRepsCtrl.dispose();
    _providerNameCtrl.dispose();
    _payerNameCtrl.dispose();
    _historyCtrl.dispose();
    _physicalExamCtrl.dispose();
    _systemsCtrl.dispose();
    _treatmentCtrl.dispose();
    for (final p in _prescriptions) {
      p.dispose();
    }
    super.dispose();
  }

  bool get _isFormValid => _historyCtrl.text.trim().isNotEmpty;

  // ── NFC scan ──────────────────────────────────────────────────────────────

  Future<void> _scanPatient() async {
    final s = AppStrings.of(context);
    setState(() {
      _scanning = true;
      _scanError = null;
    });
    final repo = AppScope.of(context).patientRepository;
    try {
      final uid = await NfcService.readDeviceUid();
      final patient = await repo.scanDevice(uid);
      if (mounted) setState(() => _patient = patient);
    } on NfcNotAvailableException {
      if (mounted) setState(() => _scanError = s.nfcNotAvailableHint);
    } on ApiException catch (e) {
      if (mounted) {
        setState(
          () => _scanError =
              ApiErrorCode.describe(e.code, isEs: s.isEs) ?? e.message,
        );
      }
    } catch (e) {
      if (mounted) setState(() => _scanError = e.toString());
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  // ── Save ──────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (_patient == null || _isSaving) return;
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    final now = DateTime.now();

    // fe-consulta-fin-antes-de-inicio: Validaciones de coherencia temporal
    if (_startDateTime.isAfter(now)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEs
                ? 'La hora de inicio no puede ser una fecha/hora futura.'
                : 'Start time cannot be in the future.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (_endDateTime != null) {
      if (_endDateTime!.isBefore(_startDateTime)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEs
                  ? 'La hora de fin no puede ser anterior a la hora de inicio.'
                  : 'End time cannot be earlier than start time.',
            ),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }

      if (_endDateTime!.isAfter(now)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEs
                  ? 'La hora de fin no puede ser una fecha/hora futura.'
                  : 'End time cannot be in the future.',
            ),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }
    }

    final int unnamed = _prescriptions.indexWhere(
      (_PrescriptionDraft p) => p.hasText && !p.hasName,
    );
    if (unnamed >= 0) {
      setState(() => _prescriptionsChecked = true);
      _prescriptions[unnamed].nameFocus.requestFocus();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.prescriptionNameMissing),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    final practDoc = _practitionerDocCtrl.text.trim();
    final practName = _practitionerNameCtrl.text.trim();
    final PractitionerInfo? practitioner = practName.isNotEmpty
        ? PractitionerInfo(
            documentType: _practitionerDocType,
            documentNumber: practDoc,
            name: practName,
          )
        : null;

    final provReps = _providerRepsCtrl.text.trim();
    final provName = _providerNameCtrl.text.trim();
    final ProviderInfo? provider = provName.isNotEmpty
        ? ProviderInfo(
            repsCode: provReps.isEmpty ? '0' : provReps,
            name: provName,
          )
        : null;

    final payerName = _payerNameCtrl.text.trim();
    final PayerInfo? payer = payerName.isNotEmpty
        ? PayerInfo(name: payerName)
        : null;

    final treatmentText = _treatmentCtrl.text.trim();

    final newConsultation = MedicalHistoryItem(
      encounterIdentifier: const Uuid().v4(),
      type: 'Consultation',
      startDateTime: toIso8601WithOffset(_startDateTime),
      endDateTime: _endDateTime == null
          ? null
          : toIso8601WithOffset(_endDateTime!),
      careModality: _careModality,
      serviceGroup: _serviceGroup,
      careEnvironment: _careEnvironment,
      practitioner: practitioner,
      provider: provider,
      payer: payer,
      clinicalEvaluation: ClinicalEvaluation(
        historyOfCurrentIllness: _historyCtrl.text.trim().isNotEmpty
            ? _historyCtrl.text.trim()
            : null,
        generalPhysicalExamination: _physicalExamCtrl.text.trim().isNotEmpty
            ? _physicalExamCtrl.text.trim()
            : null,
        systemsExamination: _systemsCtrl.text.trim().isNotEmpty
            ? _systemsCtrl.text.trim()
            : null,
        treatmentPlanObservations: treatmentText.isNotEmpty
            ? treatmentText
            : null,
      ),
      diagnosis: <DiagnosisItem>[],
      diagnosisType: _diagnosisType,
      dischargeDisposition: (_dischargeDisposition?.isEmpty ?? true)
          ? null
          : _dischargeDisposition,
      riskFactors: <RiskFactor>[],
      prescriptions: _prescriptions
          .where((p) => p.hasName)
          .map(
            (p) => MedicationRequestItem(
              medicationName: p.nameCtrl.text.trim(),
              dosage: p.dosageCtrl.text.trim().isNotEmpty
                  ? p.dosageCtrl.text.trim()
                  : null,
              frequency: p.frequencyCtrl.text.trim().isNotEmpty
                  ? p.frequencyCtrl.text.trim()
                  : null,
              duration: p.durationCtrl.text.trim().isNotEmpty
                  ? p.durationCtrl.text.trim()
                  : null,
              route: p.routeCtrl.text.trim().isNotEmpty
                  ? p.routeCtrl.text.trim()
                  : null,
              notes: p.notesCtrl.text.trim().isNotEmpty
                  ? p.notesCtrl.text.trim()
                  : null,
              status: 'active',
              intent: 'order',
            ),
          )
          .toList(),
    );

    final updatedRecord = PatientFullRecord(
      patientId: _patient!.patientId,
      deviceUid: _patient!.deviceUid,
      patientInfo: _patient!.patientInfo,
      guardianInfo: _patient!.guardianInfo,
      guardian2Info: _patient!.guardian2Info,
      backgroundHistory: _patient!.backgroundHistory,
      allergies: _patient!.allergies,
      medicalHistory: [..._patient!.medicalHistory, newConsultation],
      vaccinationRecord: _patient!.vaccinationRecord,
      recordVersion: _patient!.recordVersion,
    );

    try {
      final scope = AppScope.of(context);
      var currentUser = scope.authRepository.currentUser;
      currentUser ??= await scope.authRepository.restoreSession();

      await scope.localDatabase.savePatient(
        updatedRecord,
        ownerUserId: currentUser?.id,
        organizationId: currentUser?.organizationId,
      );
      await scope.localDatabase.markChipsDirty(
        updatedRecord.patientId,
        guardian: true,
      );

      scope.syncEngine.syncAll().ignore();

      _createdConsultation = newConsultation;

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.consultationSaved),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 2),
        ),
      );

      if (widget.returnToProfile) {
        Navigator.of(context).pop(newConsultation);
        return;
      }

      setState(() {
        _saved = true;
        _isSaving = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        final errLabel = isEs ? 'Error al guardar' : 'Error saving';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$errLabel: $e')));
      }
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    // Typing in most fields does not rebuild the form; the guard must still
    // see it, so it listens to the fields itself.
    return ListenableBuilder(
      listenable: _textEdits,
      builder: (BuildContext context, Widget? child) => PopScope<Object?>(
        canPop: !_hasUnsavedChanges && _createdConsultation == null,
        onPopInvokedWithResult: (bool didPop, Object? result) async {
          if (didPop) return;
          if (_hasUnsavedChanges) {
            await _confirmLeave();
          } else {
            Navigator.of(context).pop(_createdConsultation);
          }
        },
        child: child!,
      ),
      child: Scaffold(
        backgroundColor: AppColors.backgroundLight,
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  SharedReadNfcHeader(
                    title: s.addConsultation,
                    onBack: () => Navigator.of(context).maybePop(),
                  ),
                  if (_patient != null &&
                      !_saved &&
                      _patient!.allergies.isNotEmpty)
                    PatientAllergyBanner(allergies: _patient!.allergies),
                  Expanded(
                    child: _patient == null
                        ? _buildScanStep()
                        : _saved
                        ? _buildSuccessStep()
                        : _buildFormStep(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Step A: Scan ──────────────────────────────────────────────────────────

  Widget _buildScanStep() {
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.medical_services,
            size: 64,
            color: AppColors.secondary,
          ),
          const SizedBox(height: 16),
          Text(
            isEs ? 'Escanear paciente' : 'Scan patient',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isEs
                ? 'Acerque el dispositivo NFC del paciente para registrar la consulta.'
                : "Hold the patient's NFC device close to register the consultation.",
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 32),
          GestureDetector(
            onTap: _scanning ? null : _scanPatient,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.primary, width: 3),
                color: AppColors.primary.withValues(alpha: 0.06),
              ),
              child: _scanning
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 3),
                    )
                  : const Icon(
                      Icons.nfc_rounded,
                      size: 80,
                      color: AppColors.primary,
                    ),
            ),
          ),
          if (_scanError != null) ...[
            const SizedBox(height: 12),
            Text(
              _scanError!,
              style: const TextStyle(fontSize: 13, color: AppColors.error),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 24),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 200, minHeight: 48),
            child: OutlinedButton.icon(
              onPressed: _showManualSearchDialog,
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                side: const BorderSide(color: AppColors.primary),
              ),
              icon: const Icon(
                Icons.search,
                size: 18,
                color: AppColors.primary,
              ),
              label: Text(
                s.searchPatient,
                style: const TextStyle(fontSize: 14, color: AppColors.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showManualSearchDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => _ManualSearchDialog(
        onSearch: (uid) {
          setState(() {
            _scanning = true;
            _scanError = null;
          });
          AppScope.of(context).patientRepository
              .scanDevice(uid)
              .then((p) {
                if (mounted) {
                  setState(() {
                    _patient = p;
                    _scanning = false;
                  });
                }
              })
              .catchError((Object e) {
                if (mounted) {
                  setState(() {
                    _scanError = e is ApiException
                        ? ApiErrorCode.describe(
                                e.code,
                                isEs: AppStrings.of(context).isEs,
                              ) ??
                              e.message
                        : e.toString();
                    _scanning = false;
                  });
                }
              });
        },
      ),
    );
  }

  // ── Step B: Form ──────────────────────────────────────────────────────────

  Widget _buildFormStep() {
    final p = _patient!;
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    final stackFields = MediaQuery.textScalerOf(context).scale(14) > 20;

    final careModalityOpts = {
      '01': s.modIntramural,
      '02': s.modExtramuralMobil,
      '03': s.modDomiciliaria,
      '04': s.modJornada,
      '05': s.modPrehospitalaria,
      '06': s.modTelemedicinaInteractiva,
      '07': s.modNoInteractiva,
      '08': s.modTelexperticia,
      '09': s.modTelemonitoreo,
    };
    final serviceGroupOpts = {
      '01': s.sgConsultaExterna,
      '02': s.sgApoyoDiagnostico,
      '03': s.sgInternacion,
      '04': s.sgQuirurgico,
      '05': s.sgAtencionInmediata,
    };
    final careEnvOpts = {
      '01': s.ceHogar,
      '02': s.ceComunitario,
      '03': s.ceEscolar,
      '04': s.ceLaboral,
      '05': s.ceInstitucional,
    };
    final diagnosisTypeOpts = {
      '01': s.dtImpresion,
      '02': s.dtConfirmadoNuevo,
      '03': s.dtConfirmadoRepetido,
    };
    final dischargeOpts = {
      '': isEs ? 'No aplica' : 'Not applicable',
      '01': s.ddAltaVoluntaria,
      '02': s.ddFallecido,
      '03': s.ddRemitido,
      '04': s.ddAltaMedica,
    };
    final docTypeOpts = {
      'CC': s.docTypeCC,
      'CE': s.docTypeCE,
      'PA': s.docTypePA,
      'TI': s.docTypeTI,
      'RC': s.docTypeRC,
      'MS': s.docTypeMS,
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 80),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PatientBadge(patient: p),
          const SizedBox(height: 16),

          _SectionCard(
            icon: Icons.schedule,
            title: s.dateTime,
            children: [
              _DateTimeRow(
                label: isEs ? 'Inicio de atención *' : 'Encounter start *',
                value: _startDateTime,
                onPick: (dt) => setState(() => _startDateTime = dt),
              ),
              const SizedBox(height: 10),
              _DateTimeRow(
                label: isEs
                    ? 'Fin de atención (opcional)'
                    : 'Encounter end (optional)',
                value: _endDateTime,
                onPick: (dt) => setState(() => _endDateTime = dt),
                allowClear: true,
                onClear: () => setState(() => _endDateTime = null),
              ),
            ],
          ),
          const SizedBox(height: 12),

          _SectionCard(
            icon: Icons.local_hospital_outlined,
            title: s.careContextSection,
            children: [
              _dropdownField(s.careModality, _careModality, careModalityOpts, (
                v,
              ) {
                if (v != null) setState(() => _careModality = v);
              }),
              const SizedBox(height: 10),
              _dropdownField(
                s.serviceGroupLabel,
                _serviceGroup,
                serviceGroupOpts,
                (v) {
                  if (v != null) setState(() => _serviceGroup = v);
                },
              ),
              const SizedBox(height: 10),
              _dropdownField(
                s.environmentLabel,
                _careEnvironment,
                careEnvOpts,
                (v) {
                  if (v != null) setState(() => _careEnvironment = v);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),

          _SectionCard(
            icon: Icons.badge_outlined,
            title: s.practitioner,
            children: [
              if (stackFields) ...[
                _dropdownField(
                  s.documentTypeLabel,
                  _practitionerDocType,
                  docTypeOpts,
                  (v) {
                    if (v != null) setState(() => _practitionerDocType = v);
                  },
                ),
                const SizedBox(height: 10),
                _textField(
                  s.documentNumberLabel,
                  _practitionerDocCtrl,
                  Icons.badge,
                  keyboardType: TextInputType.number,
                ),
              ] else
                Row(
                  children: [
                    SizedBox(
                      width: 160,
                      child: _dropdownField(
                        s.documentTypeLabel,
                        _practitionerDocType,
                        docTypeOpts,
                        (v) {
                          if (v != null) {
                            setState(() => _practitionerDocType = v);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _textField(
                        s.documentNumberLabel,
                        _practitionerDocCtrl,
                        Icons.badge,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              _textField(s.name, _practitionerNameCtrl, Icons.person_outline),
            ],
          ),
          const SizedBox(height: 12),

          _SectionCard(
            icon: Icons.apartment_outlined,
            title: s.healthcareProvider,
            children: [
              _textField(s.repsCode, _providerRepsCtrl, Icons.tag),
              const SizedBox(height: 10),
              _textField(
                s.providerName,
                _providerNameCtrl,
                Icons.business_outlined,
              ),
            ],
          ),
          const SizedBox(height: 12),

          _SectionCard(
            icon: Icons.health_and_safety_outlined,
            title: s.payerSection,
            children: [
              _textField(
                isEs
                    ? 'Nombre de la EAPB / aseguradora'
                    : 'Payer / Insurance name',
                _payerNameCtrl,
                Icons.shield_outlined,
              ),
            ],
          ),
          const SizedBox(height: 12),

          _SectionCard(
            icon: Icons.edit_note_outlined,
            title: s.clinicalEvaluation,
            children: [
              VoiceTextArea(
                label: '${s.historyCurrentIllness} *',
                controller: _historyCtrl,
                hint: isEs
                    ? 'Fiebre de 3 días de evolución, tos seca, rinorrea...'
                    : 'Fever for 3 days, dry cough, rhinorrhea...',
                maxLines: 3,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              VoiceTextArea(
                label: s.generalExam,
                controller: _physicalExamCtrl,
                hint: 'T: 38.2°C, FC: 110, FR: 28...',
                maxLines: 3,
                onChanged: (_) {},
              ),
              const SizedBox(height: 10),
              VoiceTextArea(
                label: s.systemsExam,
                controller: _systemsCtrl,
                hint: isEs
                    ? 'Pulmones: murmullo vesicular conservado sin agregados...'
                    : 'Lungs: clear breath sounds, no crackles...',
                maxLines: 3,
                onChanged: (_) {},
              ),
              const SizedBox(height: 10),
              VoiceTextArea(
                label: s.treatmentPlan,
                controller: _treatmentCtrl,
                hint: isEs
                    ? 'Acetaminofén 15mg/kg cada 6h. Control en 72h...'
                    : 'Acetaminophen 15mg/kg every 6h. Return in 72h...',
                maxLines: 3,
                onChanged: (_) {},
              ),
            ],
          ),
          const SizedBox(height: 12),

          _SectionCard(
            icon: Icons.medication_outlined,
            title: isEs ? 'Prescripciones' : 'Prescriptions',
            children: [
              if (_patient?.allergies.any((a) => a.category == '01') ==
                  true) ...[
                Builder(
                  builder: (_) {
                    final medAllergies = _patient!.allergies
                        .where((a) => a.category == '01')
                        .toList();
                    final names = PatientAllergyBanner.formatAllergies(
                      medAllergies,
                    );
                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.riskRed,
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.warning_amber_rounded,
                              size: 18,
                              color: AppColors.riskRed,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isEs
                                  ? 'Alergias a medicamentos: $names. Verifique antes de prescribir.'
                                  : 'Medication allergies: $names. Check before prescribing.',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.riskRed,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
              ],
              if (_prescriptions.isEmpty)
                Text(
                  isEs
                      ? 'Sin medicamentos prescritos en esta consulta.'
                      : 'No medications prescribed in this encounter.',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              for (int i = 0; i < _prescriptions.length; i++) ...[
                if (i > 0) const SizedBox(height: 14),
                _PrescriptionCard(
                  index: i,
                  draft: _prescriptions[i],
                  isEs: isEs,
                  onRemove: () => _removePrescription(i),
                  onChanged: () => setState(() {}),
                  nameError:
                      _prescriptionsChecked &&
                          _prescriptions[i].hasText &&
                          !_prescriptions[i].hasName
                      ? s.prescriptionNameMissing
                      : null,
                ),
              ],
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: double.infinity,
                  minHeight: 48,
                ),
                child: OutlinedButton.icon(
                  onPressed: _addPrescription,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(isEs ? 'Agregar medicamento' : 'Add medication'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          _SectionCard(
            icon: Icons.medical_information_outlined,
            title: '${s.diagnosisTitle} & ${s.dischargeSection}',
            children: [
              _dropdownField(
                s.diagnosisType,
                _diagnosisType,
                diagnosisTypeOpts,
                (v) {
                  if (v != null) setState(() => _diagnosisType = v);
                },
              ),
              const SizedBox(height: 10),
              _dropdownField(
                s.dischargeSection,
                _dischargeDisposition ?? '',
                dischargeOpts,
                (v) {
                  setState(
                    () =>
                        _dischargeDisposition = (v?.isEmpty ?? true) ? null : v,
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 28),

          ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: 50,
            ),
            child: ElevatedButton.icon(
              key: const ValueKey('guardar_consulta_btn'),
              onPressed: (!_isFormValid || _isSaving) ? null : _save,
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
              ),
              icon: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.white,
                      ),
                    )
                  : const Icon(Icons.save, size: 22, color: AppColors.white),
              label: Text(
                _isSaving ? s.saving : s.addConsultationButton,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.white, fontSize: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Step C: Success ───────────────────────────────────────────────────────

  Widget _buildSuccessStep() {
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.success,
            ),
            child: const Icon(Icons.check, size: 48, color: AppColors.white),
          ),
          const SizedBox(height: 20),
          Text(
            s.consultationSaved,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            _patient?.patientInfo.fullName ?? '',
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          _StatusRow(
            icon: Icons.storage_outlined,
            color: AppColors.success,
            label: isEs ? 'Guardado local' : 'Local database',
            value: isEs ? 'Exitoso' : 'Successful',
          ),
          const SizedBox(height: 8),
          _StatusRow(
            icon: Icons.cloud_upload_outlined,
            color: const Color(0xFFFB8C00),
            label: s.syncTitle,
            value: isEs ? 'En cola (segundo plano)' : 'Queued (background)',
          ),
          if (_patient?.allergies.any((a) => a.category == '01') == true) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.error.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning, size: 16, color: AppColors.error),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      isEs
                          ? 'Recuerde las alertas de alergia al entregar la prescripción.'
                          : 'Please check allergy alerts when providing prescriptions.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 40),
          ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: 48,
            ),
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(_createdConsultation),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                side: const BorderSide(color: AppColors.divider),
              ),
              child: Text(s.back),
            ),
          ),
        ],
      ),
    );
  }

  // ── Widget helpers ────────────────────────────────────────────────────────

  Widget _textField(
    String label,
    TextEditingController ctrl,
    IconData icon, {
    TextInputType? keyboardType,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 4),
      TextField(
        controller: ctrl,
        keyboardType: keyboardType,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 11,
          ),
          filled: true,
          fillColor: AppColors.white,
          prefixIcon: Icon(icon, size: 17, color: AppColors.secondary),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFB0B8C4), width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.primary, width: 2),
          ),
        ),
      ),
    ],
  );

  Widget _dropdownField(
    String label,
    String value,
    Map<String, String> opts,
    ValueChanged<String?> cb,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFB0B8C4), width: 1.5),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            value: value,
            items: opts.entries
                .map(
                  (e) => DropdownMenuItem(
                    value: e.key,
                    child: Text(
                      e.value,
                      style: const TextStyle(fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: cb,
          ),
        ),
      ),
    ],
  );
}

class _ManualSearchDialog extends StatefulWidget {
  const _ManualSearchDialog({required this.onSearch});

  final ValueChanged<String> onSearch;

  @override
  State<_ManualSearchDialog> createState() => _ManualSearchDialogState();
}

class _ManualSearchDialogState extends State<_ManualSearchDialog> {
  late final TextEditingController _uidCtrl;

  @override
  void initState() {
    super.initState();
    _uidCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _uidCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    return AlertDialog(
      title: Text(isEs ? 'Buscar por UID' : 'Search by UID'),
      content: TextField(
        controller: _uidCtrl,
        decoration: InputDecoration(hintText: s.guardianNfcUidHint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        TextButton(
          onPressed: () {
            final text = _uidCtrl.text.trim();
            Navigator.of(context).pop();
            if (text.isNotEmpty) {
              widget.onSearch(text);
            }
          },
          child: Text(s.search),
        ),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// Sub-widgets
// ══════════════════════════════════════════════════════════════════════════════

class _PatientBadge extends StatelessWidget {
  const _PatientBadge({required this.patient});
  final PatientFullRecord patient;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    final sexLabel =
        {
          'M': s.sexMale,
          'F': s.sexFemale,
          'I': s.sexIndeterminate,
        }[patient.patientInfo.biologicalSex] ??
        patient.patientInfo.biologicalSex;

    final dobDate = tryParsePatientDate(patient.patientInfo.dob);
    final ageLabel = dobDate != null
        ? s.formatAge(dobDate)
        : patient.patientInfo.dob;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          const Icon(Icons.person, size: 22, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  patient.patientInfo.fullName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  '$ageLabel · $sexLabel',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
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

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.children,
  });
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.secondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _DateTimeRow extends StatelessWidget {
  const _DateTimeRow({
    required this.label,
    required this.value,
    required this.onPick,
    this.allowClear = false,
    this.onClear,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onPick;
  final bool allowClear;
  final VoidCallback? onClear;

  String _format(DateTime dt) {
    final d =
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    final t =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    return '$d $t';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () async {
                  final now = DateTime.now();
                  final date = await showDatePicker(
                    context: context,
                    initialDate: value ?? now,
                    firstDate: DateTime(2000),
                    lastDate: now,
                  );
                  if (date != null && context.mounted) {
                    final time = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay.fromDateTime(value ?? now),
                    );
                    if (context.mounted) {
                      onPick(
                        DateTime(
                          date.year,
                          date.month,
                          date.day,
                          time?.hour ?? (value?.hour ?? now.hour),
                          time?.minute ?? (value?.minute ?? now.minute),
                        ),
                      );
                    }
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFB0B8C4),
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_today,
                        size: 15,
                        color: AppColors.secondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          value != null
                              ? _format(value!)
                              : (isEs ? '— no definido —' : '— undefined —'),
                          style: TextStyle(
                            fontSize: 13,
                            color: value != null
                                ? AppColors.textPrimary
                                : AppColors.disabled,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (allowClear && value != null) ...[
              const SizedBox(width: 6),
              IconButton(
                onPressed: onClear,
                icon: const Icon(
                  Icons.clear,
                  size: 16,
                  color: AppColors.disabled,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            '$label:',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// One editable prescription row (MedicationRequestRDA). Holds its own
/// controllers so the list can grow/shrink without losing what the
/// clinician already typed in other rows.
class _PrescriptionDraft {
  final nameCtrl = TextEditingController();
  final dosageCtrl = TextEditingController();
  final frequencyCtrl = TextEditingController();
  final durationCtrl = TextEditingController();
  final routeCtrl = TextEditingController();
  final notesCtrl = TextEditingController();
  final nameFocus = FocusNode();

  bool get hasName => nameCtrl.text.trim().isNotEmpty;

  /// Whether anything was typed into this row.
  bool get hasText => <TextEditingController>[
    nameCtrl,
    dosageCtrl,
    frequencyCtrl,
    durationCtrl,
    routeCtrl,
    notesCtrl,
  ].any((TextEditingController c) => c.text.trim().isNotEmpty);

  void dispose() {
    nameCtrl.dispose();
    dosageCtrl.dispose();
    frequencyCtrl.dispose();
    durationCtrl.dispose();
    routeCtrl.dispose();
    notesCtrl.dispose();
    nameFocus.dispose();
  }
}

class _PrescriptionCard extends StatelessWidget {
  const _PrescriptionCard({
    required this.index,
    required this.draft,
    required this.isEs,
    required this.onRemove,
    required this.onChanged,
    this.nameError,
  });

  final String? nameError;
  final int index;
  final _PrescriptionDraft draft;
  final bool isEs;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  Widget _field(
    String label,
    TextEditingController ctrl, {
    String? hint,
    bool required = false,
    FocusNode? focusNode,
    String? errorText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          required ? '$label *' : label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 3),
        TextField(
          controller: ctrl,
          focusNode: focusNode,
          onChanged: (_) => onChanged(),
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            isDense: true,
            errorText: errorText,
            errorMaxLines: 3,
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.error, width: 1.5),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.error, width: 2),
            ),
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 12, color: AppColors.disabled),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 9,
            ),
            filled: true,
            fillColor: AppColors.white,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(
                color: Color(0xFFB0B8C4),
                width: 1.2,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.primary, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F7FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E6EC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isEs ? 'Medicamento ${index + 1}' : 'Medication ${index + 1}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.secondary,
                  ),
                ),
              ),
              IconButton(
                onPressed: onRemove,
                icon: const Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: AppColors.error,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _field(
            isEs ? 'Nombre del medicamento' : 'Medication name',
            draft.nameCtrl,
            hint: isEs ? 'Amoxicilina 250mg/5ml' : 'Amoxicillin 250mg/5ml',
            required: true,
            focusNode: draft.nameFocus,
            errorText: nameError,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _field(
                  isEs ? 'Dosis' : 'Dosage',
                  draft.dosageCtrl,
                  hint: isEs ? '5 ml cada 8h' : '5 ml every 8h',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _field(
                  isEs ? 'Duración' : 'Duration',
                  draft.durationCtrl,
                  hint: isEs ? '7 días' : '7 days',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _field(
                  isEs ? 'Frecuencia' : 'Frequency',
                  draft.frequencyCtrl,
                  hint: isEs ? 'Cada 8 horas' : 'Every 8 hours',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _field(
                  isEs ? 'Vía' : 'Route',
                  draft.routeCtrl,
                  hint: isEs ? 'Oral' : 'Oral',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _field(
            isEs ? 'Notas' : 'Notes',
            draft.notesCtrl,
            hint: isEs ? 'Opcional' : 'Optional',
          ),
        ],
      ),
    );
  }
}
