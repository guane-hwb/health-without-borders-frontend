/// Lightweight i18n for Health Without Borders.
///
/// Usage in any widget:
///   final s = AppStrings.of(context);
///   Text(s.login)       // → "Iniciar sesión" or "Sign in"
///   Text(s.readNfc)     // → "Leer NFC" or "Read NFC"
///
/// To change locale, call AppLocale.of(context).setLocale('en') from any widget.
library;

// import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

// ─── Locale state ───────────────────────────────────────────────────────────

class AppLocale extends InheritedWidget {
  const AppLocale({
    super.key,
    required this.locale,
    required this.setLocale,
    required super.child,
  });

  final String locale; // "es" or "en"
  final void Function(String) setLocale;

  static AppLocale of(BuildContext context) {
    final result = context.dependOnInheritedWidgetOfExactType<AppLocale>();
    if (result == null) throw StateError('AppLocale not found');
    return result;
  }

  @override
  bool updateShouldNotify(AppLocale old) => old.locale != locale;
}

// ─── String access ──────────────────────────────────────────────────────────

class AppStrings {
  AppStrings._(this._locale);

  final String _locale;

  bool get isEs => _locale == 'es';

  static AppStrings of(BuildContext context) {
    return AppStrings._(AppLocale.of(context).locale);
  }

  @visibleForTesting
  static AppStrings forTesting(String locale) => AppStrings._(locale);

  /// The keys one locale translates. `_get` shows a missing key as is, so a
  /// test checks that both tables carry the same keys.
  @visibleForTesting
  static Set<String> keysForTesting(String locale) =>
      (locale == 'en' ? _en : _es).keys.toSet();

  String _get(String key) => (_locale == 'en' ? _en : _es)[key] ?? key;

  // ── Auth ────────────────────────────────────────────────────────────────
  String get appName => _get('appName');
  String get appSubtitle => _get('appSubtitle');
  String get signIn => _get('signIn');
  String get welcome => _get('welcome');
  String get welcomeSub => _get('welcomeSub');
  String get email => _get('email');
  String get emailHint => _get('emailHint');
  String get emailRequired => _get('emailRequired');
  String get emailInvalid => _get('emailInvalid');
  String get password => _get('password');
  String get passwordRequired => _get('passwordRequired');
  String get passwordTooShort => _get('passwordTooShort');
  String get login => _get('login');
  String get loginFailed => _get('loginFailed');
  String get loginWrongCredentials => _get('loginWrongCredentials');
  String get loginCaptivePortal => _get('loginCaptivePortal');
  String get loginServerUnavailable => _get('loginServerUnavailable');
  String get enterEmailPassword => _get('enterEmailPassword');
  String get forgotPassword => _get('forgotPassword');
  String get forgotPasswordMessage => _get('forgotPasswordMessage');
  String get ok => _get('ok');
  String get noAccount => _get('noAccount');
  String get contactAdmin => _get('contactAdmin');
  String get sessionExpired => _get('sessionExpired');
  String get passwordHint => _get('passwordHint');

  // ── Home ────────────────────────────────────────────────────────────────
  String get home => _get('home');
  String get readNfc => _get('readNfc');
  String get readNfcSub => _get('readNfcSub');
  String get registerNfc => _get('registerNfc');
  String get registerNfcSub => _get('registerNfcSub');
  String get syncQueue => _get('syncQueue');
  String get allRecordsSynced => _get('allRecordsSynced');
  String get lossOfWristband => _get('lossOfWristband');
  String get lossOfWristbandSub => _get('lossOfWristbandSub');
  String get brigadeHistory => _get('brigadeHistory');
  String get brigadeHistorySub => _get('brigadeHistorySub');
  String pendingSync(int n) => _get('pendingSync').replaceAll('{n}', '$n');

  // ── Common ──────────────────────────────────────────────────────────────
  String get back => _get('back');
  String get next => _get('next');
  String get continueBtn => _get('continueBtn');
  String get cancel => _get('cancel');
  String get save => _get('save');
  String get search => _get('search');
  String get retry => _get('retry');
  String get delete => _get('delete');
  String get confirm => _get('confirm');
  String get confirmChanges => _get('confirmChanges');
  String get loading => _get('loading');
  String get error => _get('error');
  String get success => _get('success');
  String get noData => _get('noData');
  String get searchError => _get('searchError');

  // ── Register NFC ────────────────────────────────────────────────────────
  String get registerTitle => _get('registerTitle');
  String get scanNewWristband => _get('scanNewWristband');
  String get scanNewWristbandSub => _get('scanNewWristbandSub');
  String get wristbandReady => _get('wristbandReady');
  String get nfcNotAvailable => _get('nfcNotAvailable');
  String get manualUidHint => _get('manualUidHint');
  String get validWristbands => _get('validWristbands');
  String get patientData => _get('patientData');
  String get registrationComplete => _get('registrationComplete');
  String get patientRegistered => _get('patientRegistered');
  String get dataSavedLocally => _get('dataSavedLocally');
  String get wristbandWritten => _get('wristbandWritten');
  String get syncPending => _get('syncPending');
  String get confirmRegistration => _get('confirmRegistration');
  String get reviewData => _get('reviewData');
  String get addConsultation => _get('addConsultation');
  String get addVaccine => _get('addVaccine');
  String get goHome => _get('goHome');
  String get saving => _get('saving');
  String get saveError => _get('saveError');
  // New
  String get newPatient => _get('newPatient');
  String get consultationSaved => _get('consultationSaved');
  String get vaccineSaved => _get('vaccineSaved');
  String get discardWrittenTitle => _get('discardWrittenTitle');
  String get discardConsultationMsg => _get('discardConsultationMsg');
  String get discardVaccineMsg => _get('discardVaccineMsg');
  String get keepEditing => _get('keepEditing');
  String get discard => _get('discard');
  String get today => _get('today');
  // Step 1
  String get patientNfcDevice => _get('patientNfcDevice');
  String get patientNfcDeviceSub => _get('patientNfcDeviceSub');
  String get nfcUidRequired => _get('nfcUidRequired');
  // Steps 1 and 2: what «Continuar» found
  String get formMissingPrefix => _get('formMissingPrefix');
  String get formFixPrefix => _get('formFixPrefix');
  String get formFieldRequired => _get('formFieldRequired');

  // ── Patient form fields ─────────────────────────────────────────────────
  String get identification => _get('identification');
  String get documentType => _get('documentType');
  String get documentNumber => _get('documentNumber');
  String get firstNames => _get('firstNames');
  String get secondName => _get('secondName');
  String get firstLastName => _get('firstLastName');
  String get secondLastName => _get('secondLastName');
  String get gender => _get('gender');
  String get dateOfBirth => _get('dateOfBirth');
  String get nationality => _get('nationality');
  String get origin => _get('origin');
  String get cityRegion => _get('cityRegion');
  String get stateDepartment => _get('stateDepartment');
  String get clinicalData => _get('clinicalData');
  String get bloodType => _get('bloodType');
  String get weight => _get('weight');
  String get height => _get('height');

  // ── Guardian ────────────────────────────────────────────────────────────
  String get guardianSection => _get('guardianSection');
  String get guardianName => _get('guardianName');
  String get relationship => _get('relationship');
  String get guardianPhone => _get('guardianPhone');
  String get guardianPin => _get('guardianPin');
  String get guardianDocType => _get('guardianDocType');
  String get guardianDocNumber => _get('guardianDocNumber');
  String get guardianAuthAccepted => _get('guardianAuthAccepted');
  String get guardianEmail => _get('guardianEmail');
  // Edit guardian sheet
  String get editGuardianTitle => _get('editGuardianTitle');
  String get guardianFullName => _get('guardianFullName');
  String get guardianFullNameHint => _get('guardianFullNameHint');
  String get guardianRelationship => _get('guardianRelationship');
  String get guardianPhoneLabel => _get('guardianPhoneLabel');
  String get guardianPhoneHint => _get('guardianPhoneHint');
  String get guardianPhoneInvalid => _get('guardianPhoneInvalid');
  String get guardianNfcDevice => _get('guardianNfcDevice');
  String get guardianNfcUidHint => _get('guardianNfcUidHint');
  String get guardianNfcUnavailable => _get('guardianNfcUnavailable');
  String get guardianNfcError => _get('guardianNfcError');
  String get relParents => _get('relParents');
  String get relSiblings => _get('relSiblings');
  String get relUncles => _get('relUncles');
  String get relGrandparents => _get('relGrandparents');

  // ── Read NFC ────────────────────────────────────────────────────────────
  String get scanWristband => _get('scanWristband');
  String get holdWristband => _get('holdWristband');
  String get scanning => _get('scanning');
  String get scanSuccess => _get('scanSuccess');
  String get scanFailed => _get('scanFailed');
  String get guardianRequired => _get('guardianRequired');
  String get guardianRequiredSub => _get('guardianRequiredSub');
  String get scanGuardianWristband => _get('scanGuardianWristband');
  String get continueToRead => _get('continueToRead');
  String get readyToScan => _get('readyToScan');
  String get emergencyAccessTitle => _get('emergencyAccessTitle');
  String get emergencyAccessDialogBody => _get('emergencyAccessDialogBody');
  String get emergencyAccessSummaryHint => _get('emergencyAccessSummaryHint');

  // ── Patient detail ──────────────────────────────────────────────────────
  String get patient => _get('patient');
  String get guardian => _get('guardian');
  String get medicalHistory => _get('medicalHistory');
  String get medicalStaff => _get('medicalStaff');
  String get consultations => _get('consultations');
  String get vaccines => _get('vaccines');
  String get allergens => _get('allergens');
  String get showVaccines => _get('showVaccines');
  String get moreDetails => _get('moreDetails');
  String get updatePatient => _get('updatePatient');
  String get lastUpdated => _get('lastUpdated');
  String get chronicCondition => _get('chronicCondition');

  // ── Edit screens ────────────────────────────────────────────────────────
  String get editUpdate => _get('editUpdate');
  String get patientInfoReadOnly => _get('patientInfoReadOnly');
  String get fieldsProtected => _get('fieldsProtected');
  String get editableInfo => _get('editableInfo');
  String get address => _get('address');
  String get street => _get('street');
  String get city => _get('city');
  String get state => _get('state');
  String get name => _get('name');

  // ── Edit address sheet ──────────────────────────────────────────────────
  String get editResidence => _get('editResidence');
  String get addressZoneSubtitle => _get('addressZoneSubtitle');
  String get municipality => _get('municipality');
  String get department => _get('department');
  String get zone => _get('zone');
  String get streetHint => _get('streetHint');
  String get cityHint => _get('cityHint');
  String get stateHint => _get('stateHint');
  String get zoneUrban => _get('zoneUrban');
  String get zoneRural => _get('zoneRural');

  // ── Medical history edit ────────────────────────────────────────────────
  String get clinicalEvaluation => _get('clinicalEvaluation');
  String get historyCurrentIllness => _get('historyCurrentIllness');
  String get treatmentPlan => _get('treatmentPlan');
  String get backgroundHistory => _get('backgroundHistory');
  String get chronicConditions => _get('chronicConditions');
  String get personalHistory => _get('personalHistory');
  String get familyHistory => _get('familyHistory');
  String get familyHistoryNotes => _get('familyHistoryNotes');
  String get addFamilyHistory => _get('addFamilyHistory');
  String get condition => _get('condition');
  String get noFamilyHistory => _get('noFamilyHistory');
  String get physicalExam => _get('physicalExam');
  String get generalExam => _get('generalExam');
  String get systemsExam => _get('systemsExam');
  String get add => _get('add');

  // ── Medical staff edit ──────────────────────────────────────────────────
  String get practitioner => _get('practitioner');
  String get healthcareProvider => _get('healthcareProvider');
  String get providerName => _get('providerName');
  String get repsCode => _get('repsCode');
  String get encounter => _get('encounter');
  String get dateTime => _get('dateTime');
  String get diagnosisType => _get('diagnosisType');
  String get careModality => _get('careModality');
  String get dischargeDisposition => _get('dischargeDisposition');

  // ── Loss of device ──────────────────────────────────────────────────
  String get searchPatient => _get('searchPatient');
  String get searchRequiredFields => _get('searchRequiredFields');
  String get searchFieldsRequired => _get('searchFieldsRequired');

  // ── Sync ────────────────────────────────────────────────────────────────
  String get syncTitle => _get('syncTitle');
  String get correctIdentity => _get('correctIdentity');
  String get correctIdentityTitle => _get('correctIdentityTitle');
  String get correctIdentityHelp => _get('correctIdentityHelp');
  String get correctIdentitySave => _get('correctIdentitySave');
  String get correctIdentitySaved => _get('correctIdentitySaved');
  String get correctIdentityAlreadySent => _get('correctIdentityAlreadySent');
  String get correctIdentityFailed => _get('correctIdentityFailed');
  String get correctIdentityMinorWithoutGuardian =>
      _get('correctIdentityMinorWithoutGuardian');
  String get duplicateIdentityWhatToDo => _get('duplicateIdentityWhatToDo');
  String get documentNumberInvalid => _get('documentNumberInvalid');
  String get pendingCopyUnsent => _get('pendingCopyUnsent');
  String get pendingCopyRejected => _get('pendingCopyRejected');
  String get pendingCopyOtherUser => _get('pendingCopyOtherUser');
  String get syncAll => _get('syncAll');
  String get syncNow => _get('syncNow');
  String get review => _get('review');
  String get syncedSuccessfully => _get('syncedSuccessfully');
  String get syncFailedRetry => _get('syncFailedRetry');
  String get allSynced => _get('allSynced');
  String get noRecordsPending => _get('noRecordsPending');
  String get deleteRecord => _get('deleteRecord');
  String get deleteRecordConfirm => _get('deleteRecordConfirm');
  String get pending => _get('pending');
  String get deleteRecordReasonLabel => _get('deleteRecordReasonLabel');
  String get deleteRecordReasonHint => _get('deleteRecordReasonHint');
  String get deleteRecordReasonRequired => _get('deleteRecordReasonRequired');
  String get syncErrorForbidden => _get('syncErrorForbidden');
  String get syncErrorValidation => _get('syncErrorValidation');
  String syncNeedsReview(int n) => _get(
    n == 1 ? 'syncNeedsReviewOne' : 'syncNeedsReviewMany',
  ).replaceAll('{n}', '$n');

  // ── Brigade ─────────────────────────────────────────────────────────────
  String get brigadeOffline => _get('brigadeOffline');
  String get patientsAppearHere => _get('patientsAppearHere');
  String get synchronized => _get('synchronized');
  String get synchronizing => _get('synchronizing');

  // ── NFC Save Flow ──────────────────────────────────────────────────────
  String get putOnWristband => _get('putOnWristband');
  String get placeWristband => _get('placeWristband');
  String get startWriting => _get('startWriting');
  String get syncingServer => _get('syncingServer');
  String get pleaseWait => _get('pleaseWait');
  String get successRegistration => _get('successRegistration');
  String get patientSavedSynced => _get('patientSavedSynced');
  String get patientSavedOnPhone => _get('patientSavedOnPhone');
  String get syncFailed => _get('syncFailed');
  String get writeDevicesAndFinish => _get('writeDevicesAndFinish');
  String get writeDevicesHint => _get('writeDevicesHint');
  String get devicesNotWrittenTitle => _get('devicesNotWrittenTitle');
  String get devicesNotWrittenBody => _get('devicesNotWrittenBody');
  String get writeNow => _get('writeNow');
  String get leaveWithoutWriting => _get('leaveWithoutWriting');
  String get writeLaterFromProfile => _get('writeLaterFromProfile');
  String get patientDeviceNotWritten => _get('patientDeviceNotWritten');
  String get guardianDeviceNotWritten => _get('guardianDeviceNotWritten');
  String guardianDeviceNNotWritten(int n) =>
      _get('guardianDeviceNNotWritten').replaceAll('{n}', '$n');
  String get writeFailedSessionExpired => _get('writeFailedSessionExpired');
  String get writeFailedNoKey => _get('writeFailedNoKey');
  String get writeFailedInvalidKey => _get('writeFailedInvalidKey');
  String get writeFailedNotCompleted => _get('writeFailedNotCompleted');
  String get writeFailedNeedsNtag216 => _get('writeFailedNeedsNtag216');

  // ── Vaccine sheet ──────────────────────────────────────────────────────
  String get vaccine => _get('vaccine');
  String get vaccineName => _get('vaccineName');
  String get cvxCode => _get('cvxCode');
  String get cvxCodeOptional => _get('cvxCodeOptional');
  String get dose => _get('dose');
  String get date => _get('date');
  String get administeredBy => _get('administeredBy');
  String get administeredAt => _get('administeredAt');

  // ── Vital signs sheet ──────────────────────────────────────────────────
  String get editMeasurements => _get('editMeasurements');
  String get weightKg => _get('weightKg');
  String get heightCm => _get('heightCm');
  String get previous => _get('previous');
  String get bloodTypeReadOnly => _get('bloodTypeReadOnly');
  String get muacCm => _get('muacCm');
  String get muacShort => _get('muacShort');
  String get muacAgeHint => _get('muacAgeHint');
  String get muacRangeError => _get('muacRangeError');
  String get muacNoClassification => _get('muacNoClassification');
  String get muacRiskRed => _get('muacRiskRed');
  String get muacRiskYellow => _get('muacRiskYellow');
  String get muacRiskGreen => _get('muacRiskGreen');
  String get muacMeaningRed => _get('muacMeaningRed');
  String get muacMeaningYellow => _get('muacMeaningYellow');
  String get muacMeaningGreen => _get('muacMeaningGreen');
  String get muacActionRed => _get('muacActionRed');
  String get muacActionYellow => _get('muacActionYellow');
  String get muacActionGreen => _get('muacActionGreen');

  // ── Allergen categories ─────────────────────────────────────────────────
  String get allergenMedication => _get('allergenMedication');
  String get allergenFood => _get('allergenFood');
  String get allergenEnvironment => _get('allergenEnvironment');
  String get allergenSkin => _get('allergenSkin');
  String get allergenInsect => _get('allergenInsect');
  String get allergenOther => _get('allergenOther');

  // ── Login screen v2 / Home v2 ──────────────────────────────────────
  String get appSubtitleShort => _get('appSubtitleShort');
  String get emailLabel => _get('emailLabel');
  String get passwordLabel => _get('passwordLabel');
  String get rememberSession => _get('rememberSession');
  String get sessionEncryptedFooter => _get('sessionEncryptedFooter');
  String get goodMorning => _get('goodMorning');
  String get goodAfternoon => _get('goodAfternoon');
  String get goodEvening => _get('goodEvening');
  String get logout => _get('logout');
  String get logoutTitle => _get('logoutTitle');
  String logoutConfirm(String name) =>
      _get('logoutConfirm').replaceAll('{name}', name);
  String get roleDoctor => _get('roleDoctor');
  String get roleNurse => _get('roleNurse');
  String get roleOrgAdmin => _get('roleOrgAdmin');
  String get roleSuperadmin => _get('roleSuperadmin');
  String get offline => _get('offline');

  // Home actions v2 ─────────────────────────────────────────────────────
  String get actionReadNfc => _get('actionReadNfc');
  String get actionReadNfcSub => _get('actionReadNfcSub');
  String get actionNewPatient => _get('actionNewPatient');
  String get actionNewPatientSub => _get('actionNewPatientSub');
  String get actionSearchPatient => _get('actionSearchPatient');
  String get actionSearchPatientSub => _get('actionSearchPatientSub');
  String get actionSearchPatientSubAdmin => _get('actionSearchPatientSubAdmin');
  String get actionPendingSync => _get('actionPendingSync');
  String get actionPendingSyncEmpty => _get('actionPendingSyncEmpty');
  String actionPendingSyncCount(int n) =>
      _get('actionPendingSyncCount').replaceAll('{n}', '$n');

  // Admin v2 ─────────────────────────────────────────────────────────────
  String get kpiUsers => _get('kpiUsers');
  String get kpiSyncedOk => _get('kpiSyncedOk');
  String get adminManageUsers => _get('adminManageUsers');
  String get adminManageUsersSub => _get('adminManageUsersSub');
  String get adminViewPatients => _get('adminViewPatients');
  String get adminViewPatientsSub => _get('adminViewPatientsSub');
  String adminBrigadeHistorySub(int n) =>
      _get('adminBrigadeHistorySub').replaceAll('{n}', '$n');

  // Read NFC v2────────────────────────────────────────────────────────────
  String get readWristbandTitle => _get('readWristbandTitle');
  String get scanGuardianTitle => _get('scanGuardianTitle');
  String get scanPatientHeadline => _get('scanPatientHeadline');
  String get scanPatientHint => _get('scanPatientHint');
  String get scanGuardianHeadline => _get('scanGuardianHeadline');
  String get patientWristbandReady => _get('patientWristbandReady');
  String get nfcNotAvailableHint => _get('nfcNotAvailableHint');
  String get manualPatientUidLabel => _get('manualPatientUidLabel');
  String get manualPatientUidHint => _get('manualPatientUidHint');
  String get manualGuardianUidLabel => _get('manualGuardianUidLabel');
  String get manualGuardianUidHint => _get('manualGuardianUidHint');
  String get useManualUid => _get('useManualUid');
  String get nfcScanningHint => _get('nfcScanningHint');
  String get nfcErrorTimeout => _get('nfcErrorTimeout');
  String get nfcErrorDisabled => _get('nfcErrorDisabled');
  String get nfcErrorAlreadyPresent => _get('nfcErrorAlreadyPresent');
  String get nfcErrorBusy => _get('nfcErrorBusy');
  String get nfcErrorGeneric => _get('nfcErrorGeneric');
  String get nfcApiNotFound => _get('nfcApiNotFound');
  String get nfcApiUnauthorized => _get('nfcApiUnauthorized');
  String get nfcApiServerError => _get('nfcApiServerError');
  String get nfcApiGenericError => _get('nfcApiGenericError');

  // Search v2 ──────────────────────────────────────────────────────────────
  String get searchPatientTitle => _get('searchPatientTitle');
  String get searchSubtitle => _get('searchSubtitle');
  String get searchPrivacyNotice => _get('searchPrivacyNotice');
  String get documentTypeLabel => _get('documentTypeLabel');
  String get documentNumberLabel => _get('documentNumberLabel');
  String get firstNameLabel => _get('firstNameLabel');
  String get lastNameLabel => _get('lastNameLabel');
  String get firstOrSecondLastName => _get('firstOrSecondLastName');
  String get dobLabel => _get('dobLabel');
  String get guardianNameOptionalLabel => _get('guardianNameOptionalLabel');
  String get guardianHelper => _get('guardianHelper');
  String get minThreeChars => _get('minThreeChars');
  String get searchPatientButton => _get('searchPatientButton');
  String get searchFooterNote => _get('searchFooterNote');
  String get searchNoMatch => _get('searchNoMatch');

  // ── Patient profile screen ──────────────────────────────────────────────
  String get unsyncedChanges => _get('unsyncedChanges');
  String get synced => _get('synced');
  String get syncedAt => _get('syncedAt');
  String get syncingBtn => _get('syncingBtn');
  String get syncBtn => _get('syncBtn');
  String get savedChangesMsg => _get('savedChangesMsg');
  String get notAuthorizedConsultations => _get('notAuthorizedConsultations');
  String get discardSheetTitle => _get('discardSheetTitle');
  String get discardSheetMsg => _get('discardSheetMsg');
  String get exit => _get('exit');
  String get tabSummary => _get('tabSummary');
  String get yearsOldSuffix => _get('yearsOldSuffix');
  String get monthOldSingle => _get('monthOldSingle');
  String get monthsOldSuffix => _get('monthsOldSuffix');
  String formatAge(DateTime dob, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    int months = (ref.year - dob.year) * 12 + (ref.month - dob.month);
    if (ref.day < dob.day) months--;
    if (months < 0) months = 0;
    if (months < 24) {
      return '$months ${months == 1 ? monthOldSingle : monthsOldSuffix}';
    }
    final years = months ~/ 12;
    return '$years $yearsOldSuffix';
  }

  String get noAllergiesRegistered => _get('noAllergiesRegistered');
  String get addAllergyBtn => _get('addAllergyBtn');

  // Add allergy sheet ─────────────────────────────────────────────────────
  String get allergyCategoryLabel => _get('allergyCategoryLabel');
  String get allergenLabel => _get('allergenLabel');
  String get allergenHint => _get('allergenHint');
  String get reactionOptionalLabel => _get('reactionOptionalLabel');
  String get reactionHint => _get('reactionHint');
  String get allergiesSheetTitle => _get('allergiesSheetTitle');
  String get backgroundSheetTitle => _get('backgroundSheetTitle');
  String get noChronicConditions => _get('noChronicConditions');

  // Add chronic condition sheet ───────────────────────────────────────────
  String get addChronicConditionTitle => _get('addChronicConditionTitle');
  String get chronicConditionHint => _get('chronicConditionHint');
  String get noMedications => _get('noMedications');
  String get medications => _get('medications');
  String get personalHistoryTitle => _get('personalHistoryTitle');
  String get noFamilyHistoryEntries => _get('noFamilyHistoryEntries');
  String get reactionLabel => _get('reactionLabel');
  String get sexMale => _get('sexMale');
  String get sexFemale => _get('sexFemale');
  String get sexIndeterminate => _get('sexIndeterminate');
  String get docTypeRC => _get('docTypeRC');
  String get docTypeTI => _get('docTypeTI');
  String get docTypeCC => _get('docTypeCC');
  String get docTypeCE => _get('docTypeCE');
  String get docTypePA => _get('docTypePA');
  String get docTypePE => _get('docTypePE');
  String get docTypePT => _get('docTypePT');
  String get docTypeMS => _get('docTypeMS');
  String get docTypeAS => _get('docTypeAS');
  String get docTypeSI => _get('docTypeSI');
  String get provisionalCodeLabel => _get('provisionalCodeLabel');
  String get provisionalCodeHint => _get('provisionalCodeHint');
  String get searchProvisionalCodeHelper => _get('searchProvisionalCodeHelper');
  String get medStatusActive => _get('medStatusActive');
  String get medStatusCompleted => _get('medStatusCompleted');
  String get medStatusStopped => _get('medStatusStopped');
  String get medStatusUnknown => _get('medStatusUnknown');
  String get cie10Label => _get('cie10Label');
  String get consentPending => _get('consentPending');

  // ── Add medication sheet ─────────────────────────────────────────────────
  String get addMedicationTitle => _get('addMedicationTitle');
  String get addMedicationSubtitle => _get('addMedicationSubtitle');
  String get medicationLabel => _get('medicationLabel');
  String get medicationHint => _get('medicationHint');
  String get statusLabel => _get('statusLabel');
  String get dosageLabel => _get('dosageLabel');
  String get dosageHint => _get('dosageHint');
  String get notesLabel => _get('notesLabel');
  String get notesHint => _get('notesHint');

  // ── Edit chronic / personal sheet ────────────────────────────────────────
  String get editChronicPersonalHint => _get('editChronicPersonalHint');

  // ── Allergies tab ────────────────────────────────────────────────────────
  String allergiesHeader(int n) =>
      _get('allergiesHeader').replaceAll('{n}', '$n');
  String get reactionHeader => _get('reactionHeader');
  String get allergyShortMedication => _get('allergyShortMedication');
  String get allergyShortFood => _get('allergyShortFood');
  String get allergyShortEnvironment => _get('allergyShortEnvironment');
  String get allergyShortSkin => _get('allergyShortSkin');
  String get allergyShortInsect => _get('allergyShortInsect');
  String get allergyShortOther => _get('allergyShortOther');

  // ── Summary tab ────────────────────────────────────────────────────────
  String get personalTitle => _get('personalTitle');
  String get chronic => _get('chronic');
  String get family => _get('family');
  String get recordsLabel => _get('recordsLabel');
  String get viewAll => _get('viewAll');
  String get close => _get('close');
  String moreItems(int n) => _get('moreItems').replaceAll('{n}', '$n');

  // ── Consultations View & Detail ─────────────────────────────────────────
  String get consultationsTabTitle => _get('consultationsTabTitle');
  String get noConsultationsRegistered => _get('noConsultationsRegistered');
  String get addConsultationButton => _get('addConsultationButton');
  String get viewDetailHint => _get('viewDetailHint');
  String get consultationDetailTitle => _get('consultationDetailTitle');
  String get careContextSection => _get('careContextSection');
  String get startDateLabel => _get('startDateLabel');
  String get endDateLabel => _get('endDateLabel');
  String get serviceGroupLabel => _get('serviceGroupLabel');
  String get environmentLabel => _get('environmentLabel');
  String get entryRouteLabel => _get('entryRouteLabel');
  String get externalCauseLabel => _get('externalCauseLabel');
  String get docLabelShort => _get('docLabelShort');
  String get diagnosisTitle => _get('diagnosisTitle');
  String get dischargeSection => _get('dischargeSection');
  String get riskFactorsSection => _get('riskFactorsSection');
  String get incapacitySection => _get('incapacitySection');
  String get incapacityScope => _get('incapacityScope');
  String get incapacityDays => _get('incapacityDays');
  String get payerSection => _get('payerSection');
  String get codeLabel => _get('codeLabel');

  // Days & Months Short ─────────────────────────────────────────────────
  String get dayLun => _get('dayLun');
  String get dayMar => _get('dayMar');
  String get dayMie => _get('dayMie');
  String get dayJue => _get('dayJue');
  String get dayVie => _get('dayVie');
  String get daySab => _get('daySab');
  String get dayDom => _get('dayDom');
  String get monEne => _get('monEne');
  String get monFeb => _get('monFeb');
  String get monMarString => _get('monMar');
  String get monMar => _get('monMar');
  String get monAbr => _get('monAbr');
  String get monMay => _get('monMay');
  String get monJun => _get('monJun');
  String get monJul => _get('monJul');
  String get monAgo => _get('monAgo');
  String get monSep => _get('monSep');
  String get monOct => _get('monOct');
  String get monNov => _get('monNov');
  String get monDic => _get('monDic');
  String get timeAm => _get('timeAm');
  String get sourceAiSuggested => _get('sourceAiSuggested');
  String get sourceAiFallback => _get('sourceAiFallback');
  String get sourceUnrecorded => _get('sourceUnrecorded');
  String get codeSuggestedByAi => _get('codeSuggestedByAi');
  String get timePm => _get('timePm');

  // Care Modality Labels ─────────────────────────────────────────────────
  String get modIntramural => _get('modIntramural');
  String get modExtramuralMobil => _get('modExtramuralMobil');
  String get modDomiciliaria => _get('modDomiciliaria');
  String get modJornada => _get('modJornada');
  String get modPrehospitalaria => _get('modPrehospitalaria');
  String get modTelemedicinaInteractiva => _get('modTelemedicinaInteractiva');
  String get modNoInteractiva => _get('modNoInteractiva');
  String get modTelexperticia => _get('modTelexperticia');
  String get modTelemonitoreo => _get('modTelemonitoreo');

  // Service Group Labels
  String get sgConsultaExterna => _get('sgConsultaExterna');
  String get sgApoyoDiagnostico => _get('sgApoyoDiagnostico');
  String get sgInternacion => _get('sgInternacion');
  String get sgQuirurgico => _get('sgQuirurgico');
  String get sgAtencionInmediata => _get('sgAtencionInmediata');

  // Care Environment Labels ─────────────────────────────────────────────────
  String get ceHogar => _get('ceHogar');
  String get ceComunitario => _get('ceComunitario');
  String get ceEscolar => _get('ceEscolar');
  String get ceLaboral => _get('ceLaboral');
  String get ceInstitucional => _get('ceInstitucional');

  // Diagnosis Type Labels ────────────────────────────────────────────────────
  String get dtImpresion => _get('dtImpresion');
  String get dtConfirmadoNuevo => _get('dtConfirmadoNuevo');
  String get dtConfirmadoRepetido => _get('dtConfirmadoRepetido');

  // Discharge Disposition Labels ─────────────────────────────────────────────
  String get ddAltaVoluntaria => _get('ddAltaVoluntaria');
  String get ddFallecido => _get('ddFallecido');
  String get ddRemitido => _get('ddRemitido');
  String get ddAltaMedica => _get('ddAltaMedica');

  // ── Vaccines tab ────────────────────────────────────────────────────────
  String get vaccineSchemeTitle => _get('vaccineSchemeTitle');
  String get vaccineLabelSingle => _get('vaccineLabelSingle');
  String get vaccineLabelPlural => _get('vaccineLabelPlural');
  String get noVaccinesRegistered => _get('noVaccinesRegistered');
  String get addVaccineButton => _get('addVaccineButton');
  String get doseLabel => _get('doseLabel');

  // ── Admin Manage Users ──────────────────────────────────────────────────
  String get manageUsersTitle => _get('manageUsersTitle');
  String get filterAll => _get('filterAll');
  String get filterDoctors => _get('filterDoctors');
  String get filterNurse => _get('filterNurse');
  String get filterCoord => _get('filterCoord');
  String get noUsersInFilter => _get('noUsersInFilter');
  String get createUserTitle => _get('createUserTitle');
  String get userStatusActive => _get('userStatusActive');
  String get userStatusSuspended => _get('userStatusSuspended');
  String get userDetailOrganization => _get('userDetailOrganization');
  String get userDetailStatus => _get('userDetailStatus');
  String get userFormFullNameLabel => _get('userFormFullNameLabel');
  String get userFormEmailLabel => _get('userFormEmailLabel');
  String get userFormPasswordLabel => _get('userFormPasswordLabel');
  String get userFormRoleLabel => _get('userFormRoleLabel');
  String get userFormRequiredFieldsError => _get('userFormRequiredFieldsError');
  String get userFormCreatingStatus => _get('userFormCreatingStatus');
  String get userFormCreateButton => _get('userFormCreateButton');
  String get deletUser => _get('deletUser');
  String get deleting => _get('deleting');
  String get permanentlyDelete => _get('permanentlyDelete');
  String get userFormValidationError => _get('userFormValidationError');

  // ── Super Admin User ──────────────────────────────────────────────────
  String get manageOrgsTitle => _get('manageOrgsTitle');
  String get manageOrgsSubtitle => _get('manageOrgsSubtitle');
  String get brigadeStatsTitle => _get('brigadeStatsTitle');
  String get brigadeStatsSubtitle => _get('brigadeStatsSubtitle');
  String get statsScreenTitle => _get('statsScreenTitle');
  String get statsTotalPatients => _get('statsTotalPatients');
  String get statsTotalVaccines => _get('statsTotalVaccines');
  String get statsTotalAllergies => _get('statsTotalAllergies');
  String get statsMinorsPercentage => _get('statsMinorsPercentage');
  String get statsMinorsAsOfToday => _get('statsMinorsAsOfToday');
  String get statsVaccineDistribution => _get('statsVaccineDistribution');
  String get statsAllergyDistribution => _get('statsAllergyDistribution');
  String get statsNationalityDistribution =>
      _get('statsNationalityDistribution');
  String get statsScreenTitleOrg => _get('statsScreenTitleOrg');
  String get statsFilterAll => _get('statsFilterAll');
  String get statsTotalEncounters => _get('statsTotalEncounters');
  String get statsEmpty => _get('statsEmpty');
  String get statsOfflineHint => _get('statsOfflineHint');
  String get statsForbidden => _get('statsForbidden');
  String get statsRangeAll => _get('statsRangeAll');
  String get statsRangeThisMonth => _get('statsRangeThisMonth');
  String get statsRangeLast30 => _get('statsRangeLast30');
  String get statsRangeCustom => _get('statsRangeCustom');
  String get manageOrgsScreenTitle => _get('manageOrgsScreenTitle');
  String get orgsNoOrganizations => _get('orgsNoOrganizations');
  String get orgsCreateOrgTitle => _get('orgsCreateOrgTitle');
  String get orgsStepBasicData => _get('orgsStepBasicData');
  String get orgsStepAdminUser => _get('orgsStepAdminUser');
  String get orgsStepSummary => _get('orgsStepSummary');
  String get orgsFieldNameLabel => _get('orgsFieldNameLabel');
  String get orgsFieldEmailLabel => _get('orgsFieldEmailLabel');
  String get orgsFieldAdminNameLabel => _get('orgsFieldAdminNameLabel');
  String get orgsFieldAdminEmailLabel => _get('orgsFieldAdminEmailLabel');
  String get orgsFieldAdminPassLabel => _get('orgsFieldAdminPassLabel');
  String get orgsSummarySubtitle => _get('orgsSummarySubtitle');
  String get orgsLabelOrganization => _get('orgsLabelOrganization');
  String get orgsLabelOfficialEmail => _get('orgsLabelOfficialEmail');
  String get orgsLabelAdministrator => _get('orgsLabelAdministrator');
  String get orgsLabelAdminEmail => _get('orgsLabelAdminEmail');
  String get orgsLabelProvisionalPass => _get('orgsLabelProvisionalPass');
  String get step => _get('step');
  String get labelNameAdmin => _get('labelNameAdmin');
  String get orgDetailTitle => _get('orgDetailTitle');
  String get orgDetailId => _get('orgDetailId');
  String get orgDeleteButton => _get('orgDeleteButton');
  String get orgDeleteDialogTitle => _get('orgDeleteDialogTitle');
  String get orgDeleteDialogContent => _get('orgDeleteDialogContent');
  String statsComparedTo(String from, String to) =>
      _get('statsComparedTo').replaceAll('{from}', from).replaceAll('{to}', to);
  String statsGeneratedAt(String time) =>
      _get('statsGeneratedAt').replaceAll('{time}', time);
  String statsLessThan(int threshold) =>
      _get('statsLessThan').replaceAll('{k}', '$threshold');
  String statsTrendSuppressed(int threshold) =>
      _get('statsTrendSuppressed').replaceAll('{k}', '$threshold');
  String statsSmallCellNote(int threshold) => _get(
    'statsSmallCellNote',
  ).replaceAll('{max}', '${threshold - 1}').replaceAll('{k}', '$threshold');
  String get statsOthers => _get('statsOthers');
  String get statsDownloadCsv => _get('statsDownloadCsv');
  String get statsCsvFailed => _get('statsCsvFailed');
  String get passwordTooShort8 => _get('passwordTooShort8');

  String get offlineModeBadge => _get('offlineModeBadge');
  String get loginNetworkRequired => _get('loginNetworkRequired');

  String get unlockTitle => _get('unlockTitle');
  String get unlockSubtitle => _get('unlockSubtitle');
  String get unlockPasswordHint => _get('unlockPasswordHint');
  String get unlockButton => _get('unlockButton');
  String get unlockIncorrectPassword => _get('unlockIncorrectPassword');
  String unlockAttemptsRemaining(int n) =>
      _get('unlockAttemptsRemaining').replaceAll('{n}', '$n');
  String get unlockLockedOut => _get('unlockLockedOut');
  String get switchUser => _get('switchUser');

  // ── Access / Session / Home warnings ────────────────────────────────────
  String get accessRestrictedTitle => _get('accessRestrictedTitle');
  String get accessRestrictedMessage => _get('accessRestrictedMessage');
  String get sessionInactiveRelogin => _get('sessionInactiveRelogin');
  String get offlineSearchRequired => _get('offlineSearchRequired');
  String get unsupportedRoleTitle => _get('unsupportedRoleTitle');
  String get unsupportedRoleBody => _get('unsupportedRoleBody');
  String get roleUnknown => _get('roleUnknown');
  String get changePassword => _get('changePassword');
  String logoutPendingWebWarning(int n) =>
      _get('logoutPendingWebWarning').replaceAll('{n}', '$n');
  String logoutPendingMobileWarning(int n) =>
      _get('logoutPendingMobileWarning').replaceAll('{n}', '$n');
  String syncNoticeCount(int n) =>
      _get(n == 1 ? 'syncNoticeOne' : 'syncNoticeMany').replaceAll('{n}', '$n');
  String webUnsentChangesWarning(int n) =>
      _get('webUnsentChangesWarning').replaceAll('{n}', '$n');
  String get patientDeviceNotRead => _get('patientDeviceNotRead');
  String get offlineReadOnlyBanner => _get('offlineReadOnlyBanner');
  String get requiresConnection => _get('requiresConnection');

  String get dictationStartLabel => _get('dictationStartLabel');
  String get dictationStopLabel => _get('dictationStopLabel');
  String get dictationListeningHint => _get('dictationListeningHint');
  String get dictationUnavailableHint => _get('dictationUnavailableHint');
  String get dictationOfflineLanguageHint =>
      _get('dictationOfflineLanguageHint');
  // ══════════════════════════════════════════════════════════════════════════
  // TRANSLATIONS
  // ══════════════════════════════════════════════════════════════════════════

  static const Map<String, String> _es = {
    // Auth
    'appName': 'Health Without Borders',
    'appSubtitle': 'Historia clínica interoperable\npara población migrante',
    'signIn': 'Iniciar sesión',
    'welcome': 'Bienvenido',
    'welcomeSub': 'Acceda con su cuenta institucional',
    'email': 'Correo electrónico',
    'emailHint': 'Ingrese su correo',
    'emailRequired': 'Ingrese su correo electrónico',
    'emailInvalid': 'Correo electrónico no válido',
    'password': 'Contraseña',
    'passwordRequired': 'Ingrese su contraseña',
    'passwordTooShort': 'La contraseña debe tener al menos 6 caracteres',
    'login': 'Iniciar sesión',
    'loginFailed': 'No se pudo iniciar sesión. Intente de nuevo.',
    'loginWrongCredentials': 'Correo o contraseña incorrectos.',
    'loginCaptivePortal':
        'La red Wi-Fi pide aceptar sus condiciones en el navegador. Ábralo, acéptelas y vuelva a intentar.',
    'loginServerUnavailable':
        'El servidor no responde. Intente de nuevo en unos minutos.',
    'enterEmailPassword': 'Ingrese correo y contraseña.',
    'forgotPassword': '¿Olvidó su contraseña?',
    'forgotPasswordMessage':
        'Contacte al administrador del sistema para restablecer su contraseña.',
    'ok': 'Entendido',
    'noAccount': '¿No tiene cuenta?',
    'contactAdmin': 'Contacte a su administrador',
    'sessionExpired': 'Sesión expirada. Inicie sesión nuevamente.',
    'passwordHint': 'Escriba su contraseña',

    // Home
    'home': 'Inicio',
    'readNfc': 'Leer NFC',
    'readNfcSub': 'Escanear dispositivo NFC',
    'registerNfc': 'Registrar NFC',
    'registerNfcSub': 'Registrar nuevo paciente',
    'syncQueue': 'Sincronización',
    'allRecordsSynced': 'Todo sincronizado',
    'lossOfWristband': 'Pérdida de dispositivo NFC',
    'lossOfWristbandSub': 'El paciente perdió el dispositivo NFC.',
    'brigadeHistory': 'Historial de brigadas',
    'brigadeHistorySub': 'Ver el estado de los pacientes.',
    'pendingSync': '{n} registro(s) pendiente(s)',

    // Common
    'back': 'Atrás',
    'next': 'Siguiente',
    'continueBtn': 'Continuar',
    'cancel': 'Cancelar',
    'save': 'Guardar',
    'search': 'Buscar',
    'retry': 'Reintentar',
    'delete': 'Eliminar',
    'confirm': 'Confirmar',
    'confirmChanges': 'Confirmar cambios',
    'loading': 'Cargando...',
    'error': 'Error',
    'success': 'Éxito',
    'noData': 'Sin datos',
    'searchError': 'No se pudo completar la búsqueda. Inténtelo de nuevo.',

    // Register NFC
    'registerTitle': 'Registrar NFC',
    'scanNewWristband': 'Acerque un dispositivo NFC nuevo',
    'scanNewWristbandSub': 'El sistema verificará que no esté asignada',
    'wristbandReady': 'lista — nueva',
    'nfcNotAvailable': 'NFC no disponible. Use entrada manual.',
    'manualUidHint': 'Código manual del dispositivo',
    'validWristbands': 'Dispositivos NFC válidos: NTAG213/215/216 *',
    'patientData': 'Datos del paciente',
    'registrationComplete': 'Registro completo',
    'patientRegistered': 'Paciente registrado',
    'dataSavedLocally': 'Guardados localmente',
    'wristbandWritten': 'Escrita y sellada',
    'syncPending': 'Pendiente (1 registro)',
    'confirmRegistration': 'Confirmar registro',
    'reviewData': 'Revisar datos',
    'addConsultation': 'Añadir consulta',
    'addVaccine': 'Añadir vacuna',
    'goHome': 'Volver al inicio',
    'saving': 'Guardando...',
    'saveError': 'Error al guardar',
    'newPatient': 'Nuevo paciente',
    'consultationSaved': 'Consulta guardada exitosamente',
    'vaccineSaved': 'Vacuna guardada exitosamente',
    'discardWrittenTitle': '¿Descartar lo escrito?',
    'discardConsultationMsg': 'Lo que escribió en esta consulta se perderá.',
    'discardVaccineMsg':
        'Lo que escribió en este registro de vacunas se perderá.',
    'keepEditing': 'Seguir editando',
    'discard': 'Descartar',
    'today': 'Hoy',
    'patientNfcDevice': 'Dispositivo NFC del paciente',
    'patientNfcDeviceSub':
        'Acerque el dispositivo NFC o ingrese el UID manualmente.',
    'nfcUidRequired': 'Debe escanear o ingresar el UID del dispositivo NFC.',
    'formMissingPrefix': 'Faltan',
    'formFixPrefix': 'Corrija',
    'formFieldRequired': 'Este campo es obligatorio.',

    // Patient form
    'identification': 'Identificación',
    'documentType': 'Tipo de documento',
    'documentNumber': 'Número de documento',
    'firstNames': 'Nombres *',
    'secondName': 'Segundo nombre',
    'firstLastName': 'Primer apellido *',
    'secondLastName': 'Segundo apellido',
    'gender': 'Género *',
    'dateOfBirth': 'Fecha de nacimiento *',
    'nationality': 'Nacionalidad *',
    'origin': 'Procedencia',
    'cityRegion': 'Ciudad / región',
    'stateDepartment': 'Departamento / estado',
    'clinicalData': 'Datos clínicos',
    'bloodType': 'Tipo de sangre',
    'weight': 'Peso (Kg)',
    'height': 'Estatura (cm)',

    // Guardian
    'guardianSection': 'Cuidador (menores de 18)',
    'guardianName': 'Nombre del cuidador *',
    'relationship': 'Parentesco',
    'guardianPhone': 'Teléfono del cuidador *',
    'guardianPin': 'PIN de 4 dígitos del cuidador *',

    // Read NFC
    'scanWristband': 'Acerque el dispositivo NFC',
    'holdWristband': 'Mantenga contacto 2 segundos',
    'scanning': 'Buscando señal NFC...',
    'scanSuccess': '¡Datos leídos correctamente!',
    'scanFailed': 'Lectura fallida',
    'guardianRequired': 'Verificación de cuidador requerida',
    'guardianRequiredSub':
        'Este paciente es menor de edad. Escanee el dispositivo NFC del cuidador para acceder al registro.',
    'scanGuardianWristband': 'Escanear el dispositivo NFC del cuidador',
    'continueToRead': 'Continuar a Leer NFC',
    'readyToScan': 'Listo para escanear',
    'emergencyAccessTitle': 'Acceso de emergencia',
    'emergencyAccessDialogBody':
        'Va a ver datos de un menor sin la autorización del cuidador. Este acceso queda registrado. ¿Continuar?',
    'emergencyAccessSummaryHint':
        'Muestra los datos de triaje del chip (identificación, documento, alergias, tipo de sangre y condiciones crónicas). Queda registrado.',

    // Patient detail
    'patient': 'Paciente',
    'guardian': 'Cuidador',
    'medicalHistory': 'Historial médico',
    'medicalStaff': 'Personal médico',
    'consultations': 'Consultas',
    'vaccines': 'Vacunas',
    'allergens': 'Alérgenos',
    'showVaccines': 'Ver vacunas',
    'moreDetails': 'Más detalles',
    'updatePatient': 'Actualizar paciente',
    'lastUpdated': 'Última actualización',
    'chronicCondition': 'Condición crónica',

    // Edit screens
    'editUpdate': 'Editar / actualizar',
    'patientInfoReadOnly': 'Información del paciente (solo lectura)',
    'fieldsProtected':
        'Nombre, fecha de nacimiento, sexo, tipo de sangre y documento están protegidos por el backend.',
    'editableInfo': 'Información editable',
    'address': 'Dirección',
    'street': 'Dirección',
    'city': 'Ciudad',
    'state': 'Departamento',
    'name': 'Nombre',

    // Edit address sheet
    'editResidence': 'Editar residencia',
    'addressZoneSubtitle': 'Dirección y zona del paciente',
    'municipality': 'Municipio',
    'department': 'Departamento',
    'zone': 'Zona',
    'streetHint': 'ej: Cra. 18 #27-43',
    'cityHint': 'ej: Riohacha',
    'stateHint': 'ej: La Guajira',
    'zoneUrban': 'Urbana',
    'zoneRural': 'Rural',

    // Medical history
    'clinicalEvaluation': 'Evaluación clínica',
    'historyCurrentIllness': 'Enfermedad actual',
    'treatmentPlan': 'Plan de tratamiento / observaciones',
    'backgroundHistory': 'Antecedentes',
    'chronicConditions': 'Condiciones crónicas',
    'personalHistory': 'Antecedentes personales',
    'familyHistory': 'Antecedentes familiares',
    'familyHistoryNotes': 'Notas de antecedentes familiares (texto libre)',
    'addFamilyHistory': 'Agregar antecedente familiar',
    'condition': 'Condición',
    'noFamilyHistory': 'Sin antecedentes familiares registrados.',
    'physicalExam': 'Examen físico',
    'generalExam': 'Examen físico general',
    'systemsExam': 'Revisión por sistemas',
    'add': 'Agregar',

    // Medical staff
    'practitioner': 'Profesional de salud',
    'healthcareProvider': 'Prestador de servicios',
    'providerName': 'Nombre del prestador',
    'repsCode': 'Código REPS',
    'encounter': 'Encuentro',
    'dateTime': 'Fecha y hora',
    'diagnosisType': 'Tipo de diagnóstico',
    'careModality': 'Modalidad de atención',
    'dischargeDisposition': 'Condición al egreso',

    // Loss of device NFC
    'searchPatient': 'Buscar paciente',
    'searchRequiredFields': 'Los cuatro campos son requeridos para buscar.',
    'searchFieldsRequired':
        'Número de documento, fecha de nacimiento, nombre y apellido son requeridos.',

    // Sync
    'syncTitle': 'Pendientes por sincronizar',
    'correctIdentity': 'Corregir datos',
    'correctIdentityTitle': 'Corregir datos del paciente',
    'correctIdentityHelp':
        'Este registro aún no ha llegado al servidor. Después de enviarlo, '
        'estos datos ya no se pueden cambiar desde la app.',
    'correctIdentitySave': 'Guardar y enviar',
    'correctIdentitySaved':
        'Datos corregidos. Los dispositivos del paciente y del cuidador tienen '
        'los datos anteriores: actualícelos desde el perfil.',
    'correctIdentityAlreadySent':
        'Este registro ya se envió: sus datos no se cambiaron.',
    'correctIdentityFailed':
        'No se pudieron guardar los datos corregidos. Intente de nuevo.',
    'correctIdentityMinorWithoutGuardian':
        'Con esta fecha es menor de edad, y el registro no tiene cuidador.',
    'duplicateIdentityWhatToDo':
        'Si el número está mal escrito, corríjalo aquí. Si es la misma '
        'persona, búsquela y registre la atención en su perfil.',
    'documentNumberInvalid':
        'Número de documento inválido (5 a 20 caracteres, sin símbolos)',
    'pendingCopyUnsent':
        'Este paciente tiene cambios sin enviar. Se muestra la copia de este '
        'dispositivo: puede no incluir lo registrado en otros equipos.',
    'pendingCopyRejected':
        'El servidor no aceptó los últimos cambios de este paciente. Se '
        'muestra la copia de este dispositivo. Revísela en «Pendientes por '
        'sincronizar».',
    'pendingCopyOtherUser':
        'Otra persona tiene cambios sin enviar de este paciente en este '
        'dispositivo. Se abre solo para consulta hasta que inicie sesión y '
        'los sincronice.',
    'syncAll': 'Sincronizar todo',
    'syncNow': 'Sync ahora',
    'review': 'Revisar',
    'syncedSuccessfully': 'Sincronizado correctamente',
    'syncFailedRetry': 'Sincronización fallida — se reintentará',
    'allSynced': 'Todo sincronizado',
    'noRecordsPending': 'No hay registros pendientes.',
    'deleteRecord': '¿Eliminar registro?',
    'deleteRecordConfirm':
        'Esto eliminará permanentemente el registro local. Si no ha sido sincronizado, los datos se perderán.',
    'pending': 'Pendiente',
    'deleteRecordReasonLabel': 'Motivo de eliminación *',
    'deleteRecordReasonHint':
        'Indique por qué descarta este registro clínico...',
    'deleteRecordReasonRequired':
        'Debe ingresar un motivo para descartar registros clínicos.',
    'syncErrorForbidden':
        'No tiene permisos para enviar este cambio. Pida a un médico o enfermero que lo revise o lo registre.',
    'syncErrorValidation':
        'El servidor rechazó este registro por un dato inválido. Ábralo con «Revisar» para verificarlo y comuníquese con soporte si el problema continúa.',
    'syncNeedsReviewOne': '1 registro necesita revisión',
    'syncNeedsReviewMany': '{n} registros necesitan revisión',

    // Brigade
    'brigadeOffline': 'Modo brigada — Sin conexión',
    'patientsAppearHere': 'Los pacientes aparecerán aquí al sincronizarse',
    'synchronized': 'Sincronizado',
    'synchronizing': 'Sincronizando',

    // NFC Save Flow
    'putOnWristband': 'Coloque el dispositivo NFC',
    'placeWristband': 'Acerque el dispositivo NFC para cargar la información.',
    'startWriting': 'Iniciar escritura',
    'syncingServer': 'Sincronizando con el servidor...',
    'pleaseWait': 'Espere un momento mientras se carga la información.',
    'successRegistration': 'Registro exitoso',
    'patientSavedSynced': 'Paciente guardado localmente y sincronizado',
    'patientSavedOnPhone': 'Paciente guardado en este teléfono',
    'syncFailed': 'Sincronización fallida',
    'writeDevicesAndFinish': 'Grabar dispositivos y terminar',
    'writeDevicesHint':
        'Toque «Grabar dispositivos y terminar» y acerque los dispositivos al '
        'teléfono.',
    'devicesNotWrittenTitle': 'Los dispositivos no se han grabado',
    'devicesNotWrittenBody':
        'El registro quedó guardado en este teléfono, pero ningún dispositivo '
        'tiene todavía sus datos.',
    'writeNow': 'Grabar ahora',
    'leaveWithoutWriting': 'Salir sin grabar',
    'writeLaterFromProfile': 'Grabar luego desde el perfil',
    'patientDeviceNotWritten': 'Dispositivo del paciente: no grabado',
    'guardianDeviceNotWritten': 'Dispositivo del cuidador: no grabado',
    'guardianDeviceNNotWritten': 'Dispositivo del cuidador {n}: no grabado',
    'writeFailedSessionExpired':
        'Su sesión expiró. Inicie sesión de nuevo para grabarlo.',
    'writeFailedNoKey': 'No hay clave NFC disponible en este teléfono.',
    'writeFailedInvalidKey':
        'La clave NFC no es válida. Contacte al administrador.',
    'writeFailedNotCompleted':
        'La grabación no se completó (falló o se omitió).',
    'writeFailedNeedsNtag216':
        'Se omitió: los datos no caben en un NTAG215; se requiere un '
        'dispositivo NTAG216.',

    // Vaccine
    'vaccine': 'Vacuna',
    'vaccineName': 'Nombre de la vacuna',
    'cvxCode': 'Código CVX',
    'cvxCodeOptional': 'Código CVX (opcional)',
    'dose': 'Dosis',
    'date': 'Fecha',
    'administeredBy': 'Administrada por',
    'administeredAt': 'Administrada en',

    // Allergen categories
    'allergenMedication': 'Medicamento',
    'allergenFood': 'Alimento',
    'allergenEnvironment': 'Sustancia ambiental',
    'allergenSkin': 'Sustancia en piel',
    'allergenInsect': 'Picadura insectos',
    'allergenOther': 'Otra',
    // ── Login v2 / Home v2 ──
    'appSubtitleShort': 'Historia clínica móvil para brigadas',
    'emailLabel': 'CORREO ELECTRÓNICO',
    'passwordLabel': 'CONTRASEÑA',
    'rememberSession': 'Recordar sesión',
    'sessionEncryptedFooter': 'Sesión cifrada · Cumple Ley 1581/2012',
    'goodMorning': 'Buenos días',
    'goodAfternoon': 'Buenas tardes',
    'goodEvening': 'Buenas noches',
    'logout': 'Cerrar sesión',
    'logoutTitle': 'Cerrar sesión',
    'logoutConfirm': '¿Seguro que desea cerrar la sesión, {name}?',
    'roleDoctor': 'Médico',
    'roleNurse': 'Enfermero/a',
    'roleOrgAdmin': 'Administrador',
    'roleSuperadmin': 'Superadmin',
    'offline': 'Sin conexión',
    // Home actions v2
    'actionReadNfc': 'Leer NFC',
    'actionReadNfcSub': 'Escanear dispositivo NFC',
    'actionNewPatient': 'Nuevo paciente',
    'actionNewPatientSub': 'Primer ingreso del paciente',
    'actionSearchPatient': 'Buscar paciente',
    'actionSearchPatientSub': 'Dispositivo NFC perdido o dañado',
    'actionSearchPatientSubAdmin': 'Solo lectura',
    'actionPendingSync': 'Pendientes por sincronizar',
    'actionPendingSyncEmpty': 'Todos los registros sincronizados',
    'actionPendingSyncCount': '{n} registros sin enviar',
    // Admin v2
    'kpiUsers': 'Usuarios',
    'kpiSyncedOk': 'Sync OK',
    'adminManageUsers': 'Gestionar usuarios',
    'adminManageUsersSub': 'Doctores y enfermeros',
    'adminViewPatients': 'Ver pacientes',
    'adminViewPatientsSub': 'Solo lectura',
    'adminBrigadeHistorySub': '{n} pacientes sincronizados',
    // Read NFC v2
    'readWristbandTitle': 'Leer dispositivo NFC',
    'scanGuardianTitle': 'Dispositivo del cuidador',
    'scanPatientHeadline': 'Acerque el dispositivo NFC',
    'scanPatientHint': 'Acerque el dispositivo NFC del paciente',
    'scanGuardianHeadline': 'Acerque el dispositivo NFC del cuidador',
    'patientWristbandReady': 'Dispositivo del paciente leído',
    'nfcNotAvailableHint': 'NFC no disponible. Use el campo manual debajo.',
    'manualPatientUidLabel': 'Código del dispositivo del paciente',
    'manualPatientUidHint': 'Ej. 04:1A:2C:DE:3F:40:80',
    'manualGuardianUidLabel': 'Código del dispositivo del cuidador',
    'manualGuardianUidHint': 'Ej. 04:8E:7F:11:22:33:44',
    'useManualUid': 'Buscar por código',
    'nfcScanningHint':
        'Mantenga el dispositivo cerca de la parte trasera del equipo.',
    'nfcErrorTimeout':
        'No se detectó ningún dispositivo. Acérquelo al lector e intente de nuevo.',
    'nfcErrorDisabled':
        'El NFC está apagado. Actívelo en los ajustes del equipo.',
    'nfcErrorAlreadyPresent': 'Retire el dispositivo y vuelva a acercarlo.',
    'nfcErrorBusy': 'Ya hay otra lectura NFC en curso. Espere un momento.',
    'nfcErrorGeneric': 'No se pudo leer el dispositivo. Intente de nuevo.',
    'nfcApiNotFound': 'No se encontró ningún paciente con este dispositivo.',
    'nfcApiUnauthorized': 'No tiene permisos para consultar este paciente.',
    'nfcApiServerError':
        'El servidor no respondió. Intente de nuevo en unos momentos.',
    'nfcApiGenericError': 'No se pudo consultar el paciente. Intente de nuevo.',
    // Search v2
    'searchPatientTitle': 'Buscar paciente',
    'searchSubtitle': 'Identificación estricta · Ley 1581/2012',
    'searchPrivacyNotice':
        'Use esta búsqueda solo cuando el paciente no tiene su dispositivo NFC. Todos los campos son obligatorios.',
    'documentTypeLabel': 'Tipo doc.',
    'documentNumberLabel': 'Número de documento',
    'firstNameLabel': 'Primer nombre',
    'lastNameLabel': 'Apellido',
    'firstOrSecondLastName': 'Primer o segundo apellido',
    'dobLabel': 'Fecha de nacimiento',
    'guardianNameOptionalLabel': 'Nombre del cuidador (si es menor)',
    'guardianHelper': 'Verificación adicional · coincidencia parcial permitida',
    'minThreeChars': 'Mínimo 3 caracteres',
    'searchPatientButton': 'Buscar paciente',
    'searchFooterNote':
        'Se devolverá exactamente un registro o ninguno.\nPor privacidad, no se exponen listas.',
    'searchNoMatch':
        'No se encontró ningún paciente con esos datos. Verifique los campos.',

    // Vital signs sheet
    'editMeasurements': 'Editar mediciones',
    'weightKg': 'Peso (KG)',
    'heightCm': 'Altura (CM)',
    'previous': 'Anterior',
    'bloodTypeReadOnly': 'Tipo de sangre',
    'muacCm': 'Circunferencia de brazo (CM)',
    'muacShort': 'Circ. brazo',
    'muacAgeHint': 'Niñas y niños de 6 a 59 meses',
    'muacRangeError':
        'La circunferencia de brazo debe estar entre 5 cm y 30 cm',
    'muacNoClassification': 'Sin clasificación: fuera de 6 a 59 meses',
    'muacRiskRed': 'ROJO',
    'muacRiskYellow': 'AMARILLO',
    'muacRiskGreen': 'VERDE',
    'muacMeaningRed': 'Alto riesgo de muerte asociada a desnutrición',
    'muacMeaningYellow': 'Riesgo de muerte asociada a desnutrición',
    'muacMeaningGreen':
        'Negativo para riesgo de muerte asociada a desnutrición',
    'muacActionRed': 'Remisión inmediata a Salud.',
    'muacActionYellow':
        'Confirme el estado nutricional con peso y talla y remita a alguna de '
        'las modalidades de la Estrategia de Atención y Prevención de la '
        'Desnutrición.',
    'muacActionGreen':
        'Confirme el estado nutricional con peso y talla. Remita a la '
        'Estrategia de Atención y Prevención de la Desnutrición si cumple '
        'los criterios de inclusión.',

    // Patient profile screen
    'unsyncedChanges': 'Cambios sin sincronizar',
    'synced': 'Sincronizado',
    'syncedAt': 'Sincronizado · {time}',
    'syncingBtn': 'Sincronizando...',
    'syncBtn': 'Sincronizar',
    'savedChangesMsg': 'Cambios guardados. Se sincronizarán automáticamente.',
    'notAuthorizedConsultations':
        'No autorizado: solo doctores pueden agregar consultas.',
    'discardSheetTitle': '¿Descartar lo que escribió?',
    'discardSheetMsg': 'Lo que escribió en esta hoja se perderá.',
    'exit': 'Salir',
    'tabSummary': 'Resumen',
    'yearsOldSuffix': 'años',
    'monthOldSingle': 'mes',
    'monthsOldSuffix': 'meses',
    'noAllergiesRegistered': 'Sin alergias registradas.',
    'addAllergyBtn': 'Agregar alergia',
    'allergyCategoryLabel': 'Categoría',
    'allergenLabel': 'Alérgeno',
    'allergenHint': 'ej: Penicilina, Maní, Polen...',
    'reactionOptionalLabel': 'Reacción (opcional)',
    'reactionHint': 'ej: Erupción cutánea generalizada, Edema labial...',
    'allergiesSheetTitle': 'Alergias',
    'backgroundSheetTitle': 'Antecedentes',
    'noChronicConditions': 'Sin condiciones crónicas.',
    'addChronicConditionTitle': 'Agregar condición crónica',
    'chronicConditionHint':
        'ej: Diabetes mellitus tipo 2, Hipertensión arterial...',
    'noMedications': 'Sin medicamentos registrados.',
    'medications': 'Medicamentos',
    'personalHistoryTitle': 'Historial personal',
    'noFamilyHistoryEntries': 'Sin antecedentes familiares.',
    'reactionLabel': 'Reacción: ',
    'sexMale': 'Masculino',
    'sexFemale': 'Femenino',
    'sexIndeterminate': 'Indeterminado',
    'docTypeRC': 'Reg. civil',
    'docTypeTI': 'Tarjeta identidad',
    'docTypeCC': 'Cédula',
    'docTypeCE': 'Céd. extranjería',
    'docTypePA': 'Pasaporte',
    'docTypePE': 'Permiso esp.',
    'docTypePT': 'PPT',
    'docTypeMS': 'Menor s/ID',
    'docTypeAS': 'Adulto s/ID',
    'docTypeSI': 'Sin documento',
    'provisionalCodeLabel': 'Código provisional',
    'provisionalCodeHint':
        'Anótelo en el carné: sirve para encontrar al paciente si pierde su '
        'dispositivo.',
    'searchProvisionalCodeHelper':
        'Si no tiene documento, escriba su código provisional (SIN-…).',
    'editGuardianTitle': 'Editar cuidador',
    'guardianFullName': 'Nombre completo',
    'guardianFullNameHint': 'ej: Carmen Vargas Pinto',
    'guardianRelationship': 'Parentesco',
    'guardianPhoneLabel': 'Teléfono',
    'guardianPhoneHint': 'ej: +57 310 482 9914',
    'guardianPhoneInvalid':
        'Teléfono inválido: escriba el indicativo y el número, por ejemplo +57 310 482 9914',
    'guardianNfcDevice': 'Dispositivo NFC del cuidador',
    'guardianNfcUidHint': 'UID del dispositivo NFC',
    'guardianNfcUnavailable': 'NFC no disponible. Ingrese el UID manualmente.',
    'guardianNfcError': 'No se pudo leer el dispositivo. Inténtelo de nuevo.',
    'relParents': 'Padres',
    'relSiblings': 'Hermanos',
    'relUncles': 'Tíos',
    'relGrandparents': 'Abuelos',
    'medStatusActive': 'Activo',
    'medStatusCompleted': 'Completado',
    'medStatusStopped': 'Suspendido',
    'medStatusUnknown': 'Desconocido',
    'cie10Label': 'CIE-10: ',
    'consentPending': 'Consentimiento pendiente',

    // Add medication sheet
    'addMedicationTitle': 'Agregar medicamento',
    'addMedicationSubtitle': 'Registrar medicamento actual del paciente',
    'medicationLabel': 'Medicamento *',
    'medicationHint': 'ej: Metformina 850mg',
    'statusLabel': 'Estado',
    'dosageLabel': 'Posología',
    'dosageHint': 'ej: 1 tableta cada 12 horas',
    'notesLabel': 'Notas',
    'notesHint': 'Observaciones adicionales',

    // Edit chronic / personal sheet
    'editChronicPersonalHint': 'Describa la información en texto libre...',

    // Allergies tab
    'allergiesHeader': 'ALERGIAS · {n}',
    'reactionHeader': 'REACCIÓN',
    'allergyShortMedication': 'Medicamento',
    'allergyShortFood': 'Alimento',
    'allergyShortEnvironment': 'Sust. ambiente',
    'allergyShortSkin': 'Sust. piel',
    'allergyShortInsect': 'Picadura',
    'allergyShortOther': 'Otra',

    // Summary tab
    'personalTitle': 'Personal',
    'chronic': 'Crónicos',
    'family': 'Familiares',
    'recordsLabel': 'registros',
    'viewAll': 'Ver todo',
    'close': 'Cerrar',
    'moreItems': '+{n} más',

    // Consultations & Detail Detail
    'consultationsTabTitle': 'Consultas',
    'noConsultationsRegistered': 'Sin consultas registradas.',
    'addConsultationButton': 'Agregar consulta',
    'viewDetailHint': 'Ver detalle',
    'consultationDetailTitle': 'Detalle de consulta',
    'careContextSection': 'Contexto de atención',
    'startDateLabel': 'Fecha inicio',
    'endDateLabel': 'Fecha fin',
    'serviceGroupLabel': 'Grupo servicio',
    'environmentLabel': 'Entorno',
    'entryRouteLabel': 'Vía ingreso',
    'externalCauseLabel': 'Causa externa',
    'docLabelShort': 'Doc.',
    'diagnosisTitle': 'Diagnósticos',
    'dischargeSection': 'Egreso',
    'riskFactorsSection': 'Factores de riesgo',
    'incapacitySection': 'Incapacidad',
    'incapacityScope': 'Alcance',
    'incapacityDays': 'Días',
    'payerSection': 'Pagador',
    'codeLabel': 'Código',
    'dayLun': 'lun',
    'dayMar': 'mar',
    'dayMie': 'mié',
    'dayJue': 'jue',
    'dayVie': 'vie',
    'daySab': 'sáb',
    'dayDom': 'dom',
    'monEne': 'ene',
    'monFeb': 'feb',
    'monMarString': 'mar',
    'monMar': 'mar',
    'monAbr': 'abr',
    'monMay': 'may',
    'monJun': 'jun',
    'monJul': 'jul',
    'monAgo': 'ago',
    'monSep': 'sep',
    'monOct': 'oct',
    'monNov': 'nov',
    'monDic': 'dic',
    'timeAm': 'a.m.',
    'sourceAiSuggested': 'Sugerido por IA',
    'sourceAiFallback': 'IA: sin código válido',
    'sourceUnrecorded': 'Origen no registrado',
    'codeSuggestedByAi': 'Código sugerido por IA',
    'timePm': 'p.m.',
    'modIntramural': 'Intramural',
    'modExtramuralMobil': 'Extramural móvil',
    'modDomiciliaria': 'Domiciliaria',
    'modJornada': 'Jornada',
    'modPrehospitalaria': 'Prehospitalaria',
    'modTelemedicinaInteractiva': 'Telemedicina interactiva',
    'modNoInteractiva': 'No interactiva',
    'modTelexperticia': 'Telexperticia',
    'modTelemonitoreo': 'Telemonitoreo',
    'sgConsultaExterna': 'Consulta externa',
    'sgApoyoDiagnostico': 'Apoyo diagnóstico',
    'sgInternacion': 'Internación',
    'sgQuirurgico': 'Quirúrgico',
    'sgAtencionInmediata': 'Atención inmediata',
    'ceHogar': 'Hogar',
    'ceComunitario': 'Comunitario',
    'ceEscolar': 'Escolar',
    'ceLaboral': 'Laboral',
    'ceInstitucional': 'Institucional',
    'dtImpresion': 'Impresión diagnóstica',
    'dtConfirmadoNuevo': 'Confirmado nuevo',
    'dtConfirmadoRepetido': 'Confirmado repetido',
    'ddAltaVoluntaria': 'Alta voluntaria',
    'ddFallecido': 'Paciente fallecido',
    'ddRemitido': 'Remitido',
    'ddAltaMedica': 'Alta médica',

    // vaccine tab
    'vaccineSchemeTitle': 'Esquema',
    'vaccineLabelSingle': 'Vacuna',
    'vaccineLabelPlural': 'Vacunas',
    'noVaccinesRegistered': 'No hay vacunas registradas.',
    'addVaccineButton': 'Agregar vacuna',
    'doseLabel': 'Dosis',

    // Admin Manage Users
    'manageUsersTitle': 'Gestionar usuarios',
    'filterAll': 'Todos',
    'filterDoctors': 'Doctores',
    'filterNurse': 'Enfermería',
    'filterCoord': 'Administrador',
    'noUsersInFilter': 'No hay usuarios en este filtro.',
    'createUserTitle': 'Crear usuario',
    'userStatusActive': 'Activo',
    'userStatusSuspended': 'Suspendido',
    'userDetailOrganization': 'Organización',
    'userDetailStatus': 'Estado',
    'userFormFullNameLabel': 'Nombre completo *',
    'userFormEmailLabel': 'Correo electrónico *',
    'userFormPasswordLabel': 'Contraseña temporal *',
    'userFormRoleLabel': 'Rol *',
    'userFormRequiredFieldsError': 'Complete todos los campos requeridos.',
    'userFormCreatingStatus': 'Creando...',
    'userFormCreateButton': 'Crear usuario',
    'deletUser': 'Eliminar usuario',
    'deleting': 'Eliminando...',
    'permanentlyDelete': 'Esta acción eliminará permanentemente a',
    'userFormValidationError':
        'Revise por favor que los datos estén bien diligenciados',

    // Super Admin
    'manageOrgsTitle': 'Organizaciones',
    'manageOrgsSubtitle': 'Crear y gentionar organizaciones',
    'brigadeStatsTitle': 'Estadísticas de brigadas',
    'brigadeStatsSubtitle': 'Ver métricas consolidadas',
    'statsScreenTitle': 'Estadísticas Globales',
    'statsTotalPatients': 'Pacientes Totales',
    'statsTotalVaccines': 'Vacunas Aplicadas',
    'statsTotalAllergies': 'Alergias Detectadas',
    'statsMinorsPercentage': 'Porcentaje Menores',
    'statsMinorsAsOfToday': 'menores a día de hoy, no de la fecha del rango',
    'statsVaccineDistribution': 'Distribución de Vacunas',
    'statsAllergyDistribution': 'Distribución de Alergias',
    'statsNationalityDistribution': 'Distribución por Nacionalidad',
    'statsScreenTitleOrg': 'Estadísticas de mi Organización',
    'statsFilterAll': 'Todas',
    'statsTotalEncounters': 'Consultas Médicas',
    'statsEmpty': 'Aún no hay datos para este período.',
    'statsOfflineHint':
        'Las estadísticas requieren conexión. Revise su red e inténtelo de nuevo.',
    'statsForbidden': 'Su rol no tiene acceso a las estadísticas.',
    'statsRangeAll': 'Todo',
    'statsRangeThisMonth': 'Este mes',
    'statsRangeLast30': 'Últimos 30 días',
    'statsRangeCustom': 'Personalizado',
    'manageOrgsScreenTitle': 'Organizaciones',
    'orgsNoOrganizations': 'No hay organizaciones registradas.',
    'orgsCreateOrgTitle': 'Crear organización',
    'orgsStepBasicData': 'Datos básicos',
    'orgsStepAdminUser': 'Usuario Administrador',
    'orgsStepSummary': 'Resumen',
    'orgsFieldNameLabel': 'Nombre de la organización *',
    'orgsFieldEmailLabel': 'Correo electrónico oficial *',
    'orgsFieldAdminNameLabel': 'Nombre del administrador *',
    'orgsFieldAdminEmailLabel': 'Correo del administrador *',
    'orgsFieldAdminPassLabel': 'Contraseña provisional *',
    'orgsSummarySubtitle':
        'Confirme los datos antes de proceder a la creación.',
    'orgsLabelOrganization': 'Organización',
    'orgsLabelOfficialEmail': 'Email Oficial',
    'orgsLabelAdministrator': 'Administrador',
    'orgsLabelAdminEmail': 'Email Admin',
    'orgsLabelProvisionalPass': 'Contraseña prov.',
    'step': 'Paso',
    'labelNameAdmin': 'Nombre del administrador',
    'orgDetailTitle': 'Detalle de la Organización',
    'orgDetailId': 'ID de Organización',
    'orgDeleteButton': 'Eliminar Organización',
    'orgDeleteDialogTitle': '¿Eliminar organización?',
    'orgDeleteDialogContent':
        'Esta acción eliminará permanentemente la organización {name} y todos sus datos asociados.',
    'statsComparedTo': 'Comparado con {from} – {to}',
    'statsGeneratedAt': 'Generado el {time}',
    'statsLessThan': 'menos de {k}',
    'statsTrendSuppressed': '— sin comparación: menos de {k}',
    'statsSmallCellNote':
        'Las cantidades de 1 a {max} se muestran como «menos de {k}» para que no se pueda identificar a un paciente.',
    'statsOthers': 'Otras',
    'statsDownloadCsv': 'Descargar CSV',
    'statsCsvFailed': 'No se pudo descargar el CSV. Inténtalo de nuevo.',
    'passwordTooShort8': 'La contraseña debe tener al menos 8 caracteres',

    'offlineModeBadge': 'Modo sin conexión',
    'loginNetworkRequired':
        'Se requiere conexión a internet para el primer inicio de sesión.',

    'unlockTitle': 'Sesión bloqueada',
    'unlockSubtitle': 'Ingrese su contraseña para reanudar la sesión.',
    'unlockPasswordHint': 'Contraseña de la cuenta',
    'unlockButton': 'Desbloquear',
    'unlockIncorrectPassword': 'Contraseña incorrecta.',
    'unlockAttemptsRemaining':
        'Contraseña incorrecta. Le quedan {n} intento(s).',
    'unlockLockedOut':
        'Demasiados intentos fallidos. La sesión ha sido cerrada por seguridad.',
    'switchUser': 'Cambiar de usuario',

    // Access / Session / Home warnings
    'accessRestrictedTitle': 'Acceso Restringido',
    'accessRestrictedMessage':
        'No tiene permisos suficientes para acceder a esta sección.',
    'sessionInactiveRelogin': 'Sesión no activa. Vuelva a iniciar sesión.',
    'offlineSearchRequired':
        'Sin conexión a Internet. Por favor, conéctese a una red para realizar búsquedas.',
    'unsupportedRoleTitle': 'Rol no soportado en esta versión',
    'unsupportedRoleBody':
        'Por favor, comuníquese con el administrador para verificar sus permisos o actualice la app.',
    'roleUnknown': 'Desconocido',
    'changePassword': 'Cambiar contraseña',
    'logoutPendingWebWarning':
        'Atención: {n} registro(s) no se pudieron sincronizar. Al cerrar sesión se ELIMINARÁN de este navegador y no se podrán recuperar.',
    'logoutPendingMobileWarning':
        'Atención: Hay {n} registro(s) pendiente(s) por sincronizar en este dispositivo.',
    'syncNoticeOne': '1 aviso',
    'syncNoticeMany': '{n} avisos',
    'webUnsentChangesWarning':
        'Hay {n} cambio(s) sin enviar: no cierre esta pestaña hasta sincronizar.',
    'patientDeviceNotRead':
        'No se ha leído el dispositivo del paciente. Vuelva al paso 1.',
    'offlineReadOnlyBanner': 'Vista sin conexión · solo lectura',
    'requiresConnection': 'Requiere conexión',

    'dictationStartLabel': 'Dictar por voz',
    'dictationStopLabel': 'Detener dictado',
    'dictationListeningHint': 'Escuchando... toque el micrófono para detener',
    'dictationUnavailableHint':
        'Micrófono no disponible. Verifique los permisos o descargue el idioma Español en Ajustes → Sistema → Idiomas → Reconocimiento de voz sin conexión.',
    'dictationOfflineLanguageHint':
        'Para dictar sin conexión, descargue el idioma Español en Ajustes → Sistema → Idiomas → Reconocimiento de voz sin conexión.',
  };

  static const Map<String, String> _en = {
    // Auth
    'appName': 'Health Without Borders',
    'appSubtitle': 'Interoperable clinical history\nfor migrant population',
    'signIn': 'Sign in',
    'welcome': 'Welcome',
    'welcomeSub': 'Access with your institutional account',
    'email': 'Email',
    'emailHint': 'Enter your email',
    'emailRequired': 'Enter your email address',
    'emailInvalid': 'Invalid email address',
    'password': 'Password',
    'passwordRequired': 'Enter your password',
    'passwordTooShort': 'Password must be at least 6 characters long',
    'login': 'Login',
    'loginFailed': 'Could not sign in. Try again.',
    'loginWrongCredentials': 'Incorrect email or password.',
    'loginCaptivePortal':
        'The Wi-Fi network asks you to accept its terms in the browser. Open it, accept them and try again.',
    'loginServerUnavailable':
        'The server is not responding. Try again in a few minutes.',
    'enterEmailPassword': 'Please enter email and password.',
    'forgotPassword': 'Forgot your password?',
    'forgotPasswordMessage':
        'Contact the system administrator to reset your password.',
    'ok': 'Got it',
    'noAccount': "Don't have an account?",
    'contactAdmin': 'Contact your administrator',
    'sessionExpired': 'Session expired. Please log in again.',
    'passwordHint': 'Enter your password',

    // Home
    'home': 'Home',
    'readNfc': 'Read NFC',
    'readNfcSub': 'Scan patient device',
    'registerNfc': 'Register NFC',
    'registerNfcSub': 'Register new patient',
    'syncQueue': 'Sync Queue',
    'allRecordsSynced': 'All records synced',
    'lossOfWristband': 'Loss of device',
    'lossOfWristbandSub': 'The patient lost the device.',
    'brigadeHistory': 'Brigade History',
    'brigadeHistorySub': "View the patients' status.",
    'pendingSync': '{n} record(s) pending sync',

    // Common
    'back': 'Back',
    'next': 'Next',
    'continueBtn': 'Continue',
    'cancel': 'Cancel',
    'save': 'Save',
    'search': 'Search',
    'retry': 'Retry',
    'delete': 'Delete',
    'confirm': 'Confirm',
    'confirmChanges': 'Confirm changes',
    'loading': 'Loading...',
    'error': 'Error',
    'success': 'Success',
    'noData': 'No data',
    'searchError': 'The search could not be completed. Please try again.',

    // Register NFC
    'registerTitle': 'Register NFC',
    'scanNewWristband': 'Bring a new device close',
    'scanNewWristbandSub': 'The system will verify it is not assigned',
    'wristbandReady': 'ready — new',
    'nfcNotAvailable': 'NFC not available. Use manual entry.',
    'manualUidHint': 'Manual device code',
    'validWristbands': 'Valid device: NTAG213/215/216 *',
    'patientData': 'Patient data',
    'registrationComplete': 'Registration complete',
    'patientRegistered': 'Patient registered',
    'dataSavedLocally': 'Saved locally',
    'wristbandWritten': 'Written and sealed',
    'syncPending': 'Pending (1 record)',
    'confirmRegistration': 'Confirm registration',
    'reviewData': 'Review data',
    'addConsultation': 'Add consultation',
    'addVaccine': 'Add vaccine',
    'goHome': 'Go to home',
    'saving': 'Saving...',
    'saveError': 'Error saving',
    'newPatient': 'New patient',
    'consultationSaved': 'Consultation saved successfully',
    'vaccineSaved': 'Vaccine saved successfully',
    'discardWrittenTitle': 'Discard what you wrote?',
    'discardConsultationMsg':
        'What you wrote in this consultation will be lost.',
    'discardVaccineMsg':
        'What you wrote in this vaccination record will be lost.',
    'keepEditing': 'Keep editing',
    'discard': 'Discard',
    'today': 'Today',
    'patientNfcDevice': 'Patient NFC device',
    'patientNfcDeviceSub': 'Tap the NFC device or enter the UID manually.',
    'nfcUidRequired': 'You must scan or enter the NFC device UID.',
    'formMissingPrefix': 'Missing',
    'formFixPrefix': 'Fix',
    'formFieldRequired': 'This field is required.',

    // Patient form
    'identification': 'Identification',
    'documentType': 'Document type',
    'documentNumber': 'Document number',
    'firstNames': 'First name *',
    'secondName': 'Second name',
    'firstLastName': 'First last name *',
    'secondLastName': 'Second last name',
    'gender': 'Gender *',
    'dateOfBirth': 'Date of birth *',
    'nationality': 'Nationality *',
    'origin': 'Origin',
    'cityRegion': 'City / region',
    'stateDepartment': 'State / department',
    'clinicalData': 'Clinical data',
    'bloodType': 'Blood type',
    'weight': 'Weight (Kg)',
    'height': 'Height (cm)',

    // Guardian
    'guardianSection': 'Guardian (under 18)',
    'guardianName': 'Guardian name *',
    'relationship': 'Relationship',
    'guardianPhone': 'Guardian phone *',
    'guardianPin': "Guardian's 4-digit PIN *",

    // Read NFC
    'scanWristband': 'Bring the device close',
    'holdWristband': 'Hold contact for 2 seconds',
    'scanning': 'Searching NFC signal...',
    'scanSuccess': 'Data read successfully!',
    'scanFailed': 'Scan failed',
    'guardianRequired': 'Guardian verification required',
    'guardianRequiredSub':
        "This patient is a minor. Please scan the guardian's device to access the record.",
    'scanGuardianWristband': 'Scan guardian device',
    'continueToRead': 'Continue to Read NFC',
    'readyToScan': 'Ready to scan',
    'emergencyAccessTitle': 'Emergency access',
    'emergencyAccessDialogBody':
        'You are about to view a minor\'s data without the guardian\'s authorisation. This access is logged. Continue?',
    'emergencyAccessSummaryHint':
        'Shows the chip triage data (identification, ID document, allergies, blood type and chronic conditions). It is logged.',

    // Patient detail
    'patient': 'Patient',
    'guardian': 'Guardian',
    'medicalHistory': 'Medical history',
    'medicalStaff': 'Medical staff',
    'consultations': 'Consultations',
    'vaccines': 'Vaccines',
    'allergens': 'Allergens',
    'showVaccines': 'Show vaccines',
    'moreDetails': 'More details',
    'updatePatient': 'Update patient',
    'lastUpdated': 'Last updated',
    'chronicCondition': 'Chronic condition',

    // Edit screens
    'editUpdate': 'Edit / update',
    'patientInfoReadOnly': 'Patient information (read-only)',
    'fieldsProtected':
        'Name, DOB, sex, blood type and document are protected by the backend.',
    'editableInfo': 'Editable information',
    'address': 'Address',
    'street': 'Street',
    'city': 'City',
    'state': 'State / Department',
    'name': 'Name',

    // Edit address sheet
    'editResidence': 'Edit residence',
    'addressZoneSubtitle': 'Patient address and zone',
    'municipality': 'Municipality',
    'department': 'Department',
    'zone': 'Zone',
    'streetHint': 'e.g. 123 Main St',
    'cityHint': 'e.g. Riohacha',
    'stateHint': 'e.g. La Guajira',
    'zoneUrban': 'Urban',
    'zoneRural': 'Rural',

    // Medical history
    'clinicalEvaluation': 'Clinical evaluation',
    'historyCurrentIllness': 'History of current illness',
    'treatmentPlan': 'Treatment plan / observations',
    'backgroundHistory': 'Background history',
    'chronicConditions': 'Chronic conditions',
    'personalHistory': 'Personal history',
    'familyHistory': 'Family history',
    'familyHistoryNotes': 'Family history notes (free text)',
    'addFamilyHistory': 'Add family history',
    'condition': 'Condition',
    'noFamilyHistory': 'No family history entries yet.',
    'physicalExam': 'Physical examination',
    'generalExam': 'General physical examination',
    'systemsExam': 'Systems examination',
    'add': 'Add',

    // Medical staff
    'practitioner': 'Practitioner',
    'healthcareProvider': 'Healthcare provider',
    'providerName': 'Provider name',
    'repsCode': 'REPS Code',
    'encounter': 'Encounter',
    'dateTime': 'Date & time',
    'diagnosisType': 'Diagnosis type',
    'careModality': 'Care modality',
    'dischargeDisposition': 'Discharge disposition',

    // Loss of device
    'searchPatient': 'Search patient',
    'searchRequiredFields': 'All four fields are required to find the patient.',
    'searchFieldsRequired':
        'Document number, DOB, first name, and last name are required.',

    // Sync
    'syncTitle': 'Sync Queue',
    'correctIdentity': 'Correct data',
    'correctIdentityTitle': 'Correct patient data',
    'correctIdentityHelp':
        'This record has not reached the server yet. Once it is sent, this '
        'data can no longer be changed from the app.',
    'correctIdentitySave': 'Save and send',
    'correctIdentitySaved':
        'Data corrected. The patient and guardian devices still hold the '
        'previous data: update them from the profile.',
    'correctIdentityAlreadySent':
        'This record was already sent: its data was not changed.',
    'correctIdentityFailed':
        'The corrected data could not be saved. Try again.',
    'correctIdentityMinorWithoutGuardian':
        'With this date the patient is a minor, and the record has no '
        'guardian.',
    'duplicateIdentityWhatToDo':
        'If the number is misspelled, correct it here. If it is the same '
        'person, search for them and record the care in their profile.',
    'documentNumberInvalid':
        'Invalid document number (5 to 20 characters, no symbols)',
    'pendingCopyUnsent':
        'This patient has unsent changes. This device\'s copy is shown: it may '
        'not include what was recorded on other devices.',
    'pendingCopyRejected':
        'The server did not accept the latest changes to this patient. This '
        'device\'s copy is shown. Review it in "Sync Queue".',
    'pendingCopyOtherUser':
        'Another user has unsent changes to this patient on this device. It '
        'opens read-only until they sign in and sync them.',
    'syncAll': 'Sync All',
    'syncNow': 'Sync Now',
    'review': 'Review',
    'syncedSuccessfully': 'Synced successfully',
    'syncFailedRetry': 'Sync failed — will retry',
    'allSynced': 'All records synced',
    'noRecordsPending': 'No pending records to upload.',
    'deleteRecord': 'Delete record?',
    'deleteRecordConfirm':
        'This will permanently delete the local record. If it hasn\'t been synced, the data will be lost.',
    'pending': 'Pending',
    'deleteRecordReasonLabel': 'Reason for deletion *',
    'deleteRecordReasonHint': 'State why this clinical record is discarded...',
    'deleteRecordReasonRequired':
        'You must provide a reason to discard clinical records.',
    // Brigade
    'brigadeOffline': 'Brigade Mode — Offline',
    'patientsAppearHere': 'Patients will appear here as they are synced',
    'synchronized': 'Synchronized',
    'synchronizing': 'Synchronizing',
    'syncErrorForbidden':
        'You do not have permission to send this change. Ask a doctor or nurse to review or register it.',
    'syncErrorValidation':
        'The server rejected this record due to invalid data. Open it with "Review" to verify it and contact support if the issue persists.',
    'syncNeedsReviewOne': '1 record needs review',
    'syncNeedsReviewMany': '{n} records need review',

    // NFC Save Flow
    'putOnWristband': 'Put on the device',
    'placeWristband': 'Please place the device to load the information.',
    'startWriting': 'Start writing',
    'syncingServer': 'Syncing with server...',
    'pleaseWait': 'Please wait a moment while the information loads.',
    'successRegistration': 'Successful Registration',
    'patientSavedSynced': 'Patient saved locally and synced to cloud',
    'patientSavedOnPhone': 'Patient saved on this phone',
    'syncFailed': 'Sync Failed',
    'writeDevicesAndFinish': 'Write devices and finish',
    'writeDevicesHint':
        'Tap "Write devices and finish" and bring the devices to the phone.',
    'devicesNotWrittenTitle': 'The devices have not been written',
    'devicesNotWrittenBody':
        'The record was saved on this phone, but no device has its data '
        'yet.',
    'writeNow': 'Write now',
    'leaveWithoutWriting': 'Leave without writing',
    'writeLaterFromProfile': 'Write later from the profile',
    'patientDeviceNotWritten': 'Patient device: not written',
    'guardianDeviceNotWritten': 'Guardian device: not written',
    'guardianDeviceNNotWritten': 'Guardian device {n}: not written',
    'writeFailedSessionExpired':
        'Your session expired. Log in again to write it.',
    'writeFailedNoKey': 'No NFC key is available on this phone.',
    'writeFailedInvalidKey':
        'The NFC key is invalid. Contact your administrator.',
    'writeFailedNotCompleted':
        'The write was not completed (it failed or was skipped).',
    'writeFailedNeedsNtag216':
        'Skipped: the data does not fit on an NTAG215; an NTAG216 device is '
        'required.',

    // Vaccine
    'vaccine': 'Vaccine',
    'vaccineName': 'Vaccine name',
    'cvxCode': 'CVX Code',
    'cvxCodeOptional': 'CVX Code (optional)',
    'dose': 'Dose',
    'date': 'Date',
    'administeredBy': 'Administered by',
    'administeredAt': 'Administered at',

    // Allergen categories
    'allergenMedication': 'Medication',
    'allergenFood': 'Food',
    'allergenEnvironment': 'Environmental substance',
    'allergenSkin': 'Skin substance',
    'allergenInsect': 'Insect sting',
    'allergenOther': 'Other',

    // Login v2 / Home v2
    'appSubtitleShort': 'Mobile clinical history for brigades',
    'emailLabel': 'EMAIL',
    'passwordLabel': 'PASSWORD',
    'rememberSession': 'Remember me',
    'sessionEncryptedFooter': 'Encrypted session · Complies Law 1581/2012',
    'goodMorning': 'Good morning',
    'goodAfternoon': 'Good afternoon',
    'goodEvening': 'Good evening',
    'logout': 'Sign out',
    'logoutTitle': 'Sign out',
    'logoutConfirm': 'Are you sure you want to sign out, {name}?',
    'roleDoctor': 'Doctor',
    'roleNurse': 'Nurse',
    'roleOrgAdmin': 'Administrator',
    'roleSuperadmin': 'Superadmin',
    'offline': 'Offline',

    // Home actions v2
    'actionReadNfc': 'Read NFC',
    'actionReadNfcSub': "Scan patient's device",
    'actionNewPatient': 'New patient',
    'actionNewPatientSub': 'First patient registration',
    'actionSearchPatient': 'Search patient',
    'actionSearchPatientSub': 'Lost or damaged device',
    'actionSearchPatientSubAdmin': 'Read-only access',
    'actionPendingSync': 'Pending sync',
    'actionPendingSyncEmpty': 'All records synced',
    'actionPendingSyncCount': '{n} records not sent',

    // Admin v2
    'kpiUsers': 'Users',
    'kpiSyncedOk': 'Sync OK',
    'adminManageUsers': 'Manage users',
    'adminManageUsersSub': 'Doctors and nurses',
    'adminViewPatients': 'View patients',
    'adminViewPatientsSub': 'Read-only',
    'adminBrigadeHistorySub': '{n} synced patients',

    // Read NFC v2
    'readWristbandTitle': 'Read device',
    'scanGuardianTitle': 'Guardian device',
    'scanPatientHeadline': 'Tap to scan the device',
    'scanPatientHint': "Hold the device close to the patient's NFC device",
    'scanGuardianHeadline': "Tap to scan the guardian's device",
    'patientWristbandReady': 'Patient device ready',
    'nfcNotAvailableHint': 'NFC unavailable. Use manual entry below.',
    'manualPatientUidLabel': 'Patient device code',
    'manualPatientUidHint': 'E.g. 04:1A:2C:DE:3F:40:80',
    'manualGuardianUidLabel': 'Guardian device code',
    'manualGuardianUidHint': 'E.g. 04:8E:7F:11:22:33:44',
    'useManualUid': 'Search by code',
    'nfcScanningHint': 'Hold the device close to the back of the reader.',
    'nfcErrorTimeout':
        'No device detected. Hold it against the reader and try again.',
    'nfcErrorDisabled': 'NFC is turned off. Enable it in system settings.',
    'nfcErrorAlreadyPresent': 'Lift the device away and tap it again.',
    'nfcErrorBusy': 'Another NFC operation is already in progress.',
    'nfcErrorGeneric': 'Could not read the device. Please try again.',
    'nfcApiNotFound': 'No patient was found for this device.',
    'nfcApiUnauthorized': 'You are not authorized to view this patient.',
    'nfcApiServerError':
        'The server did not respond. Please try again in a moment.',
    'nfcApiGenericError': 'Could not look up this patient. Please try again.',

    // Search v2
    'searchPatientTitle': 'Search patient',
    'searchSubtitle': 'Strict identification · Law 1581/2012',
    'searchPrivacyNotice':
        'Use this search only when the patient does not have their device. All fields are required.',
    'documentTypeLabel': 'Doc. type',
    'documentNumberLabel': 'Document number',
    'firstNameLabel': 'First name',
    'lastNameLabel': 'Last name',
    'firstOrSecondLastName': 'First or second last name',
    'dobLabel': 'Date of birth',
    'guardianNameOptionalLabel': "Guardian's name (if minor)",
    'guardianHelper': 'Extra verification · partial match allowed',
    'minThreeChars': '3 characters minimum',
    'searchPatientButton': 'Search patient',
    'searchFooterNote':
        'Exactly one record or none will be returned.\nFor privacy, no list is exposed.',
    'searchNoMatch':
        'No patient found with these details. Please check the fields.',

    // Vital signs sheet
    'editMeasurements': 'Edit measurements',
    'weightKg': 'Weight (KG)',
    'heightCm': 'Height (CM)',
    'previous': 'Previous',
    'bloodTypeReadOnly': 'Blood type',
    'muacCm': 'Arm circumference (CM)',
    'muacShort': 'Arm circ.',
    'muacAgeHint': 'Children aged 6 to 59 months',
    'muacRangeError': 'Arm circumference must be between 5 cm and 30 cm',
    'muacNoClassification': 'Not classified: outside 6 to 59 months',
    'muacRiskRed': 'RED',
    'muacRiskYellow': 'YELLOW',
    'muacRiskGreen': 'GREEN',
    'muacMeaningRed': 'High risk of death associated with malnutrition',
    'muacMeaningYellow': 'Risk of death associated with malnutrition',
    'muacMeaningGreen':
        'Negative for risk of death associated with malnutrition',
    'muacActionRed': 'Immediate referral to health services.',
    'muacActionYellow':
        'Confirm nutritional status with weight and height and refer to one '
        'of the modalities of the Malnutrition Care and Prevention Strategy.',
    'muacActionGreen':
        'Confirm nutritional status with weight and height. Refer to the '
        'Malnutrition Care and Prevention Strategy if the inclusion criteria '
        'are met.',

    // Patient profile screen
    'unsyncedChanges': 'Unsynced changes',
    'synced': 'Synced',
    'syncedAt': 'Synced · {time}',
    'syncingBtn': 'Syncing...',
    'syncBtn': 'Sync',
    'savedChangesMsg': 'Changes saved. They will sync automatically.',
    'notAuthorizedConsultations':
        'Not authorized: only doctors can add consultations.',
    'discardSheetTitle': 'Discard what you wrote?',
    'discardSheetMsg': 'What you wrote in this sheet will be lost.',
    'exit': 'Exit',
    'tabSummary': 'Summary',
    'yearsOldSuffix': 'yrs',
    'monthOldSingle': 'mo',
    'monthsOldSuffix': 'mos',
    'noAllergiesRegistered': 'No allergies registered.',
    'addAllergyBtn': 'Add allergy',

    // Add allergy sheet
    'allergyCategoryLabel': 'Category',
    'allergenLabel': 'Allergen',
    'allergenHint': 'e.g. Penicillin, Peanut, Pollen...',
    'reactionOptionalLabel': 'Reaction (optional)',
    'reactionHint': 'e.g. Generalized rash, Lip swelling...',
    'allergiesSheetTitle': 'Allergies',
    'backgroundSheetTitle': 'Background',
    'noChronicConditions': 'No chronic conditions.',

    // Add chronic condition sheet
    'addChronicConditionTitle': 'Add chronic condition',
    'chronicConditionHint': 'e.g. Type 2 diabetes mellitus, Hypertension...',
    'noMedications': 'No medications registered.',
    'medications': 'Medications',
    'personalHistoryTitle': 'Personal history',
    'noFamilyHistoryEntries': 'No family history entries.',
    'reactionLabel': 'Reaction: ',
    'sexMale': 'Male',
    'sexFemale': 'Female',
    'sexIndeterminate': 'Indeterminate',
    'docTypeRC': 'Civil reg.',
    'docTypeTI': 'ID card',
    'docTypeCC': 'National ID',
    'docTypeCE': 'Foreign ID',
    'docTypePA': 'Passport',
    'docTypePE': 'Special permit',
    'docTypePT': 'PPT',
    'docTypeMS': 'Minor w/o ID',
    'docTypeAS': 'Adult w/o ID',
    'docTypeSI': 'No document',
    'provisionalCodeLabel': 'Provisional code',
    'provisionalCodeHint':
        'Write it on the patient\'s card: it finds the patient if their device '
        'is lost.',
    'searchProvisionalCodeHelper':
        'Without a document, type the provisional code (SIN-…).',
    'editGuardianTitle': 'Edit guardian',
    'guardianFullName': 'Full name',
    'guardianFullNameHint': 'e.g. Carmen Vargas Pinto',
    'guardianRelationship': 'Relationship',
    'guardianPhoneLabel': 'Phone',
    'guardianPhoneHint': 'e.g. +1 310 482 9914',
    'guardianPhoneInvalid':
        'Invalid phone number: enter the country code and the number, for example +1 310 482 9914',
    'guardianNfcDevice': 'Guardian NFC device',
    'guardianNfcUidHint': 'NFC device UID',
    'guardianNfcUnavailable': 'NFC not available. Enter UID manually.',
    'guardianNfcError': 'Could not read the device. Please try again.',
    'relParents': 'Parents',
    'relSiblings': 'Siblings',
    'relUncles': 'Uncles',
    'relGrandparents': 'Grandparents',
    'medStatusActive': 'Active',
    'medStatusCompleted': 'Completed',
    'medStatusStopped': 'Stopped',
    'medStatusUnknown': 'Unknown',
    'cie10Label': 'ICD-10: ',
    'consentPending': 'Consent pending',

    // Add medication sheet
    'addMedicationTitle': 'Add medication',
    'addMedicationSubtitle': 'Register the patient\'s current medication',
    'medicationLabel': 'Medication *',
    'medicationHint': 'e.g. Metformin 850mg',
    'statusLabel': 'Status',
    'dosageLabel': 'Dosage',
    'dosageHint': 'e.g. 1 tablet every 12 hours',
    'notesLabel': 'Notes',
    'notesHint': 'Additional observations',

    // Edit chronic / personal sheet
    'editChronicPersonalHint': 'Describe the information in free text...',

    // Allergies tab
    'allergiesHeader': 'ALLERGIES · {n}',
    'reactionHeader': 'REACTION',
    'allergyShortMedication': 'Medication',
    'allergyShortFood': 'Food',
    'allergyShortEnvironment': 'Env. substance',
    'allergyShortSkin': 'Skin substance',
    'allergyShortInsect': 'Insect sting',
    'allergyShortOther': 'Other',

    // Summary tab
    'personalTitle': 'Personal',
    'chronic': 'Chronic',
    'family': 'Family',
    'recordsLabel': 'records',
    'viewAll': 'View all',
    'close': 'Close',
    'moreItems': '+{n} more',

    // Consultations & Detail Detail
    'consultationsTabTitle': 'Consultations',
    'noConsultationsRegistered': 'No consultations registered.',
    'addConsultationButton': 'Add consultation',
    'viewDetailHint': 'View detail',
    'consultationDetailTitle': 'Consultation Detail',
    'careContextSection': 'Care Context',
    'startDateLabel': 'Start date',
    'endDateLabel': 'End date',
    'serviceGroupLabel': 'Service group',
    'environmentLabel': 'Environment',
    'entryRouteLabel': 'Entry route',
    'externalCauseLabel': 'External cause',
    'docLabelShort': 'ID Doc.',
    'diagnosisTitle': 'Diagnoses',
    'dischargeSection': 'Discharge',
    'riskFactorsSection': 'Risk factors',
    'incapacitySection': 'Incapacity',
    'incapacityScope': 'Scope',
    'incapacityDays': 'Days',
    'payerSection': 'Payer',
    'codeLabel': 'Code',
    'dayLun': 'Mon',
    'dayMar': 'Tue',
    'dayMie': 'Wed',
    'dayJue': 'Thu',
    'dayVie': 'Fri',
    'daySab': 'Sat',
    'dayDom': 'Sun',
    'monEne': 'Jan',
    'monFeb': 'Feb',
    'monMarString': 'Mar',
    'monMar': 'Mar',
    'monAbr': 'Apr',
    'monMay': 'May',
    'monJun': 'Jun',
    'monJul': 'Jul',
    'monAgo': 'Aug',
    'monSep': 'Sep',
    'monOct': 'Oct',
    'monNov': 'Nov',
    'monDic': 'Dec',
    'timeAm': 'AM',
    'sourceAiSuggested': 'Suggested by AI',
    'sourceAiFallback': 'AI: no valid code',
    'sourceUnrecorded': 'Origin not recorded',
    'codeSuggestedByAi': 'Code suggested by AI',
    'timePm': 'PM',
    'modIntramural': 'Intramural',
    'modExtramuralMobil': 'Mobile extramural',
    'modDomiciliaria': 'Home care',
    'modJornada': 'Health campaign',
    'modPrehospitalaria': 'Pre-hospital',
    'modTelemedicinaInteractiva': 'Interactive telemedicine',
    'modNoInteractiva': 'Non-interactive',
    'modTelexperticia': 'Tele-expertise',
    'modTelemonitoreo': 'Tele-monitoring',
    'sgConsultaExterna': 'Outpatient care',
    'sgApoyoDiagnostico': 'Diagnostic support',
    'sgInternacion': 'Inpatient care',
    'sgQuirurgico': 'Surgical care',
    'sgAtencionInmediata': 'Immediate care',
    'ceHogar': 'Home',
    'ceComunitario': 'Community',
    'ceEscolar': 'School',
    'ceLaboral': 'Workplace',
    'ceInstitucional': 'Institutional',
    'dtImpresion': 'Diagnostic impression',
    'dtConfirmadoNuevo': 'Confirmed new',
    'dtConfirmadoRepetido': 'Confirmed repeated',
    'ddAltaVoluntaria': 'Voluntary discharge',
    'ddFallecido': 'Deceased patient',
    'ddRemitido': 'Referred',
    'ddAltaMedica': 'Medical discharge',

    // Vaccines tab
    'vaccineSchemeTitle': 'Scheme',
    'vaccineLabelSingle': 'Vaccine',
    'vaccineLabelPlural': 'Vaccines',
    'noVaccinesRegistered': 'No vaccines registered.',
    'addVaccineButton': 'Add vaccine',
    'doseLabel': 'Dose',

    // Admin Manage Users
    'manageUsersTitle': 'Manage users',
    'filterAll': 'All',
    'filterDoctors': 'Doctors',
    'filterNurse': 'Nursing',
    'filterCoord': 'Administrator',
    'noUsersInFilter': 'No users found in this filter.',
    'createUserTitle': 'Create user',
    'userStatusActive': 'Active',
    'userStatusSuspended': 'Suspended',
    'userDetailOrganization': 'Organization',
    'userDetailStatus': 'Status',
    'userFormFullNameLabel': 'Full name *',
    'userFormEmailLabel': 'Email *',
    'userFormPasswordLabel': 'Temporary password *',
    'userFormRoleLabel': 'Role *',
    'userFormRequiredFieldsError': 'Please fill in all required fields.',
    'userFormCreatingStatus': 'Creating...',
    'userFormCreateButton': 'Create user',
    'deletUser': 'Delete user',
    'deleting': 'Deleting ...',
    'permanentlyDelete': 'This action will permanently delete',
    'userFormValidationError':
        'Please check that the fields are properly filled out',

    // Super Admin
    'manageOrgsTitle': 'Organizations',
    'manageOrgsSubtitle': 'Create and manage organizations',
    'brigadeStatsTitle': 'Brigade statistics',
    'brigadeStatsSubtitle': 'View consolidated metrics',
    'statsScreenTitle': 'Global Statistics',
    'statsTotalPatients': 'Total Patients',
    'statsTotalVaccines': 'Vaccines Administered',
    'statsTotalAllergies': 'Detected Allergies',
    'statsMinorsPercentage': 'Minors Percentage',
    'statsMinorsAsOfToday': "minors as of today, not the range's date",
    'statsVaccineDistribution': 'Vaccine Distribution',
    'statsAllergyDistribution': 'Allergy Distribution',
    'statsNationalityDistribution': 'Nationality Distribution',
    'statsScreenTitleOrg': "My Organization's Statistics",
    'statsFilterAll': 'All',
    'statsTotalEncounters': 'Clinical Encounters',
    'statsEmpty': 'No data yet for this period.',
    'statsOfflineHint':
        'Statistics require a connection. Check your network and try again.',
    'statsForbidden': 'Your role does not have access to statistics.',
    'statsRangeAll': 'All time',
    'statsRangeThisMonth': 'This month',
    'statsRangeLast30': 'Last 30 days',
    'statsRangeCustom': 'Custom',
    'manageOrgsScreenTitle': 'Organizations',
    'orgsNoOrganizations': 'No organizations registered.',
    'orgsCreateOrgTitle': 'Create organization',
    'orgsStepBasicData': 'Basic data',
    'orgsStepAdminUser': 'Admin User',
    'orgsStepSummary': 'Summary',
    'orgsFieldNameLabel': 'Organization name *',
    'orgsFieldEmailLabel': 'Official email *',
    'orgsFieldAdminNameLabel': 'Admin name *',
    'orgsFieldAdminEmailLabel': 'Admin email *',
    'orgsFieldAdminPassLabel': 'Provisional password *',
    'orgsSummarySubtitle':
        'Confirm the data before proceeding with the creation.',
    'orgsLabelOrganization': 'Organization',
    'orgsLabelOfficialEmail': 'Official Email',
    'orgsLabelAdministrator': 'Administrator',
    'orgsLabelAdminEmail': 'Admin Email',
    'orgsLabelProvisionalPass': 'Prov. Password',
    'step': 'Step',
    'labelNameAdmin': 'Administrator name',
    'orgDetailTitle': 'Organization Detail',
    'orgDetailId': 'Organization ID',
    'orgDeleteButton': 'Delete Organization',
    'orgDeleteDialogTitle': 'Delete organization?',
    'orgDeleteDialogContent':
        'This action will permanently delete the organization {name} and all its associated data.',
    'statsComparedTo': 'Compared to {from} – {to}',
    'statsGeneratedAt': 'Generated at {time}',
    'statsLessThan': 'fewer than {k}',
    'statsTrendSuppressed': '— not compared: fewer than {k}',
    'statsSmallCellNote':
        'Counts from 1 to {max} are shown as "fewer than {k}" so that no patient can be identified.',
    'statsOthers': 'Others',
    'statsDownloadCsv': 'Download CSV',
    'statsCsvFailed': 'The CSV could not be downloaded. Please try again.',
    'passwordTooShort8': 'Password must be at least 8 characters long',

    'offlineModeBadge': 'Offline mode',
    'loginNetworkRequired':
        'Internet connection is required for initial sign in.',

    'unlockTitle': 'Session locked',
    'unlockSubtitle': 'Enter your password to resume session.',
    'unlockPasswordHint': 'Account password',
    'unlockButton': 'Unlock',
    'unlockIncorrectPassword': 'Incorrect password.',
    'unlockAttemptsRemaining': 'Incorrect password. {n} attempt(s) remaining.',
    'unlockLockedOut': 'Too many failed attempts. Session closed for security.',
    'switchUser': 'Switch user',

    // Access / Session / Home warnings
    'accessRestrictedTitle': 'Restricted Access',
    'accessRestrictedMessage':
        'You do not have sufficient permissions to access this section.',
    'sessionInactiveRelogin': 'Session is not active. Please sign in again.',
    'offlineSearchRequired':
        'No Internet connection. Please connect to a network to perform searches.',
    'unsupportedRoleTitle': 'Unsupported role in this version',
    'unsupportedRoleBody':
        'Please contact an administrator to verify your permissions or update the app.',
    'roleUnknown': 'Unknown',
    'changePassword': 'Change password',
    'logoutPendingWebWarning':
        'Warning: {n} record(s) could not be synced. Signing out will DELETE them from this browser and they cannot be recovered.',
    'logoutPendingMobileWarning':
        'Warning: There are {n} pending record(s) on this device.',
    'syncNoticeOne': '1 notice',
    'syncNoticeMany': '{n} notices',
    'webUnsentChangesWarning':
        'There are {n} unsent change(s): do not close this tab until synced.',
    'patientDeviceNotRead':
        'Patient device has not been read. Go back to step 1.',
    'offlineReadOnlyBanner': 'Offline view · read-only',
    'requiresConnection': 'Requires connection',

    'dictationStartLabel': 'Voice dictation',
    'dictationStopLabel': 'Stop dictation',
    'dictationListeningHint': 'Listening... tap microphone to stop',
    'dictationUnavailableHint':
        'Microphone not available. Check permissions or download the offline voice pack in Settings → System → Languages → Offline speech recognition.',
    'dictationOfflineLanguageHint':
        'For offline dictation, download the Spanish/English voice pack in Settings → System → Languages → Offline speech recognition.',
  };
}
