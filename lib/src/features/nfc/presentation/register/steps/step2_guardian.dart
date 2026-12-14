// lib/src/features/nfc/presentation/register/steps/step2_guardian.dart

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_strings.dart';
import '../../../../../core/nfc/nfc_service.dart';
import '../../../../../design/tokens/app_colors.dart';
import '../../../../../core/validation/identity_validators.dart';
import '../../../../../shared/widgets/form_widgets.dart';
import '../../../domain/register_draft.dart';
import '../widgets/validation_feedback.dart';

const _kEnabledBorder = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(10)),
  borderSide: BorderSide(color: Color(0xFFB0B8C4), width: 1.5),
);
const _kFocusedBorder = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(10)),
  borderSide: BorderSide(color: AppColors.primary, width: 2),
);
const _kInputStyle = TextStyle(
  fontSize: 15,
  color: AppColors.textPrimary,
  fontWeight: FontWeight.w500,
);
const _kLabelStyle = TextStyle(
  fontSize: 13,
  fontWeight: FontWeight.w600,
  color: AppColors.textPrimary,
);
const _kReqStyle = TextStyle(
  color: AppColors.error,
  fontSize: 13,
  fontWeight: FontWeight.w700,
);

Widget _buildLabel(String labelText, bool isRequired) {
  final cleanText = labelText.replaceAll('*', '').trim();
  return Text.rich(
    TextSpan(
      text: cleanText,
      style: _kLabelStyle,
      children: [if (isRequired) const TextSpan(text: ' *', style: _kReqStyle)],
    ),
    overflow: TextOverflow.ellipsis,
  );
}

/// The fields «Continuar» checks, in the order they appear on screen.
enum _GuardianField {
  name,
  relOther,
  phone,
  docNumber,
  uid,
  auth,
  email,
  signature,
  relOther2,
  phone2,
  docNumber2,
  email2,
  auth2,
  signature2,
}

class Step2Guardian extends StatefulWidget {
  const Step2Guardian({
    super.key,
    required this.draft,
    required this.requiredForMinor,
    required this.onBack,
    required this.onContinue,
    this.readDevice,
    this.systemBack,
  });

  final RegisterDraft draft;
  final bool requiredForMinor;
  final VoidCallback onBack;
  final VoidCallback onContinue;

  /// Reads a guardian device's UID. Returns null when the device was refused
  /// (the caller has said why). Defaults to reading the UID only.
  final Future<String?> Function()? readDevice;

  /// Fires when the system back leaves this step: what was entered is kept
  /// in the draft, as "Atrás" keeps it.
  final Listenable? systemBack;

  @override
  State<Step2Guardian> createState() => _Step2State();
}

class _Step2State extends State<Step2Guardian> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _uid;
  late final TextEditingController _docNumber;
  late final TextEditingController _email;
  late final TextEditingController _relOther1;

  String _selectedDocType = 'CC';
  bool _authAccepted = false;
  List<List<Offset>> _signatureStrokes = [];
  List<Offset>? _currentStroke;
  bool _scanning = false;

  /// What the last «Continuar» found; the banner shows what is still open
  /// ([openSummary]).
  List<SummaryEntry<_GuardianField>> _summary = const [];
  final _scroll = ScrollController();
  final _focus = <_GuardianField, FocusNode>{
    for (final f in const [
      _GuardianField.name,
      _GuardianField.relOther,
      _GuardianField.phone,
      _GuardianField.docNumber,
      _GuardianField.uid,
      _GuardianField.email,
      _GuardianField.relOther2,
      _GuardianField.phone2,
      _GuardianField.docNumber2,
      _GuardianField.email2,
    ])
      f: FocusNode(),
  };

  /// The error under each field, set by «Continuar»; typing in a field clears
  /// its own.
  final _fieldErrors = <_GuardianField, String>{};

  bool _hasGuardian2 = false;
  late final TextEditingController _name2;
  late final TextEditingController _phone2;
  late final TextEditingController _docNumber2;
  late final TextEditingController _uid2;
  late final TextEditingController _email2;
  late final TextEditingController _relOther2;
  String _selectedDocType2 = 'CC';
  String _guardian2Relationship = '01';
  bool _auth2Accepted = false;
  List<List<Offset>> _signatureStrokes2 = [];
  List<Offset>? _currentStroke2;
  bool _scanning2 = false;

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    _name = TextEditingController(text: d.guardianName ?? '');
    _phone = TextEditingController(text: d.guardianPhone ?? '');
    _uid = TextEditingController(text: d.guardianDeviceUid ?? '');
    _docNumber = TextEditingController(text: d.guardianDocNumber ?? '');
    _email = TextEditingController(text: d.guardianEmail ?? '');
    _relOther1 = TextEditingController(text: d.guardianRelationshipOther ?? '');
    _selectedDocType = d.guardianDocType ?? 'CC';
    _authAccepted = d.guardianAuthAccepted ?? false;

    _name2 = TextEditingController(text: d.guardian2Name ?? '');
    _phone2 = TextEditingController(text: d.guardian2Phone ?? '');
    _docNumber2 = TextEditingController(text: d.guardian2DocNumber ?? '');
    _uid2 = TextEditingController(text: d.guardian2DeviceUid ?? '');
    _email2 = TextEditingController(text: d.guardian2Email ?? '');
    _relOther2 = TextEditingController(
      text: d.guardian2RelationshipOther ?? '',
    );
    _selectedDocType2 = d.guardian2DocType ?? 'CC';
    _guardian2Relationship = d.guardian2Relationship ?? '01';
    _auth2Accepted = d.guardian2AuthAccepted ?? false;
    _hasGuardian2 = d.guardian2Name != null && d.guardian2Name!.isNotEmpty;

    _signatureStrokes = d.guardianSignatureStrokes
        .map((stroke) => List<Offset>.from(stroke))
        .toList();
    _signatureStrokes2 = d.guardian2SignatureStrokes
        .map((stroke) => List<Offset>.from(stroke))
        .toList();
    widget.systemBack?.addListener(_commitToDraft);
  }

  @override
  void dispose() {
    widget.systemBack?.removeListener(_commitToDraft);
    _name.dispose();
    _phone.dispose();
    _uid.dispose();
    _docNumber.dispose();
    _email.dispose();
    _relOther1.dispose();
    _name2.dispose();
    _phone2.dispose();
    _docNumber2.dispose();
    _uid2.dispose();
    _email2.dispose();
    _relOther2.dispose();
    for (final node in _focus.values) {
      node.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _clearFieldError(_GuardianField field) {
    if (_fieldErrors.containsKey(field)) {
      setState(() => _fieldErrors.remove(field));
    }
  }

  void _commitToDraft() {
    final d = widget.draft;
    d.guardianName = _name.text.trim().isEmpty ? null : _name.text.trim();
    d.guardianPhone = _phone.text.trim().isEmpty ? null : _phone.text.trim();
    d.guardianDeviceUid = _uid.text.trim().isEmpty ? null : _uid.text.trim();
    d.guardianDocType = _selectedDocType;
    d.guardianDocNumber = _docNumber.text.trim().isEmpty
        ? null
        : _docNumber.text.trim();
    d.guardianAuthAccepted = _authAccepted;
    d.guardianEmail = _email.text.trim().isEmpty ? null : _email.text.trim();
    d.guardianRelationship = d.guardianRelationship ?? '01';
    d.guardianRelationshipOther =
        (d.guardianRelationship == '05' && _relOther1.text.trim().isNotEmpty)
        ? _relOther1.text.trim()
        : null;
    d.guardianSignatureStrokes = _signatureStrokes
        .map((stroke) => List<Offset>.from(stroke))
        .toList();

    if (_hasGuardian2 && _name2.text.trim().isNotEmpty) {
      d.guardian2Name = _name2.text.trim();
      d.guardian2Phone = _phone2.text.trim().isEmpty
          ? null
          : _phone2.text.trim();
      d.guardian2DeviceUid = _uid2.text.trim().isEmpty
          ? null
          : _uid2.text.trim();
      d.guardian2DocType = _selectedDocType2;
      d.guardian2DocNumber = _docNumber2.text.trim().isEmpty
          ? null
          : _docNumber2.text.trim();
      d.guardian2Relationship = _guardian2Relationship;
      d.guardian2RelationshipOther =
          (_guardian2Relationship == '05' && _relOther2.text.trim().isNotEmpty)
          ? _relOther2.text.trim()
          : null;
      d.guardian2AuthAccepted = _auth2Accepted;
      d.guardian2Email = _email2.text.trim().isEmpty
          ? null
          : _email2.text.trim();
      d.guardian2SignatureStrokes = _signatureStrokes2
          .map((stroke) => List<Offset>.from(stroke))
          .toList();
    }
  }

  void _onBackAction() {
    _commitToDraft();
    widget.onBack();
  }

  Future<void> _scanNfc() async {
    final s = AppStrings.of(context);
    setState(() => _scanning = true);
    try {
      final uid = await (widget.readDevice ?? NfcService.readDeviceUid)();
      if (mounted) {
        setState(() {
          if (uid != null) {
            _uid.text = uid;
            _fieldErrors.remove(_GuardianField.uid);
          }
          _scanning = false;
        });
      }
    } on NfcNotAvailableException {
      if (mounted) {
        setState(() => _scanning = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.guardianNfcUnavailable),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _scanning = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.guardianNfcError),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          ),
        );
      }
    }
  }

  Future<void> _scanNfc2() async {
    final s = AppStrings.of(context);
    setState(() => _scanning2 = true);
    try {
      final uid = await (widget.readDevice ?? NfcService.readDeviceUid)();
      if (mounted) {
        setState(() {
          if (uid != null) _uid2.text = uid;
          _scanning2 = false;
        });
      }
    } on NfcNotAvailableException {
      if (mounted) {
        setState(() => _scanning2 = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.guardianNfcUnavailable),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _scanning2 = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.guardianNfcError),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          ),
        );
      }
    }
  }

  Future<String?> _signatureToBase64(List<List<Offset>> strokes) async {
    if (strokes.isEmpty) return null;
    const w = 400.0, h = 200.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final paint = Paint()
      ..color = const Color(0xFF1A1A2E)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke[0].dx, stroke[0].dy);
      for (int i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, paint);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(w.toInt(), h.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;
    return base64Encode(byteData.buffer.asUint8List());
  }

  @visibleForTesting
  Future<void> saveForTest() => _save();

  Future<void> _save() async {
    final s = AppStrings.of(context);
    final entries = <SummaryEntry<_GuardianField>>[];
    final fieldErrors = <_GuardianField, String>{};

    final isEs = s.isEs;
    final bioSigLabel = isEs ? 'Firma biométrica' : 'Biometric signature';
    final privacyAuthLabel = isEs
        ? 'Autorización de política de privacidad'
        : 'Privacy policy authorization';
    final auth2Label = isEs
        ? 'Autorización cuidador 2'
        : 'Guardian 2 Authorization';
    final docFormatError = isEs
        ? 'Documento de cuidador inválido (5 a 20 caracteres, sin símbolos)'
        : 'Invalid guardian document (5 to 20 characters, no symbols)';
    final emailFormatError = isEs
        ? 'Correo electrónico inválido'
        : 'Invalid email address';

    // [label] goes under «Faltan»; the field shows [fieldError].
    void lack(_GuardianField field, String label, [String? fieldError]) {
      final shown = fieldError ?? s.formFieldRequired;
      entries.add(SummaryEntry(label, field: field, fieldError: shown));
      fieldErrors[field] = shown;
    }

    // [error] goes under «Corrija»; the field shows [fieldError] (the cause).
    void reject(_GuardianField field, String error, [String? fieldError]) {
      final shown = fieldError ?? error;
      entries.add(
        SummaryEntry(error, field: field, fieldError: shown, invalid: true),
      );
      fieldErrors[field] = shown;
    }

    final rel1 = widget.draft.guardianRelationship ?? '01';

    if (_name.text.trim().isEmpty) {
      lack(_GuardianField.name, s.guardianFullName);
    }
    if (rel1 == '05' && _relOther1.text.trim().isEmpty) {
      lack(
        _GuardianField.relOther,
        isEs ? 'Especifique el parentesco' : 'Specify relationship',
      );
    }
    if (_phone.text.trim().isEmpty) {
      lack(_GuardianField.phone, s.guardianPhoneLabel);
    }
    if (_selectedDocType.trim().isEmpty) {
      entries.add(SummaryEntry(s.documentTypeLabel));
    }
    if (_docNumber.text.trim().isEmpty) {
      lack(_GuardianField.docNumber, s.documentNumberLabel);
    }
    if (_uid.text.trim().isEmpty) {
      lack(_GuardianField.uid, s.guardianNfcDevice, s.nfcUidRequired);
    }
    if (!_authAccepted) lack(_GuardianField.auth, privacyAuthLabel);
    if (_signatureStrokes.isEmpty) {
      lack(_GuardianField.signature, bioSigLabel);
    }

    if (_docNumber.text.trim().isNotEmpty &&
        validateDocumentNumber(_docNumber.text) != null) {
      reject(_GuardianField.docNumber, docFormatError);
    }
    if (_phone.text.trim().isNotEmpty && validatePhone(_phone.text) != null) {
      reject(_GuardianField.phone, s.guardianPhoneInvalid);
    }
    if (_email.text.trim().isNotEmpty && validateEmail(_email.text) != null) {
      reject(_GuardianField.email, emailFormatError);
    }

    if (_hasGuardian2 && _name2.text.trim().isNotEmpty) {
      if (_guardian2Relationship == '05' && _relOther2.text.trim().isEmpty) {
        lack(
          _GuardianField.relOther2,
          isEs
              ? 'Especifique el parentesco (Cuidador 2)'
              : 'Specify relationship (Guardian 2)',
        );
      }
      if (validateDocumentNumber(_docNumber2.text) != null) {
        reject(
          _GuardianField.docNumber2,
          isEs
              ? 'Documento de cuidador 2 inválido'
              : 'Invalid guardian 2 document',
          docFormatError,
        );
      }
      if (validatePhone(_phone2.text) != null) {
        reject(
          _GuardianField.phone2,
          isEs ? 'Teléfono de cuidador 2 inválido' : 'Invalid guardian 2 phone',
          s.guardianPhoneInvalid,
        );
      }
      if (validateEmail(_email2.text) != null) {
        reject(
          _GuardianField.email2,
          isEs ? 'Correo de cuidador 2 inválido' : 'Invalid guardian 2 email',
          emailFormatError,
        );
      }

      if (_signatureStrokes2.isNotEmpty) {
        if (!_auth2Accepted) lack(_GuardianField.auth2, auth2Label);
      }
      if (_auth2Accepted && _signatureStrokes2.isEmpty) {
        lack(
          _GuardianField.signature2,
          isEs ? 'Firma del cuidador 2' : 'Guardian 2 signature',
        );
      }
    }

    final summary = openSummary(s, entries, fieldErrors);
    if (summary != null) {
      setState(() {
        _summary = entries;
        _fieldErrors
          ..clear()
          ..addAll(fieldErrors);
      });
      announceValidation(context, summary);
      final first = _GuardianField.values
          .where(fieldErrors.containsKey)
          .firstOrNull;
      revealFirstInvalid(_scroll, _focus[first]);
      return;
    }

    setState(() {
      _summary = const [];
      _fieldErrors.clear();
    });

    final sig1Base64 = await _signatureToBase64(_signatureStrokes);
    final sig2Base64 = _hasGuardian2
        ? await _signatureToBase64(_signatureStrokes2)
        : null;

    final d = widget.draft;
    d.guardianName = _name.text.trim().isEmpty ? null : _name.text.trim();
    d.guardianPhone = _phone.text.trim().isEmpty
        ? null
        : normalizePhone(_phone.text);
    d.guardianDeviceUid = _uid.text.trim().isEmpty ? null : _uid.text.trim();
    d.guardianDocType = _selectedDocType;
    d.guardianDocNumber = _docNumber.text.trim().isEmpty
        ? null
        : _docNumber.text.trim();
    d.guardianAuthAccepted = _authAccepted;
    d.guardianEmail = _email.text.trim().isEmpty ? null : _email.text.trim();
    d.guardianSignatureBase64 = sig1Base64;
    d.guardianSignatureStrokes = _signatureStrokes
        .map((stroke) => List<Offset>.from(stroke))
        .toList();
    d.guardianRelationship = d.guardianRelationship ?? '01';
    d.guardianRelationshipOther =
        (d.guardianRelationship == '05' && _relOther1.text.trim().isNotEmpty)
        ? _relOther1.text.trim()
        : null;

    if (_hasGuardian2 && _name2.text.trim().isNotEmpty) {
      d.guardian2Name = _name2.text.trim();
      d.guardian2Phone = _phone2.text.trim().isEmpty
          ? null
          : normalizePhone(_phone2.text);
      d.guardian2DeviceUid = _uid2.text.trim().isEmpty
          ? null
          : _uid2.text.trim();
      d.guardian2DocType = _selectedDocType2;
      d.guardian2DocNumber = _docNumber2.text.trim().isEmpty
          ? null
          : _docNumber2.text.trim();
      d.guardian2Relationship = _guardian2Relationship;
      d.guardian2RelationshipOther =
          (_guardian2Relationship == '05' && _relOther2.text.trim().isNotEmpty)
          ? _relOther2.text.trim()
          : null;
      d.guardian2AuthAccepted = _auth2Accepted;
      d.guardian2Email = _email2.text.trim().isEmpty
          ? null
          : _email2.text.trim();
      d.guardian2SignatureBase64 = sig2Base64;
      d.guardian2SignatureStrokes = _signatureStrokes2
          .map((stroke) => List<Offset>.from(stroke))
          .toList();
    } else {
      d.guardian2Name = null;
      d.guardian2Phone = null;
      d.guardian2DeviceUid = null;
      d.guardian2DocType = null;
      d.guardian2DocNumber = null;
      d.guardian2Relationship = null;
      d.guardian2RelationshipOther = null;
      d.guardian2AuthAccepted = null;
      d.guardian2Email = null;
      d.guardian2SignatureBase64 = null;
      d.guardian2SignatureStrokes = <List<Offset>>[];
    }

    widget.onContinue();
  }

  void _clearSignature() {
    setState(() {
      _signatureStrokes.clear();
      _currentStroke = null;
      widget.draft.guardianSignatureStrokes = <List<Offset>>[];
      widget.draft.guardianSignatureBase64 = null;
    });
  }

  void _showPrivacyPolicy() {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const _PrivacyPolicyDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    final docTypes = {'CC': s.docTypeCC, 'CE': s.docTypeCE};
    final rels = {
      '01': s.relParents,
      '02': s.relSiblings,
      '03': s.relUncles,
      '04': s.relGrandparents,
      '05': isEs ? 'Otro' : 'Other',
    };

    final currentRel1 = d.guardianRelationship ?? '01';
    final summary = openSummary(s, _summary, _fieldErrors);

    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            children: [
              _NoticeBanner(requiredForMinor: widget.requiredForMinor),
              if (summary != null) ...[
                const SizedBox(height: 16),
                _ErrorBanner(message: summary),
              ],
              const SizedBox(height: 20),

              Row(
                children: [
                  const Icon(
                    Icons.family_restroom,
                    color: AppColors.textPrimary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isEs
                          ? 'Información del cuidador'
                          : 'Guardian information',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!_hasGuardian2) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => setState(() => _hasGuardian2 = true),
                      icon: const Icon(
                        Icons.add,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      label: Text(
                        isEs ? 'Agregar' : 'Add',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),

              Container(
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFB0B8C4),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.10),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: Text(
                                '1',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            isEs ? 'Cuidador 1' : 'Guardian 1',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(
                      height: 18,
                      thickness: 1,
                      color: Color(0xFFF0F0F0),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LabeledTextField(
                            label: s.guardianFullName,
                            controller: _name,
                            hint: s.guardianFullNameHint,
                            prefixIcon: Icons.person_outline,
                            requiredField: true,
                            keyboardType: TextInputType.name,
                            errorText: _fieldErrors[_GuardianField.name],
                            focusNode: _focus[_GuardianField.name],
                            onChanged: (_) =>
                                _clearFieldError(_GuardianField.name),
                          ),
                          const SizedBox(height: 12),
                          _RelChipSelector(
                            label: s.guardianRelationship,
                            required: true,
                            value: currentRel1,
                            options: rels,
                            onChanged: (v) => setState(() {
                              d.guardianRelationship = v;
                              if (v != '05') {
                                _relOther1.clear();
                                d.guardianRelationshipOther = null;
                                _fieldErrors.remove(_GuardianField.relOther);
                              }
                            }),
                          ),
                          if (currentRel1 == '05') ...[
                            const SizedBox(height: 12),
                            LabeledTextField(
                              label: isEs
                                  ? 'Especifique el parentesco'
                                  : 'Specify relationship',
                              controller: _relOther1,
                              hint: isEs
                                  ? 'Ej. Padrino, vecino, tutor legal'
                                  : 'E.g. Godfather, neighbor, legal tutor',
                              prefixIcon: Icons.family_restroom_outlined,
                              requiredField: true,
                              keyboardType: TextInputType.text,
                              errorText: _fieldErrors[_GuardianField.relOther],
                              focusNode: _focus[_GuardianField.relOther],
                              onChanged: (_) =>
                                  _clearFieldError(_GuardianField.relOther),
                            ),
                          ],
                          const SizedBox(height: 12),
                          LabeledTextField(
                            label: s.guardianPhoneLabel,
                            controller: _phone,
                            hint: s.guardianPhoneHint,
                            prefixIcon: Icons.phone_outlined,
                            requiredField: true,
                            keyboardType: TextInputType.phone,
                            errorText: _fieldErrors[_GuardianField.phone],
                            focusNode: _focus[_GuardianField.phone],
                            onChanged: (_) =>
                                _clearFieldError(_GuardianField.phone),
                          ),
                          const SizedBox(height: 12),
                          _DocTypeSelector(
                            label: s.documentTypeLabel,
                            required: true,
                            value: _selectedDocType,
                            options: docTypes,
                            onChanged: (v) =>
                                setState(() => _selectedDocType = v),
                          ),
                          const SizedBox(height: 12),
                          LabeledTextField(
                            label: s.documentNumberLabel,
                            controller: _docNumber,
                            hint: 'Ej. 1234567890',
                            prefixIcon: Icons.badge_outlined,
                            requiredField: true,
                            keyboardType: TextInputType.number,
                            errorText: _fieldErrors[_GuardianField.docNumber],
                            focusNode: _focus[_GuardianField.docNumber],
                            onChanged: (_) =>
                                _clearFieldError(_GuardianField.docNumber),
                          ),
                          const SizedBox(height: 16),
                          _CentredFormSectionHeader(
                            icon: Icons.nfc,
                            title: s.guardianNfcDevice,
                            required: true,
                          ),
                          const SizedBox(height: 12),
                          _NfcField(
                            controller: _uid,
                            scanning: _scanning,
                            onScan: _scanNfc,
                            onChanged: () => setState(
                              () => _fieldErrors.remove(_GuardianField.uid),
                            ),
                            errorText: _fieldErrors[_GuardianField.uid],
                            focusNode: _focus[_GuardianField.uid],
                          ),
                          const SizedBox(height: 16),
                          _AuthSection(
                            accepted: _authAccepted,
                            emailController: _email,
                            emailErrorText: _fieldErrors[_GuardianField.email],
                            emailFocusNode: _focus[_GuardianField.email],
                            onEmailChanged: () =>
                                _clearFieldError(_GuardianField.email),
                            emailRequired: false,
                            signatureStrokes: _signatureStrokes,
                            currentStroke: _currentStroke,
                            onAcceptedChanged: (v) => setState(() {
                              _authAccepted = v;
                              if (v) _fieldErrors.remove(_GuardianField.auth);
                            }),
                            onPrivacyTap: _showPrivacyPolicy,
                            onSignatureStart: (offset) {
                              setState(() {
                                _fieldErrors.remove(_GuardianField.signature);
                                _currentStroke = [offset];
                                _signatureStrokes.add(_currentStroke!);
                              });
                            },
                            onSignatureUpdate: (offset) {
                              setState(() => _currentStroke?.add(offset));
                            },
                            onSignatureEnd: () =>
                                setState(() => _currentStroke = null),
                            onClearSignature: _clearSignature,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              if (_hasGuardian2) ...[
                const SizedBox(height: 16),
                _Guardian2Section(
                  nameCtrl: _name2,
                  phoneCtrl: _phone2,
                  docNumberCtrl: _docNumber2,
                  uidCtrl: _uid2,
                  emailCtrl: _email2,
                  relOtherCtrl: _relOther2,
                  selectedDocType: _selectedDocType2,
                  relationship: _guardian2Relationship,
                  requiredForMinor: widget.requiredForMinor,
                  authAccepted: _auth2Accepted,
                  signatureStrokes: _signatureStrokes2,
                  currentStroke: _currentStroke2,
                  scanning: _scanning2,
                  onDocTypeChanged: (v) =>
                      setState(() => _selectedDocType2 = v),
                  onRelationshipChanged: (v) => setState(() {
                    _guardian2Relationship = v;
                    if (v != '05') {
                      _relOther2.clear();
                      widget.draft.guardian2RelationshipOther = null;
                      _fieldErrors.remove(_GuardianField.relOther2);
                    }
                  }),
                  onRemove: () {
                    setState(() {
                      _hasGuardian2 = false;
                      _fieldErrors.removeWhere(
                        (f, _) => f.index >= _GuardianField.relOther2.index,
                      );
                      _name2.clear();
                      _phone2.clear();
                      _docNumber2.clear();
                      _uid2.clear();
                      _email2.clear();
                      _relOther2.clear();
                      _selectedDocType2 = 'CC';
                      _guardian2Relationship = '01';
                      _auth2Accepted = false;
                      _signatureStrokes2.clear();
                      _currentStroke2 = null;
                      widget.draft.guardian2Name = null;
                      widget.draft.guardian2Phone = null;
                      widget.draft.guardian2DeviceUid = null;
                      widget.draft.guardian2DocType = null;
                      widget.draft.guardian2DocNumber = null;
                      widget.draft.guardian2Relationship = null;
                      widget.draft.guardian2RelationshipOther = null;
                      widget.draft.guardian2AuthAccepted = null;
                      widget.draft.guardian2Email = null;
                      widget.draft.guardian2SignatureBase64 = null;
                      widget.draft.guardian2SignatureStrokes = <List<Offset>>[];
                    });
                  },
                  onScanNfc: _scanNfc2,
                  onAuthChanged: (v) => setState(() {
                    _auth2Accepted = v;
                    if (v) _fieldErrors.remove(_GuardianField.auth2);
                  }),
                  onPrivacyTap: _showPrivacyPolicy,
                  onSignatureStart: (offset) {
                    setState(() {
                      _fieldErrors.remove(_GuardianField.signature2);
                      _currentStroke2 = [offset];
                      _signatureStrokes2.add(_currentStroke2!);
                    });
                  },
                  onSignatureUpdate: (offset) {
                    setState(() => _currentStroke2?.add(offset));
                  },
                  onSignatureEnd: () => setState(() => _currentStroke2 = null),
                  onClearSignature: () {
                    setState(() {
                      _signatureStrokes2.clear();
                      _currentStroke2 = null;
                      widget.draft.guardian2SignatureStrokes = <List<Offset>>[];
                      widget.draft.guardian2SignatureBase64 = null;
                    });
                  },
                  onNfcFieldChanged: () => setState(() {}),
                  fieldErrors: _fieldErrors,
                  focusNodes: _focus,
                  onFieldEdited: _clearFieldError,
                ),
              ],
            ],
          ),
        ),
        _NavButtons(onBack: _onBackAction, onContinue: _save),
      ],
    );
  }
}

class _CentredFormSectionHeader extends StatelessWidget {
  const _CentredFormSectionHeader({
    required this.icon,
    required this.title,
    this.required = false,
  });

  final IconData icon;
  final String title;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: AppColors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(child: _buildLabel(title, required)),
      ],
    );
  }
}

class _DocTypeSelector extends StatefulWidget {
  const _DocTypeSelector({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.required = false,
  });

  final String label;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;
  final bool required;

  @override
  State<_DocTypeSelector> createState() => _DocTypeSelectorState();
}

class _DocTypeSelectorState extends State<_DocTypeSelector> {
  final MenuController _menuController = MenuController();

  @override
  Widget build(BuildContext context) {
    final selectedLabel = widget.options[widget.value] ?? '';
    final itemHeight = 48.0;
    final calculatedHeight = (widget.options.length * itemHeight).clamp(
      itemHeight,
      250.0,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(widget.label, widget.required),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            return MenuAnchor(
              controller: _menuController,
              style: MenuStyle(
                fixedSize: WidgetStateProperty.all(
                  Size(constraints.maxWidth, calculatedHeight),
                ),
                maximumSize: WidgetStateProperty.all(
                  Size(constraints.maxWidth, calculatedHeight),
                ),
                backgroundColor: WidgetStateProperty.all(AppColors.white),
                elevation: WidgetStateProperty.all(4),
                shape: WidgetStateProperty.all(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              builder: (context, controller, child) {
                return InkWell(
                  onTap: () {
                    if (controller.isOpen) {
                      controller.close();
                    } else {
                      controller.open();
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      filled: true,
                      fillColor: AppColors.white,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      enabledBorder: _kEnabledBorder,
                      focusedBorder: _kFocusedBorder,
                      border: _kEnabledBorder,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              const Icon(
                                Icons.credit_card_outlined,
                                size: 20,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  selectedLabel,
                                  style: _kInputStyle,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.expand_more,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                );
              },
              menuChildren: widget.options.entries.map((e) {
                return SizedBox(
                  width: constraints.maxWidth,
                  height: itemHeight,
                  child: MenuItemButton(
                    onPressed: () {
                      widget.onChanged(e.key);
                      _menuController.close();
                    },
                    child: Row(
                      children: [
                        const Icon(
                          Icons.credit_card_outlined,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            e.value,
                            style: _kInputStyle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

class _AuthSection extends StatelessWidget {
  const _AuthSection({
    required this.accepted,
    required this.emailController,
    required this.signatureStrokes,
    required this.currentStroke,
    required this.onAcceptedChanged,
    required this.onPrivacyTap,
    required this.onSignatureStart,
    required this.onSignatureUpdate,
    required this.onSignatureEnd,
    required this.onClearSignature,
    this.emailRequired = false,
    this.emailErrorText,
    this.emailFocusNode,
    this.onEmailChanged,
  });

  final bool accepted;
  final TextEditingController emailController;
  final String? emailErrorText;
  final FocusNode? emailFocusNode;
  final VoidCallback? onEmailChanged;
  final List<List<Offset>> signatureStrokes;
  final List<Offset>? currentStroke;
  final ValueChanged<bool> onAcceptedChanged;
  final VoidCallback onPrivacyTap;
  final ValueChanged<Offset> onSignatureStart;
  final ValueChanged<Offset> onSignatureUpdate;
  final VoidCallback onSignatureEnd;
  final VoidCallback onClearSignature;
  final bool emailRequired;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    final signatureLabel = isEs ? 'Firma biométrica' : 'Biometric signature';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFB0B8C4), width: 1.5),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildLabel(
            isEs
                ? 'Autorización de tratamiento de datos'
                : 'Data processing authorization',
            true,
          ),
          const SizedBox(height: 14),

          _AuthCheckbox(
            accepted: accepted,
            onChanged: onAcceptedChanged,
            onPrivacyTap: onPrivacyTap,
          ),
          const SizedBox(height: 16),

          LabeledTextField(
            label: s.email,
            controller: emailController,
            hint: s.emailHint,
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            errorText: emailErrorText,
            focusNode: emailFocusNode,
            onChanged: (_) => onEmailChanged?.call(),
          ),
          const SizedBox(height: 16),

          _buildLabel(signatureLabel, true),
          const SizedBox(height: 6),
          _SignaturePad(
            strokes: signatureStrokes,
            onPanStart: onSignatureStart,
            onPanUpdate: onSignatureUpdate,
            onPanEnd: onSignatureEnd,
            onClear: onClearSignature,
          ),
        ],
      ),
    );
  }
}

class _AuthCheckbox extends StatelessWidget {
  const _AuthCheckbox({
    required this.accepted,
    required this.onChanged,
    required this.onPrivacyTap,
  });

  final bool accepted;
  final ValueChanged<bool> onChanged;
  final VoidCallback onPrivacyTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 24,
          height: 24,
          child: Checkbox(
            value: accepted,
            activeColor: AppColors.primary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            onChanged: (v) => onChanged(v ?? false),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            onTap: () => onChanged(!accepted),
            child: RichText(
              text: TextSpan(
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textPrimary,
                  height: 1.45,
                ),
                children: [
                  TextSpan(
                    text: isEs
                        ? 'El cuidador reconoce haber leído y autorizado el tratamiento de los datos del menor y la '
                        : 'The guardian acknowledges having read and authorized the processing of the minor\'s data and the ',
                  ),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: GestureDetector(
                      onTap: onPrivacyTap,
                      child: Text(
                        isEs ? 'política de privacidad' : 'privacy policy',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primary,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                  TextSpan(text: isEs ? '.' : '.'),
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(
                      color: AppColors.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SignaturePad extends StatelessWidget {
  const _SignaturePad({
    required this.strokes,
    required this.onPanStart,
    required this.onPanUpdate,
    required this.onPanEnd,
    required this.onClear,
  });

  final List<List<Offset>> strokes;
  final ValueChanged<Offset> onPanStart;
  final ValueChanged<Offset> onPanUpdate;
  final VoidCallback onPanEnd;
  final VoidCallback onClear;

  bool get _hasSignature => strokes.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 140,
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFB0B8C4), width: 1.5),
          ),
          clipBehavior: Clip.hardEdge,
          child: GestureDetector(
            onPanStart: (d) => onPanStart(d.localPosition),
            onPanUpdate: (d) => onPanUpdate(d.localPosition),
            onPanEnd: (_) => onPanEnd(),
            child: CustomPaint(
              painter: _SignaturePainter(strokes: strokes),
              child: _hasSignature
                  ? null
                  : Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.edit_outlined,
                            size: 24,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isEs ? 'Firmar aquí' : 'Sign here',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: OutlinedButton.icon(
            onPressed: _hasSignature ? onClear : null,
            style: OutlinedButton.styleFrom(
              side: BorderSide(
                color: _hasSignature
                    ? AppColors.primary
                    : const Color(0xFFB0B8C4),
                width: 1.5,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              foregroundColor: AppColors.primary,
            ),
            icon: const Icon(Icons.refresh, size: 16),
            label: Text(
              isEs ? 'Limpiar firma' : 'Clear signature',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter({required this.strokes});
  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1A1A2E)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke[0].dx, stroke[0].dy);
      for (int i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_SignaturePainter old) => old.strokes != strokes;
}

class _PrivacyPolicyDialog extends StatelessWidget {
  const _PrivacyPolicyDialog();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    isEs ? 'Política de privacidad' : 'Privacy Policy',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 22),
                  onPressed: () => Navigator.of(context).pop(),
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
          const Divider(height: 16),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: isEs
                    ? const [
                        _PolicyTitle(
                          'Política de Privacidad y Tratamiento de Datos Personales (v1.1)',
                        ),
                        SizedBox(height: 12),
                        _PolicySection(
                          title: '1. Responsable del Tratamiento',
                          body:
                              'Health Without Borders es el responsable del tratamiento de los datos personales recopilados a través de esta plataforma de atención médica interoperable.',
                        ),
                        _PolicySection(
                          title: '2. Datos Recopilados',
                          body: '',
                          bullets: [
                            'Datos del menor: Nombres, apellidos, tipo y número de documento, fecha de nacimiento, sexo biológico, dirección y datos de salud (consultas, vacunas, alergias y diagnósticos).',
                            'Datos del cuidador: Nombre completo, parentesco, teléfono, dirección de correo electrónico, tipo y número de documento, e ID del dispositivo NFC.',
                            'Datos biométricos: Firma manuscrita digitalizada como evidencia de autorización legal.',
                          ],
                        ),
                        _PolicySection(
                          title: '3. Finalidad del Tratamiento',
                          body:
                              'Los datos personales y de salud serán tratados exclusivamente para las siguientes finalidades:',
                          bullets: [
                            'Atención clínica, identificación médica y asistencia en salud durante jornadas y brigadas.',
                            'Estructuración y sugerencia asistida de diagnósticos mediante modelos de Inteligencia Artificial (IA/LLM).',
                            'Generación del Resumen Digital de Atención (RDA) y envío al repositorio nacional de salud de Colombia.',
                            'Consolidación de indicadores y estadísticas de brigadas de atención médica.',
                          ],
                        ),
                        _PolicySection(
                          title:
                              '4. Derechos del Titular y del cuidador (Art. 8, Ley 1581/2012)',
                          body:
                              'Como titular o representante legal del menor, usted tiene derecho a: conocer, actualizar y rectificar sus datos personales; solicitar prueba de la autorización otorgada; ser informado sobre el uso de sus datos; presentar quejas ante la Superintendencia de Industria y Comercio (SIC); revocar la autorización o solicitar la supresión de los datos salvo obligación legal o contractual.',
                        ),
                        _PolicySection(
                          title: '5. Seguridad y Confidencialidad',
                          body:
                              'Implementamos protocolos de cifrado y seguridad de alto nivel para garantizar que la información personal y médica se almacene de forma segura y solo sea accesible por partes autorizadas en una emergencia.',
                        ),
                      ]
                    : const [
                        _PolicyTitle(
                          'Privacy Policy and Personal Data Processing Notice (v1.1)',
                        ),
                        SizedBox(height: 12),
                        _PolicySection(
                          title: '1. Data Controller',
                          body:
                              'Health Without Borders is the data controller for personal data collected through this interoperable healthcare platform.',
                        ),
                        _PolicySection(
                          title: '2. Collected Data',
                          body: '',
                          bullets: [
                            'Minor\'s data: Full name, ID type and number, date of birth, biological sex, address, and health records (consultations, vaccines, allergies, diagnoses).',
                            'Guardian\'s data: Full name, relationship, phone number, email address, ID type and number, and NFC device ID.',
                            'Biometric data: Digitalized handwritten signature as legal authorization proof.',
                          ],
                        ),
                        _PolicySection(
                          title: '3. Purpose of Processing',
                          body:
                              'Personal and health data will be processed exclusively for the following purposes:',
                          bullets: [
                            'Clinical care, medical identification, and health assistance during medical brigades.',
                            'Assisted diagnosis structuring and coding via AI/LLM models.',
                            'Creation of the Digital Summary of Care (RDA) sent to Colombia\'s national health repository.',
                            'Consolidation of metrics and brigade analytics.',
                          ],
                        ),
                        _PolicySection(
                          title:
                              '4. Rights of the Data Subject and Guardian (Law 1581/2012)',
                          body:
                              'As data subject or legal guardian, you have the right to access, update, and rectify personal data; request proof of authorization; be informed of data usage; lodge complaints with the Superintendency of Industry and Commerce (SIC); and revoke authorization or request data deletion.',
                        ),
                        _PolicySection(
                          title: '5. Security and Confidentiality',
                          body:
                              'We implement AES-256-GCM encryption at rest and in transit (HTTPS/TLS) to ensure that information remains protected against unauthorized access.',
                        ),
                      ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  s.ok,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PolicyTitle extends StatelessWidget {
  const _PolicyTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
        height: 1.4,
      ),
    );
  }
}

class _PolicySection extends StatelessWidget {
  const _PolicySection({
    required this.title,
    required this.body,
    this.bullets = const [],
  });
  final String title;
  final String body;
  final List<String> bullets;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              body,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ],
          if (bullets.isNotEmpty) ...[
            const SizedBox(height: 4),
            ...bullets.map(
              (b) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '• ',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        b,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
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
    return validationLiveRegion(
      context,
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: AppColors.error, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({required this.requiredForMinor});
  final bool requiredForMinor;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isWarning = requiredForMinor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isWarning ? const Color(0xFFFFF3CD) : const Color(0xFFE8F4FD),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isWarning ? const Color(0xFFD4A017) : const Color(0xFF90CAF9),
          width: 1.5,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isWarning
                ? Icons.warning_amber_rounded
                : Icons.info_outline_rounded,
            size: 22,
            color: isWarning
                ? const Color(0xFF8B6914)
                : const Color(0xFF1565C0),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isWarning
                  ? (s.isEs
                        ? 'El paciente es menor: registre al menos un cuidador.'
                        : 'The patient is a minor: register at least one guardian.')
                  : s.guardianHelper,
              style: TextStyle(
                fontSize: 13,
                color: isWarning
                    ? const Color(0xFF5D4400)
                    : const Color(0xFF0D47A1),
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RelChipSelector extends StatelessWidget {
  const _RelChipSelector({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.required = false,
  });

  final String label;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(label, required),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.entries.map((e) {
            final selected = e.key == value;
            return GestureDetector(
              onTap: () => onChanged(e.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : AppColors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected
                        ? AppColors.primary
                        : const Color(0xFFB0B8C4),
                    width: selected ? 2 : 1.5,
                  ),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  e.value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? AppColors.white : AppColors.textPrimary,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _NfcField extends StatelessWidget {
  const _NfcField({
    required this.controller,
    required this.scanning,
    required this.onScan,
    required this.onChanged,
    this.errorText,
    this.focusNode,
  });

  final TextEditingController controller;
  final bool scanning;
  final VoidCallback onScan;
  final VoidCallback onChanged;
  final String? errorText;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final hasValue = controller.text.trim().isNotEmpty;
    final isEs = s.isEs;
    final deviceLinkedLabel = isEs ? 'Dispositivo vinculado' : 'Linked device';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                style: const TextStyle(
                  fontSize: 14,
                  fontFamily: 'monospace',
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: s.guardianNfcUidHint,
                  hintStyle: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                  filled: true,
                  fillColor: AppColors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  prefixIcon: Icon(
                    Icons.family_restroom,
                    size: 20,
                    color: hasValue
                        ? AppColors.success
                        : AppColors.textSecondary,
                  ),
                  suffixIcon: hasValue
                      ? const Icon(
                          Icons.check_circle,
                          size: 18,
                          color: AppColors.success,
                        )
                      : null,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: Color(0xFFB0B8C4),
                      width: 1.5,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 2,
                    ),
                  ),
                  errorText: errorText,
                  errorMaxLines: 3,
                  errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.error,
                      width: 1.5,
                    ),
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.error,
                      width: 2,
                    ),
                  ),
                ),
                onChanged: (_) => onChanged(),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 44,
              width: 56,
              child: ElevatedButton(
                onPressed: scanning ? null : onScan,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  disabledBackgroundColor: AppColors.disabled,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  elevation: 0,
                ),
                child: scanning
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.white,
                        ),
                      )
                    : const Icon(Icons.nfc, size: 22, color: AppColors.white),
              ),
            ),
          ],
        ),
        if (hasValue) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(
                Icons.check_circle,
                size: 13,
                color: AppColors.success,
              ),
              const SizedBox(width: 4),
              Text(
                '$deviceLinkedLabel: ${controller.text.trim()}',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Guardian2Section extends StatelessWidget {
  const _Guardian2Section({
    required this.nameCtrl,
    required this.phoneCtrl,
    required this.docNumberCtrl,
    required this.uidCtrl,
    required this.emailCtrl,
    required this.relOtherCtrl,
    required this.selectedDocType,
    required this.relationship,
    required this.requiredForMinor,
    required this.authAccepted,
    required this.signatureStrokes,
    required this.currentStroke,
    required this.scanning,
    required this.onDocTypeChanged,
    required this.onRelationshipChanged,
    required this.onRemove,
    required this.onScanNfc,
    required this.onAuthChanged,
    required this.onPrivacyTap,
    required this.onSignatureStart,
    required this.onSignatureUpdate,
    required this.onSignatureEnd,
    required this.onClearSignature,
    required this.onNfcFieldChanged,
    required this.fieldErrors,
    required this.focusNodes,
    required this.onFieldEdited,
  });

  final TextEditingController nameCtrl;
  final TextEditingController phoneCtrl;
  final TextEditingController docNumberCtrl;
  final TextEditingController uidCtrl;
  final TextEditingController emailCtrl;
  final TextEditingController relOtherCtrl;
  final String selectedDocType;
  final String relationship;
  final bool requiredForMinor;
  final bool authAccepted;
  final List<List<Offset>> signatureStrokes;
  final List<Offset>? currentStroke;
  final bool scanning;
  final ValueChanged<String> onDocTypeChanged;
  final ValueChanged<String> onRelationshipChanged;
  final VoidCallback onRemove;
  final VoidCallback onScanNfc;
  final ValueChanged<bool> onAuthChanged;
  final VoidCallback onPrivacyTap;
  final ValueChanged<Offset> onSignatureStart;
  final ValueChanged<Offset> onSignatureUpdate;
  final VoidCallback onSignatureEnd;
  final VoidCallback onClearSignature;
  final VoidCallback onNfcFieldChanged;
  final Map<_GuardianField, String> fieldErrors;
  final Map<_GuardianField, FocusNode> focusNodes;
  final ValueChanged<_GuardianField> onFieldEdited;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    final deleteTooltip = isEs ? 'Eliminar cuidador 2' : 'Remove guardian 2';
    final docTypes = {'CC': s.docTypeCC, 'CE': s.docTypeCE};

    final rels = {
      '01': s.relParents,
      '02': s.relSiblings,
      '03': s.relUncles,
      '04': s.relGrandparents,
      '05': isEs ? 'Otro' : 'Other',
    };

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFB0B8C4), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 0),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Text(
                      '2',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  isEs ? 'Cuidador 2' : 'Guardian 2',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: onRemove,
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: AppColors.error,
                  ),
                  tooltip: deleteTooltip,
                ),
              ],
            ),
          ),
          const Divider(height: 16, thickness: 1, color: Color(0xFFF0F0F0)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LabeledTextField(
                  label: s.guardianFullName,
                  controller: nameCtrl,
                  hint: s.guardianFullNameHint,
                  prefixIcon: Icons.person_outline,
                  requiredField: true,
                  keyboardType: TextInputType.name,
                ),
                const SizedBox(height: 12),
                _RelChipSelector(
                  label: s.guardianRelationship,
                  value: relationship,
                  options: rels,
                  onChanged: onRelationshipChanged,
                ),
                if (relationship == '05') ...[
                  const SizedBox(height: 12),
                  LabeledTextField(
                    label: isEs
                        ? 'Especifique el parentesco'
                        : 'Specify relationship',
                    controller: relOtherCtrl,
                    hint: isEs
                        ? 'Ej. Padrino, vecino, tutor legal'
                        : 'E.g. Godfather, neighbor, legal tutor',
                    prefixIcon: Icons.family_restroom_outlined,
                    requiredField: true,
                    keyboardType: TextInputType.text,
                    errorText: fieldErrors[_GuardianField.relOther2],
                    focusNode: focusNodes[_GuardianField.relOther2],
                    onChanged: (_) => onFieldEdited(_GuardianField.relOther2),
                  ),
                ],
                const SizedBox(height: 12),
                LabeledTextField(
                  label: s.guardianPhoneLabel,
                  controller: phoneCtrl,
                  hint: s.guardianPhoneHint,
                  prefixIcon: Icons.phone_outlined,
                  requiredField: true,
                  keyboardType: TextInputType.phone,
                  errorText: fieldErrors[_GuardianField.phone2],
                  focusNode: focusNodes[_GuardianField.phone2],
                  onChanged: (_) => onFieldEdited(_GuardianField.phone2),
                ),
                const SizedBox(height: 12),
                _DocTypeSelector(
                  label: s.documentTypeLabel,
                  value: selectedDocType,
                  options: docTypes,
                  onChanged: onDocTypeChanged,
                ),
                const SizedBox(height: 12),
                LabeledTextField(
                  label: s.documentNumberLabel,
                  controller: docNumberCtrl,
                  hint: 'Ej. 1234567890',
                  prefixIcon: Icons.badge_outlined,
                  requiredField: true,
                  keyboardType: TextInputType.number,
                  errorText: fieldErrors[_GuardianField.docNumber2],
                  focusNode: focusNodes[_GuardianField.docNumber2],
                  onChanged: (_) => onFieldEdited(_GuardianField.docNumber2),
                ),
                const SizedBox(height: 16),
                _CentredFormSectionHeader(
                  icon: Icons.nfc,
                  title: '${s.guardianNfcDevice} 2',
                ),
                const SizedBox(height: 12),
                _NfcField(
                  controller: uidCtrl,
                  scanning: scanning,
                  onScan: onScanNfc,
                  onChanged: onNfcFieldChanged,
                ),
                const SizedBox(height: 16),
                _AuthSection(
                  accepted: authAccepted,
                  emailController: emailCtrl,
                  emailErrorText: fieldErrors[_GuardianField.email2],
                  emailFocusNode: focusNodes[_GuardianField.email2],
                  onEmailChanged: () => onFieldEdited(_GuardianField.email2),
                  emailRequired: false,
                  signatureStrokes: signatureStrokes,
                  currentStroke: currentStroke,
                  onAcceptedChanged: onAuthChanged,
                  onPrivacyTap: onPrivacyTap,
                  onSignatureStart: onSignatureStart,
                  onSignatureUpdate: onSignatureUpdate,
                  onSignatureEnd: onSignatureEnd,
                  onClearSignature: onClearSignature,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavButtons extends StatelessWidget {
  const _NavButtons({required this.onBack, required this.onContinue});

  final VoidCallback onBack;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        boxShadow: [
          BoxShadow(
            color: Color(0x18000000),
            blurRadius: 10,
            offset: Offset(0, -3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: onBack,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFB0B8C4), width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(
                  Icons.arrow_back,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                label: Text(
                  s.back,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                onPressed: onContinue,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                icon: const Icon(
                  Icons.arrow_forward,
                  size: 18,
                  color: AppColors.white,
                ),
                label: Text(
                  s.continueBtn,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
