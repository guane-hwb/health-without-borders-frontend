// lib/src/features/nfc/presentation/patient_allergy_banner.dart

import 'package:flutter/material.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../design/tokens/app_colors.dart';
import '../domain/patient_record.dart';

class PatientAllergyBanner extends StatelessWidget {
  const PatientAllergyBanner({super.key, required this.allergies});

  final List<AllergyInfo> allergies;

  static String formatAllergies(List<AllergyInfo> allergies) {
    return allergies
        .map((a) {
          final allergen = a.allergen.trim();
          final reaction = a.reaction?.trim() ?? '';
          return reaction.isNotEmpty ? '$allergen — $reaction' : allergen;
        })
        .where((s) => s.isNotEmpty)
        .join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    if (allergies.isEmpty) return const SizedBox.shrink();
    final isEs = AppStrings.of(context).isEs;
    final summary = formatAllergies(allergies);
    if (summary.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(
          left: BorderSide(color: AppColors.riskRed, width: 4),
          bottom: BorderSide(color: AppColors.riskRed, width: 1),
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
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: isEs ? 'Alergias: ' : 'Allergies: ',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.riskRed,
                    ),
                  ),
                  TextSpan(
                    text: summary,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
