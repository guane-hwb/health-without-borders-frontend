// lib/src/features/nfc/domain/pending_merge.dart

import 'guardian_identity.dart';
import 'patient_record.dart';

/// [incoming] plus what only [pending] holds: visits, vaccines and the
/// guardians' signed consent.
///
/// [pending] is the copy waiting to be sent, the only place that data exists.
/// [incoming] may come from a guardian device, which holds three visits, three
/// vaccines and no signature, or from the server, which has none of it.
///
/// Allergies and background are not joined: the user can remove them, and
/// joining would bring them back. A visit or a vaccine cannot be removed.
/// Returns [incoming] itself when there is nothing to add.
PatientFullRecord withPendingData(
  PatientFullRecord incoming,
  PatientFullRecord pending,
) {
  final Set<String?> visitIds = incoming.medicalHistory
      .map((MedicalHistoryItem v) => v.encounterIdentifier)
      .toSet();
  final List<MedicalHistoryItem> visits = pending.medicalHistory
      .where(
        (MedicalHistoryItem v) =>
            v.encounterIdentifier != null &&
            !visitIds.contains(v.encounterIdentifier),
      )
      .toList();

  final Set<String?> vaccineIds = incoming.vaccinationRecord
      .map((VaccinationRecordItem v) => v.vaccinationId)
      .toSet();
  final List<VaccinationRecordItem> vaccines = pending.vaccinationRecord
      .where(
        (VaccinationRecordItem v) =>
            v.vaccinationId != null && !vaccineIds.contains(v.vaccinationId),
      )
      .toList();

  final GuardianInfo guardian = _withConsent(
    incoming.guardianInfo,
    pending.guardianInfo,
  );
  final GuardianInfo? guardian2 =
      incoming.guardian2Info == null || pending.guardian2Info == null
      ? incoming.guardian2Info
      : _withConsent(incoming.guardian2Info!, pending.guardian2Info!);

  if (visits.isEmpty &&
      vaccines.isEmpty &&
      identical(guardian, incoming.guardianInfo) &&
      identical(guardian2, incoming.guardian2Info)) {
    return incoming;
  }
  return incoming.copyWith(
    guardianInfo: guardian,
    guardian2Info: guardian2,
    medicalHistory: <MedicalHistoryItem>[...visits, ...incoming.medicalHistory],
    vaccinationRecord: <VaccinationRecordItem>[
      ...vaccines,
      ...incoming.vaccinationRecord,
    ],
  );
}

/// The signed consent belongs to the person who gave it, so it only returns to
/// that same guardian, and never replaces one that is signed.
GuardianInfo _withConsent(GuardianInfo incoming, GuardianInfo pending) {
  bool signed(GuardianInfo g) =>
      (g.consent?.signatureBase64 ?? '').trim().isNotEmpty;
  if (signed(incoming) ||
      !signed(pending) ||
      !isSameGuardian(incoming, pending)) {
    return incoming;
  }
  return incoming.copyWith(consent: pending.consent);
}
