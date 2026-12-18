// lib/src/features/nfc/domain/register_draft.dart

import 'dart:ui' show Offset;

import 'package:uuid/uuid.dart';

import '../../../core/utils/clinical_time.dart';
import 'patient_record.dart';
import '../../legal/privacy_policy_version.dart';

class RegisterDraft {
  String? deviceUid;
  String documentType = 'TI';
  String documentNumber = '';
  String firstName = '';
  String? secondName;
  String firstLastName = '';
  String? secondLastName;
  DateTime? dob;
  String? biologicalSex;
  String? genderIdentity;
  String? nationalityCode;
  String? nationalityName;
  String? ethnicity;
  String? ethnicCommunity;
  String? disabilityCategory;
  String? bloodType;
  bool isBloodTypeCertified = false;
  double? weight;
  double? height;
  double? muac;
  String? street;
  String addressCity = '';
  String? cityCode;
  String addressState = '';
  String? zone;
  String? guardianName;
  String? guardianRelationship;
  String? guardianRelationshipOther;
  String? guardianPhone;
  String? guardianDeviceUid;
  String? guardianDocType;
  String? guardianDocNumber;
  bool? guardianAuthAccepted;
  String? guardianEmail;
  String? guardianSignatureBase64;

  List<List<Offset>> guardianSignatureStrokes = <List<Offset>>[];
  String? guardian2Name;
  String? guardian2Relationship;
  String? guardian2RelationshipOther;
  String? guardian2Phone;
  String? guardian2DeviceUid;
  String? guardian2DocType;
  String? guardian2DocNumber;
  bool? guardian2AuthAccepted;
  String? guardian2Email;
  String? guardian2SignatureBase64;

  List<List<Offset>> guardian2SignatureStrokes = <List<Offset>>[];
  List<ChronicConditionItem> chronicConditions = [];
  String? personalHistory;
  List<FamilyHistoryItem> familyHistory = [];
  List<MedicationStatementItem> medications = [];
  List<AllergyInfo> allergies = [];

  PatientFullRecord toRecord() {
    final dobStr = dob != null
        ? '${dob!.year}-${dob!.month.toString().padLeft(2, '0')}-${dob!.day.toString().padLeft(2, '0')}'
        : '';
    return PatientFullRecord(
      patientId: const Uuid().v4(),
      deviceUid: deviceUid ?? '',
      patientInfo: PatientInfo(
        identification: PatientIdentification(
          documentType: documentType,
          documentNumber: documentNumber,
        ),
        firstName: firstName,
        secondName: secondName,
        firstLastName: firstLastName,
        secondLastName: secondLastName,
        dob: dobStr,
        nationalityCode: nationalityCode ?? '',
        nationalityName: nationalityName,
        biologicalSex: biologicalSex ?? '',
        genderIdentity: genderIdentity,
        ethnicity: ethnicity,
        ethnicCommunity: ethnicCommunity,
        disabilityCategory: disabilityCategory,
        address: Address(
          street: street,
          city: addressCity,
          cityCode: cityCode,
          state: addressState,
          country: 'COL',
          countryName: 'Colombia',
          zone: zone,
        ),
        bloodType: bloodType,
        isBloodTypeCertified: bloodType != null ? isBloodTypeCertified : false,
        weight: weight,
        height: height,
        muac: muac,
      ),
      guardianInfo: GuardianInfo(
        name: guardianName ?? '',
        relationship: guardianRelationship ?? '01',
        relationshipOther: (guardianRelationship == '05')
            ? guardianRelationshipOther
            : null,
        phone: guardianPhone ?? '',
        deviceUid: guardianDeviceUid,
        documentType: guardianDocType,
        documentNumber: guardianDocNumber,
        consent: (guardianAuthAccepted == true)
            ? GuardianConsent(
                accepted: true,
                acceptedAt: toIso8601WithOffset(DateTime.now()),
                email: guardianEmail,
                signatureBase64: guardianSignatureBase64,
                policyVersion: kPrivacyPolicyVersion,
              )
            : null,
      ),
      guardian2Info: guardian2Name != null && guardian2Name!.isNotEmpty
          ? GuardianInfo(
              name: guardian2Name!,
              relationship: guardian2Relationship ?? '01',
              phone: guardian2Phone ?? '',
              deviceUid: guardian2DeviceUid,
              documentType: guardian2DocType,
              documentNumber: guardian2DocNumber,
              consent: (guardian2AuthAccepted == true)
                  ? GuardianConsent(
                      accepted: true,
                      acceptedAt: toIso8601WithOffset(DateTime.now()),
                      email: guardian2Email,
                      signatureBase64: guardian2SignatureBase64,
                      policyVersion: kPrivacyPolicyVersion,
                    )
                  : null,
            )
          : null,
      backgroundHistory: BackgroundHistory(
        chronicConditions: chronicConditions,
        personalHistory: personalHistory,
        familyHistory: familyHistory,
        medications: medications,
      ),
      allergies: allergies,
      medicalHistory: const [],
      vaccinationRecord: const [],
    );
  }
}
