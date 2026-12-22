// lib/src/features/nfc/presentation/profile/tabs/profile_tab_vaccines.dart
import 'package:flutter/material.dart';

import '../../../../../design/tokens/app_colors.dart';
import '../../../../../core/i18n/app_strings.dart';
import '../../../domain/patient_record.dart';
import '../../../domain/vaccine_catalog.dart';
import '../shared/profile_card.dart';

class ProfileTabVaccines extends StatelessWidget {
  const ProfileTabVaccines({
    super.key,
    required this.draft,
    required this.canEdit,
    required this.onAdd,
  });

  final PatientFullRecord draft;
  final bool canEdit;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final items = [...draft.vaccinationRecord]
      ..sort((a, b) => a.date.compareTo(b.date));
    final int given = items.where((v) => v.wasGiven).length;
    final int notGiven = items.length - given;

    return Stack(
      children: [
        ListView(
          padding: EdgeInsets.fromLTRB(14, 14, 14, canEdit ? 90 : 24),
          children: [
            Row(
              children: [
                const Icon(
                  Icons.vaccines_outlined,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${s.vaccineSchemeTitle.toUpperCase()} · $given ${given == 1 ? s.vaccineLabelSingle.toUpperCase() : s.vaccineLabelPlural.toUpperCase()}'
                    '${notGiven == 0 ? '' : ' · ${s.vaccinesNotGiven.toUpperCase()}: $notGiven'}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (items.isEmpty)
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFB0B8C4),
                    width: 1.5,
                  ),
                ),
                child: ProfileCard(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.vaccines_outlined,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        s.noVaccinesRegistered,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              for (var i = 0; i < items.length; i++) ...[
                _VaccineCard(item: items[i]),
                if (i < items.length - 1) const SizedBox(height: 10),
              ],
          ],
        ),

        if (canEdit)
          Positioned(
            left: 14,
            right: 14,
            bottom: 30,
            child: SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                onPressed: onAdd,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.add, size: 22, color: AppColors.white),
                label: Text(
                  s.addVaccineButton,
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
    );
  }
}

class _VaccineCard extends StatelessWidget {
  const _VaccineCard({required this.item});

  final VaccinationRecordItem item;

  String _formattedDate(BuildContext context) {
    if (item.date.length < 10) return item.date;
    final datePart = item.date.substring(0, 10);
    final p = datePart.split('-');
    if (p.length != 3) return datePart;

    final s = AppStrings.of(context);
    final isEs = s.isEs;

    if (isEs) {
      return '${p[2]}/${p[1]}/${p[0]}';
    } else {
      return '${p[1]}/${p[2]}/${p[0]}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final (Color color, IconData icon) = switch (item.status) {
      'completed' => (AppColors.success, Icons.vaccines),
      'refused' => (AppColors.warningStrong, Icons.block),
      'not_given' => (AppColors.warningStrong, Icons.do_not_disturb_on),
      _ => (AppColors.warningStrong, Icons.help_outline),
    };
    final String dose = item.dose == boosterDose
        ? s.boosterLabel
        : '${s.doseLabel} ${item.dose}';
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFB0B8C4), width: 1.5),
      ),
      child: ProfileCard(
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.vaccineName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.vaccineStatus(item.status),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: item.wasGiven ? AppColors.textSecondary : color,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$dose · ${_formattedDate(context)} · CVX ${item.vaccineCode}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (item.administratedAt.isNotEmpty)
                    Text(
                      item.administratedAt,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                ],
              ),
            ),
            if (item.wasGiven)
              const Icon(
                Icons.check_circle,
                size: 20,
                color: AppColors.success,
              ),
          ],
        ),
      ),
    );
  }
}
