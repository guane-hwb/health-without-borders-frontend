// lib/src/features/sync/presentation/correct_identity_sheet.dart

import 'package:flutter/material.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../core/validation/identity_validators.dart';
import '../../../design/tokens/app_colors.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../nfc/domain/document_types.dart';
import '../../nfc/domain/identity_correction.dart';
import '../../nfc/domain/patient_record.dart' show PatientFullRecord;
import '../../nfc/domain/patient_record.dart'
    as record_dates
    show tryParsePatientDate;
import '../../nfc/presentation/profile/patient_profile_helpers.dart'
    show docTypeLabel, sexLabel;

/// Corrects who the patient is in a registration the server does not have yet.
/// Pops with the new [PatientIdentity], or null if nothing was changed.
class CorrectIdentitySheet extends StatefulWidget {
  const CorrectIdentitySheet({super.key, required this.record});

  final PatientFullRecord record;

  static Future<PatientIdentity?> show(
    BuildContext context,
    PatientFullRecord record,
  ) => showModalBottomSheet<PatientIdentity>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.white,
    builder: (_) => CorrectIdentitySheet(record: record),
  );

  @override
  State<CorrectIdentitySheet> createState() => _CorrectIdentitySheetState();
}

class _CorrectIdentitySheetState extends State<CorrectIdentitySheet> {
  late final _info = widget.record.patientInfo;
  late final _number = TextEditingController(
    text: isProvisionalDocumentNumber(_info.identification.documentNumber)
        ? ''
        : _info.identification.documentNumber,
  );
  late final _firstName = TextEditingController(text: _info.firstName);
  late final _secondName = TextEditingController(text: _info.secondName ?? '');
  late final _firstLast = TextEditingController(text: _info.firstLastName);
  late final _secondLast = TextEditingController(
    text: _info.secondLastName ?? '',
  );
  late String _type = _info.identification.documentType;
  late String _sex = _info.biologicalSex;
  late DateTime? _dob = record_dates.tryParsePatientDate(_info.dob);

  /// Kept if the patient already had one: it may be written down.
  late final String _provisionalCode =
      isProvisionalDocumentNumber(_info.identification.documentNumber)
      ? _info.identification.documentNumber
      : newProvisionalDocumentNumber();

  bool _checked = false;

  bool get _withoutDocument => kUnidentifiedPatientDocTypes.contains(_type);

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _number,
      _firstName,
      _secondName,
      _firstLast,
      _secondLast,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(TextEditingController c, AppStrings s) =>
      _checked && c.text.trim().isEmpty ? s.formFieldRequired : null;

  String? _numberError(AppStrings s) {
    if (!_checked || _withoutDocument) return null;
    if (_number.text.trim().isEmpty) return s.formFieldRequired;
    return validateDocumentNumber(_number.text) == null
        ? null
        : s.documentNumberInvalid;
  }

  /// A minor needs a guardian, who is registered with them.
  String? _dobError(AppStrings s) {
    final DateTime? dob = _dob;
    if (!_checked) return null;
    if (dob == null) return s.formFieldRequired;
    final DateTime now = DateTime.now();
    final bool minor = dob.isAfter(DateTime(now.year - 18, now.month, now.day));
    return minor && widget.record.guardianInfo.name.trim().isEmpty
        ? s.correctIdentityMinorWithoutGuardian
        : null;
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDob() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? now,
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _dob = picked);
  }

  void _save() {
    final AppStrings s = AppStrings.of(context);
    setState(() => _checked = true);
    if (_numberError(s) != null ||
        _required(_firstName, s) != null ||
        _required(_firstLast, s) != null ||
        _dobError(s) != null) {
      return;
    }
    String? optional(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    Navigator.of(context).pop(
      PatientIdentity(
        documentType: _type,
        documentNumber: _withoutDocument
            ? _provisionalCode
            : _number.text.trim(),
        firstName: _firstName.text.trim(),
        secondName: optional(_secondName),
        firstLastName: _firstLast.text.trim(),
        secondLastName: optional(_secondLast),
        dob: _iso(_dob!),
        biologicalSex: _sex,
      ),
    );
  }

  Widget _text(
    String label,
    TextEditingController controller, {
    bool required = false,
    String? error,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: LabeledTextField(
      label: label,
      controller: controller,
      requiredField: required,
      errorText: error,
      onChanged: (_) => setState(() {}),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final String? dobError = _dobError(s);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              s.correctIdentityTitle,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.correctIdentityHelp,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _type,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: s.documentTypeLabel,
              border: const OutlineInputBorder(),
            ),
            items: <DropdownMenuItem<String>>[
              for (final String code in <String>[
                ...kPatientDocTypes,
                if (!kPatientDocTypes.contains(_type)) _type,
              ])
                DropdownMenuItem<String>(
                  value: code,
                  child: Text(docTypeLabel(s, code)),
                ),
            ],
            onChanged: (String? v) => setState(() => _type = v ?? _type),
          ),
          const SizedBox(height: 14),
          if (_withoutDocument)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                '${s.provisionalCodeLabel}: $_provisionalCode\n'
                '${s.provisionalCodeHint}',
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
            )
          else
            _text(
              s.documentNumberLabel,
              _number,
              required: true,
              error: _numberError(s),
            ),
          _text(
            s.firstNameLabel,
            _firstName,
            required: true,
            error: _required(_firstName, s),
          ),
          _text(s.secondName, _secondName),
          _text(
            s.lastNameLabel,
            _firstLast,
            required: true,
            error: _required(_firstLast, s),
          ),
          _text(s.secondLastName, _secondLast),
          OutlinedButton.icon(
            onPressed: _pickDob,
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text('${s.dobLabel}: ${_dob == null ? '—' : _iso(_dob!)}'),
          ),
          if (dobError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                dobError,
                style: const TextStyle(fontSize: 13, color: AppColors.error),
              ),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String code in const <String>['F', 'M', 'I'])
                ChoiceChip(
                  label: Text(sexLabel(s, code)),
                  selected: _sex == code,
                  onSelected: (_) => setState(() => _sex = code),
                ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text(s.correctIdentitySave),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.cancel),
          ),
        ],
      ),
    );
  }
}
