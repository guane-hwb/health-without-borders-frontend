// lib/src/features/nfc/presentation/profile/tabs/profile_tab_summary.dart

import 'package:flutter/material.dart';

import '../../../../../design/tokens/app_colors.dart';
import '../../../../../core/i18n/app_strings.dart';
import '../../../../../shared/widgets/adaptive_layout.dart';
import '../../../domain/muac.dart';
import '../../../domain/patient_record.dart';
import '../patient_profile_helpers.dart' as helpers;
import '../sheets/edit_vital_signs_helpers.dart';
import '../shared/profile_card.dart';
import '../shared/profile_section_header.dart';
import '../widgets/muac_risk_badge.dart';

class ProfileTabSummary extends StatelessWidget {
  const ProfileTabSummary({
    super.key,
    required this.draft,
    required this.original,
    required this.canEdit,
    required this.onEditVitalSigns,
    required this.onEditAddress,
    required this.onEditGuardian,
    required this.onOpenAllergies,
    required this.onOpenBackground,
    this.onReassignDevice,
  });

  final PatientFullRecord draft;
  final PatientFullRecord original;
  final bool canEdit;
  final VoidCallback onEditVitalSigns;
  final VoidCallback onEditAddress;
  final void Function(int guardianIndex) onEditGuardian;
  final VoidCallback onOpenAllergies;
  final VoidCallback onOpenBackground;
  final VoidCallback? onReassignDevice;

  bool get _allergiesChanged =>
      draft.allergies.length != original.allergies.length;
  @visibleForTesting
  bool get allergiesChanged => _allergiesChanged;

  bool get _backgroundChanged {
    final db = draft.backgroundHistory;
    final ob = original.backgroundHistory;
    if (db == null && ob == null) return false;
    if (db == null || ob == null) return true;
    return db.chronicConditions.length != ob.chronicConditions.length ||
        db.personalHistory != ob.personalHistory ||
        db.familyHistory.length != ob.familyHistory.length ||
        db.medications.length != ob.medications.length;
  }

  @visibleForTesting
  bool get backgroundChanged => _backgroundChanged;

  bool get _weightChanged =>
      draft.patientInfo.weight != original.patientInfo.weight;
  @visibleForTesting
  bool get weightChanged => _weightChanged;

  bool get _heightChanged =>
      draft.patientInfo.height != original.patientInfo.height;
  @visibleForTesting
  bool get heightChanged => _heightChanged;

  bool get _muacChanged => draft.patientInfo.muac != original.patientInfo.muac;
  @visibleForTesting
  bool get muacChanged => _muacChanged;

  /// Whether the arm circumference table applies today (6 to 59 months).
  bool get muacAppliesNow =>
      muacApplies(tryParsePatientDate(draft.patientInfo.dob), DateTime.now());

  bool get _bloodTypeChanged =>
      draft.patientInfo.bloodType != original.patientInfo.bloodType;
  @visibleForTesting
  bool get bloodTypeChanged => _bloodTypeChanged;

  bool get _addressChanged {
    final da = draft.patientInfo.address;
    final oa = original.patientInfo.address;
    return da.street != oa.street ||
        da.city != oa.city ||
        da.state != oa.state ||
        da.zone != oa.zone;
  }

  @visibleForTesting
  bool get addressChanged => _addressChanged;

  bool get _guardianChanged {
    final dg1 = draft.guardianInfo;
    final og1 = original.guardianInfo;

    final g1Changed =
        dg1.name != og1.name ||
        dg1.phone != og1.phone ||
        dg1.relationship != og1.relationship ||
        dg1.relationshipOther != og1.relationshipOther ||
        dg1.docType != og1.docType ||
        dg1.docNumber != og1.docNumber ||
        dg1.documentType != og1.documentType ||
        dg1.documentNumber != og1.documentNumber;

    final dg2 = draft.guardian2Info;
    final og2 = original.guardian2Info;

    if (dg2 == null && og2 == null) return g1Changed;
    if (dg2 == null || og2 == null) return true;

    final g2Changed =
        dg2.name != og2.name ||
        dg2.phone != og2.phone ||
        dg2.relationship != og2.relationship ||
        dg2.relationshipOther != og2.relationshipOther ||
        dg2.docType != og2.docType ||
        dg2.docNumber != og2.docNumber ||
        dg2.documentType != og2.documentType ||
        dg2.documentNumber != og2.documentNumber;

    return g1Changed || g2Changed;
  }

  @visibleForTesting
  bool get guardianChanged => _guardianChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = draft.patientInfo;
    final bg = draft.backgroundHistory;
    final isEs = s.isEs;

    final hasBackgroundData =
        bg != null &&
        (bg.chronicConditions.isNotEmpty ||
            (bg.personalHistory?.trim().isNotEmpty ?? false) ||
            bg.medications.isNotEmpty ||
            bg.familyHistory.isNotEmpty ||
            (bg.familyHistoryNotes?.trim().isNotEmpty ?? false));

    final hasMoreAllergies = draft.allergies.length > 3;
    final hasMoreBackground =
        bg != null &&
        (bg.chronicConditions.length > 3 ||
            bg.medications.length > 3 ||
            bg.familyHistory.length > 3);

    void openAllergies() {
      if (canEdit) {
        onOpenAllergies();
      } else if (draft.allergies.isNotEmpty) {
        _showReadOnlyAllergiesSheet(context, draft.allergies);
      }
    }

    void openBackground() {
      if (canEdit) {
        onOpenBackground();
      } else if (bg != null && hasBackgroundData) {
        _showReadOnlyBackgroundSheet(context, bg);
      }
    }

    final editLabel = s.editUpdate.split('/')[0].trim();
    final viewLabel = isEs ? 'Ver' : 'View';

    final leftColumn = <Widget>[
      _ClickableSection(
        icon: Icons.warning_amber_rounded,
        iconColor: AppColors.error,
        title: s.allergiesSheetTitle.toUpperCase(),
        badge: draft.allergies.length,
        hasChanges: _allergiesChanged,
        onTap: (canEdit || draft.allergies.isNotEmpty) ? openAllergies : null,
        actionLabel: canEdit
            ? editLabel
            : (draft.allergies.isNotEmpty ? viewLabel : null),
        child: draft.allergies.isEmpty
            ? Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      s.noAllergiesRegistered,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final a in draft.allergies.take(3))
                    _AllergySummaryRow(
                      allergen: a.allergen,
                      categoryLabel: _catLabel(context, a.category),
                      reaction: a.reaction,
                    ),
                  if (hasMoreAllergies)
                    _ViewAllFooter(
                      extraCount: draft.allergies.length - 3,
                      onTap: openAllergies,
                    ),
                ],
              ),
      ),
      const SizedBox(height: 14),
      _ClickableSection(
        icon: Icons.history_edu_outlined,
        title: s.backgroundSheetTitle.toUpperCase(),
        hasChanges: _backgroundChanged,
        onTap: (canEdit || hasBackgroundData) ? openBackground : null,
        actionLabel: canEdit
            ? editLabel
            : (hasBackgroundData ? viewLabel : null),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _BackgroundListRow(
              label: s.chronic,
              items: bg == null
                  ? const []
                  : bg.chronicConditions
                        .map((c) => c.chronicDescription.trim())
                        .where((t) => t.isNotEmpty)
                        .toList(),
            ),
            _MiniRow(
              label: s.personalTitle,
              value: (bg?.personalHistory?.trim().isNotEmpty ?? false)
                  ? bg!.personalHistory!.trim()
                  : '—',
              maxLines: 3,
            ),
            _BackgroundMedicationsRow(
              label: s.medications,
              medications: bg?.medications ?? const [],
            ),
            _BackgroundListRow(
              label: s.family,
              items: bg == null
                  ? const []
                  : bg.familyHistory
                        .map((f) => f.conditionDescription.trim())
                        .where((t) => t.isNotEmpty)
                        .toList(),
            ),
            if (hasMoreBackground || (!canEdit && hasBackgroundData))
              _ViewAllFooter(extraCount: 0, onTap: openBackground),
          ],
        ),
      ),
    ];

    final rightColumn = <Widget>[
      ProfileSectionHeader(
        icon: Icons.monitor_heart_outlined,
        title: s.editMeasurements.toUpperCase(),
        actionLabel: canEdit ? s.editUpdate.split('/')[0].trim() : null,
        onAction: canEdit ? onEditVitalSigns : null,
        key: const ValueKey('measurements_header'),
      ),
      const SizedBox(height: 8),
      ProfileCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _VitalCell(
                  icon: Icons.scale_outlined,
                  label: s.weightKg.split(' ')[0],
                  value: p.weight != null
                      ? '${measureText(p.weight!, minDecimals: 1)} kg'
                      : '—',
                  changed: _weightChanged,
                ),
                _VitalDivider(),
                _VitalCell(
                  icon: Icons.straighten,
                  label: s.heightCm.split(' ')[0],
                  value: p.height != null
                      ? '${measureText(p.height!)} cm'
                      : '—',
                  changed: _heightChanged,
                ),
                _VitalDivider(),
                _VitalCell(
                  icon: Icons.bloodtype_outlined,
                  label: s.bloodType.toUpperCase(),
                  value: p.bloodType ?? '—',
                  changed: _bloodTypeChanged,
                ),
              ],
            ),
            if (p.muac != null || muacAppliesNow) ...[
              const Divider(height: 20, color: AppColors.divider),
              _MuacRow(
                muac: p.muac,
                applies: muacAppliesNow,
                changed: _muacChanged,
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      ProfileSectionHeader(
        icon: Icons.person_outline,
        title: s.identification.toUpperCase(),
      ),
      const SizedBox(height: 8),
      ProfileCard(
        child: Column(
          children: [
            _IdRow(
              left: _IdCell(
                label: s.documentTypeLabel,
                value: _docTypeLabel(context, p.identification.documentType),
              ),
              right: _IdCell(
                label: s.documentNumberLabel.split(' ')[0],
                value: p.identification.documentNumber.isEmpty
                    ? '—'
                    : p.identification.documentNumber,
              ),
            ),
            const SizedBox(height: 14),
            _IdRow(
              left: _IdCell(label: s.dobLabel, value: _formatDob(p.dob, isEs)),
              right: _IdCell(
                label: isEs ? 'SEXO BIOLÓGICO' : 'BIOLOGICAL SEX',
                value: _sexLabel(context, p.biologicalSex),
              ),
            ),
            const SizedBox(height: 14),
            _IdRow(
              left: _IdCell(
                label: s.nationality.toUpperCase(),
                value: p.nationalityName ?? p.nationalityCode,
              ),
              right: const SizedBox.shrink(),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      ProfileSectionHeader(
        icon: Icons.location_on_outlined,
        title: s.address.toUpperCase(),
        actionLabel: canEdit ? s.editUpdate.split('/')[0].trim() : null,
        onAction: canEdit ? onEditAddress : null,
      ),
      const SizedBox(height: 8),
      ProfileCard(
        child: Column(
          children: [
            Row(
              children: [
                if (_addressChanged) _OrangeDot(),
                Expanded(
                  child: _IdRow(
                    left: _IdCell(
                      label: s.street.toUpperCase(),
                      value: p.address.street?.isNotEmpty == true
                          ? p.address.street!
                          : '—',
                    ),
                    right: _IdCell(
                      label: s.zone.toUpperCase(),
                      value: p.address.zone == '02' ? s.zoneRural : s.zoneUrban,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _IdRow(
              left: _IdCell(
                label: s.municipality.toUpperCase(),
                value: p.address.city.isNotEmpty ? p.address.city : '—',
              ),
              right: _IdCell(
                label: s.department.toUpperCase(),
                value: p.address.state.isNotEmpty ? p.address.state : '—',
              ),
            ),
          ],
        ),
      ),
      if (onReassignDevice != null) ...[
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onReassignDevice,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.published_with_changes, size: 20),
            label: Text(
              isEs ? 'Reasignar dispositivo' : 'Reassign device',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
      const SizedBox(height: 18),
      if (draft.guardianInfo.name.isNotEmpty ||
          (draft.guardian2Info != null &&
              draft.guardian2Info!.name.isNotEmpty)) ...[
        ProfileSectionHeader(
          icon: Icons.family_restroom,
          title: isEs ? 'CUIDADORES' : 'GUARDIANS',
          actionLabel: null,
          onAction: null,
        ),
        const SizedBox(height: 8),
        if (draft.guardianInfo.name.isNotEmpty) ...[
          ProfileCard(
            child: Stack(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_guardianChanged) _OrangeDot(),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEs ? 'Cuidador Principal' : 'Primary Guardian',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _GuardianContent(guardian: draft.guardianInfo),
                        ],
                      ),
                    ),
                  ],
                ),
                if (canEdit)
                  Positioned(
                    top: -6,
                    right: -6,
                    child: IconButton(
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      onPressed: () => onEditGuardian(1),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (draft.guardian2Info != null &&
            draft.guardian2Info!.name.isNotEmpty) ...[
          const SizedBox(height: 10),
          ProfileCard(
            child: Stack(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_guardianChanged) _OrangeDot(),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEs ? 'Cuidador Secundario' : 'Secondary Guardian',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _GuardianContent(guardian: draft.guardian2Info!),
                        ],
                      ),
                    ),
                  ],
                ),
                if (canEdit)
                  Positioned(
                    top: -6,
                    right: -6,
                    child: IconButton(
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      onPressed: () => onEditGuardian(2),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    ];

    return AdaptiveTextScale(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useTwoColumns =
              constraints.maxWidth >= AppBreakpoints.twoColumn;

          if (useTwoColumns) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 60),
              children: [
                AdaptiveContent(
                  maxWidth: AppBreakpoints.maxTwoColumnWidth,
                  child: Row(
                    key: const ValueKey('profile_summary_two_columns'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: leftColumn,
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: rightColumn,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 60),
            children: [
              AdaptiveContent(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...leftColumn,
                    const SizedBox(height: 18),
                    ...rightColumn,
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _catLabel(BuildContext context, String c) =>
      helpers.allergyCategoryLabel(AppStrings.of(context), c);

  String _docTypeLabel(BuildContext context, String c) =>
      helpers.docTypeLabel(AppStrings.of(context), c);

  String _sexLabel(BuildContext context, String c) =>
      helpers.sexLabel(AppStrings.of(context), c);

  String _formatDob(String dob, bool isEs) {
    final date = tryParsePatientDate(dob);
    if (date == null) return dob.isNotEmpty ? dob : '—';

    if (isEs) {
      const mEs = [
        'enero',
        'febrero',
        'marzo',
        'abril',
        'mayo',
        'junio',
        'julio',
        'agosto',
        'septiembre',
        'octubre',
        'noviembre',
        'diciembre',
      ];
      return '${date.day} de ${mEs[date.month - 1]} de ${date.year}';
    } else {
      const mEn = [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
      ];
      return '${mEn[date.month - 1]} ${date.day}, ${date.year}';
    }
  }
}

class _ClickableSection extends StatelessWidget {
  const _ClickableSection({
    required this.icon,
    required this.title,
    required this.onTap,
    required this.child,
    this.badge = 0,
    this.hasChanges = false,
    this.iconColor = AppColors.primary,
    this.actionLabel,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final int badge;
  final bool hasChanges;
  final VoidCallback? onTap;
  final Widget child;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) {
    final actionColor = iconColor == AppColors.error
        ? AppColors.riskRed
        : AppColors.secondary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: ProfileCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(icon, size: 16, color: iconColor),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          title,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: iconColor,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      if (badge > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: iconColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$badge',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: iconColor,
                            ),
                          ),
                        ),
                      ],
                      if (hasChanges) ...[
                        const SizedBox(width: 6),
                        _OrangeDot(),
                      ],
                    ],
                  ),
                ),
                if (actionLabel != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: actionColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          actionLabel!,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: actionColor,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: actionColor,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

class _MiniRow extends StatelessWidget {
  const _MiniRow({required this.label, required this.value, this.maxLines = 1});
  final String label;
  final String value;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final stackVertically = MediaQuery.textScalerOf(context).scale(14) > 20;
    final labelWidget = Text(
      label,
      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
    );
    final valueWidget = Text(
      value,
      style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: stackVertically
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [labelWidget, const SizedBox(height: 2), valueWidget],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 90, child: labelWidget),
                Expanded(child: valueWidget),
              ],
            ),
    );
  }
}

class _AllergySummaryRow extends StatelessWidget {
  const _AllergySummaryRow({
    required this.allergen,
    required this.categoryLabel,
    this.reaction,
  });

  final String allergen;
  final String categoryLabel;
  final String? reaction;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cleanReaction = reaction?.trim() ?? '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.warning_amber_rounded,
              size: 14,
              color: AppColors.riskRed,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      allergen,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      '($categoryLabel)',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                if (cleanReaction.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${s.reactionLabel}$cleanReaction',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.riskRed,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BackgroundListRow extends StatelessWidget {
  const _BackgroundListRow({required this.label, required this.items});

  final String label;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final stackVertically = MediaQuery.textScalerOf(context).scale(14) > 20;
    final visible = items.take(3).toList();
    final remaining = items.length - visible.length;

    final labelWidget = Text(
      label,
      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
    );

    final contentWidget = visible.isEmpty
        ? const Text(
            '—',
            style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final item in visible)
                Text(
                  item,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (remaining > 0)
                Text(
                  s.moreItems(remaining),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.secondary,
                  ),
                ),
            ],
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: stackVertically
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [labelWidget, const SizedBox(height: 2), contentWidget],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 90, child: labelWidget),
                Expanded(child: contentWidget),
              ],
            ),
    );
  }
}

class _BackgroundMedicationsRow extends StatelessWidget {
  const _BackgroundMedicationsRow({
    required this.label,
    required this.medications,
  });

  final String label;
  final List<MedicationStatementItem> medications;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final stackVertically = MediaQuery.textScalerOf(context).scale(14) > 20;
    final visible = medications.take(3).toList();
    final remaining = medications.length - visible.length;

    final labelWidget = Text(
      label,
      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
    );

    final contentWidget = visible.isEmpty
        ? const Text(
            '—',
            style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final m in visible)
                Text(
                  (m.dosage != null && m.dosage!.trim().isNotEmpty)
                      ? '${m.medicationName} — ${m.dosage!.trim()}'
                      : m.medicationName,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (remaining > 0)
                Text(
                  s.moreItems(remaining),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.secondary,
                  ),
                ),
            ],
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: stackVertically
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [labelWidget, const SizedBox(height: 2), contentWidget],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 90, child: labelWidget),
                Expanded(child: contentWidget),
              ],
            ),
    );
  }
}

class _ViewAllFooter extends StatelessWidget {
  const _ViewAllFooter({required this.extraCount, required this.onTap});

  final int extraCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final text = extraCount > 0
        ? '${s.moreItems(extraCount)} · ${s.viewAll}'
        : s.viewAll;

    return Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          minimumSize: const Size(48, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.secondary,
          ),
        ),
      ),
    );
  }
}

void _showReadOnlyAllergiesSheet(
  BuildContext context,
  List<AllergyInfo> allergies,
) {
  final s = AppStrings.of(context);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.35,
        maxChildSize: 0.9,
        builder: (_, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 20,
                    color: AppColors.riskRed,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.allergiesHeader(allergies.length),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.riskRed,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: s.close,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.divider),
            Expanded(
              child: ListView.separated(
                controller: scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: allergies.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final item = allergies[i];
                  final reaction = item.reaction?.trim() ?? '';
                  final notes = item.notes?.trim() ?? '';
                  return ProfileCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.allergen,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          helpers.allergyCategoryLabel(s, item.category),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (reaction.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF7F0),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.reactionHeader,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.riskRed,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  reaction,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (notes.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            notes,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void _showReadOnlyBackgroundSheet(BuildContext context, BackgroundHistory bg) {
  final s = AppStrings.of(context);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        builder: (_, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.history_edu_outlined,
                    size: 20,
                    color: AppColors.secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.backgroundSheetTitle,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: s.close,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.divider),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(16),
                children: [
                  _ReadOnlySectionTitle(s.chronicConditions),
                  if (bg.chronicConditions.isEmpty)
                    _ReadOnlyEmptyText(s.noChronicConditions)
                  else
                    for (final c in bg.chronicConditions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ProfileCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.chronicDescription,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              if (c.chronicCie10Code != null &&
                                  c.chronicCie10Code!.trim().isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  '${s.cie10Label}${c.chronicCie10Code}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  const SizedBox(height: 12),
                  _ReadOnlySectionTitle(s.medications),
                  if (bg.medications.isEmpty)
                    _ReadOnlyEmptyText(s.noMedications)
                  else
                    for (final m in bg.medications)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ProfileCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.medicationName,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              if (m.dosage != null &&
                                  m.dosage!.trim().isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  m.dosage!.trim(),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                              if (m.notes != null &&
                                  m.notes!.trim().isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  m.notes!.trim(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  const SizedBox(height: 12),
                  _ReadOnlySectionTitle(s.personalHistory),
                  ProfileCard(
                    child: Text(
                      (bg.personalHistory?.trim().isNotEmpty ?? false)
                          ? bg.personalHistory!.trim()
                          : '—',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ReadOnlySectionTitle(s.familyHistory),
                  if (bg.familyHistory.isEmpty)
                    _ReadOnlyEmptyText(s.noFamilyHistoryEntries)
                  else
                    for (final f in bg.familyHistory)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ProfileCard(
                          child: Text(
                            f.conditionDescription,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                  if (bg.familyHistoryNotes != null &&
                      bg.familyHistoryNotes!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    ProfileCard(
                      child: Text(
                        bg.familyHistoryNotes!.trim(),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ReadOnlySectionTitle extends StatelessWidget {
  const _ReadOnlySectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.secondary,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _ReadOnlyEmptyText extends StatelessWidget {
  const _ReadOnlyEmptyText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
      ),
    );
  }
}

class _OrangeDot extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      margin: const EdgeInsets.only(right: 6),
      decoration: const BoxDecoration(
        color: Color(0xFFFF9800),
        shape: BoxShape.circle,
      ),
    );
  }
}

class _VitalCell extends StatelessWidget {
  const _VitalCell({
    required this.icon,
    required this.label,
    required this.value,
    this.changed = false,
  });
  final IconData icon;
  final String label;
  final String value;
  final bool changed;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(icon, size: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.5,
                    height: 1.1,
                  ),
                ),
              ),
              if (changed) ...[const SizedBox(width: 4), _OrangeDot()],
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The arm circumference with its risk level. Outside 6 to 59 months the
/// table does not apply, so a stored value shows without a level.
class _MuacRow extends StatelessWidget {
  const _MuacRow({
    required this.muac,
    required this.applies,
    required this.changed,
  });
  final double? muac;
  final bool applies;
  final bool changed;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final value = muac;
    return Wrap(
      key: const ValueKey('muac_summary_row'),
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        const Icon(
          Icons.accessibility_new,
          size: 12,
          color: AppColors.textSecondary,
        ),
        Text(
          s.muacShort.toUpperCase(),
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
            letterSpacing: 0.5,
          ),
        ),
        if (changed) _OrangeDot(),
        Text(
          value != null ? '${measureText(value, minDecimals: 1)} cm' : '—',
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        if (value != null && applies)
          MuacRiskBadge(risk: classifyMuac(value))
        else if (value != null)
          Text(
            s.muacNoClassification,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
      ],
    );
  }
}

class _VitalDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 32,
    margin: const EdgeInsets.symmetric(horizontal: 12),
    color: AppColors.divider,
  );
}

class _IdRow extends StatelessWidget {
  const _IdRow({required this.left, required this.right});
  final Widget left;
  final Widget right;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 8),
      Expanded(child: right),
    ],
  );
}

class _IdCell extends StatelessWidget {
  const _IdCell({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
          letterSpacing: 0.5,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        value,
        style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
      ),
    ],
  );
}

class _GuardianContent extends StatelessWidget {
  const _GuardianContent({required this.guardian});
  final GuardianInfo guardian;

  String get _initials {
    final p = guardian.name.trim().split(RegExp(r'\s+'));
    return p.length >= 2
        ? '${p[0][0]}${p[1][0]}'.toUpperCase()
        : (p.isNotEmpty ? p[0][0].toUpperCase() : '?');
  }

  @override
  Widget build(BuildContext context) {
    final docType = guardian.docType ?? guardian.documentType ?? 'CC';
    final docNum = guardian.docNumber ?? guardian.documentNumber;
    final hasDocNumber = docNum != null && docNum.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(
                  _initials,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    guardian.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_relLabel(context, guardian)} · ${guardian.phone.isEmpty ? '—' : guardian.phone}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (hasDocNumber) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.badge_outlined,
                          size: 13,
                          color: AppColors.success,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '$docType: ${docNum.trim()}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (guardian.consent?.accepted != true) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.pending_outlined,
                          size: 13,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            AppStrings.of(context).consentPending,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _relLabel(BuildContext context, GuardianInfo g) {
    final s = AppStrings.of(context);
    if (g.relationship == '05') {
      final otherLabel = s.isEs ? 'Otro' : 'Other';
      final detail = g.relationshipOther?.trim();
      return (detail != null && detail.isNotEmpty)
          ? '$otherLabel ($detail)'
          : otherLabel;
    }
    return {
          '01': s.relParents,
          '02': s.relSiblings,
          '03': s.relUncles,
          '04': s.relGrandparents,
        }[g.relationship] ??
        g.relationship;
  }
}
