// lib/src/features/nfc/presentation/pending_copy.dart

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/storage/local_database.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/utils/app_logger.dart';
import '../domain/patient_record.dart';

/// Why the profile does not open with the copy that was just read.
enum PendingNotice {
  /// This user's changes have not been sent yet: their copy is shown.
  unsent,

  /// The server refused this user's changes: their copy is shown.
  rejected,

  /// Another user's changes wait on this device: read-only.
  otherUser,
}

class ProfileCopy {
  const ProfileCopy(this.record, {this.readOnly = false, this.notice});

  final PatientFullRecord record;
  final bool readOnly;
  final PendingNotice? notice;
}

/// Tells the user which copy they are looking at. Nothing without a [notice].
void showPendingNotice(BuildContext context, PendingNotice? notice) {
  if (notice == null) return;
  final AppStrings s = AppStrings.of(context);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 8),
      content: Text(switch (notice) {
        PendingNotice.unsent => s.pendingCopyUnsent,
        PendingNotice.rejected => s.pendingCopyRejected,
        PendingNotice.otherUser => s.pendingCopyOtherUser,
      }),
    ),
  );
}

/// How long opening a profile waits for a sync cycle already running.
const Duration _kRunningSyncWait = Duration(seconds: 20);

Future<LocalPatientEntry?> _pending(
  AppScope scope, {
  String? patientId,
  String? deviceUid,
}) async {
  try {
    return await scope.localDatabase.pendingFor(
      patientId: patientId,
      deviceUid: deviceUid,
    );
  } catch (e, stack) {
    // The record just read is still worth showing.
    AppLogger.e('Error buscando pendientes', error: e, stackTrace: stack);
    return null;
  }
}

/// Sends what this user has pending for the patient, so the server's copy read
/// next already includes it. Returns whether it tried.
///
/// Not when the server already refused it (it would refuse it again), nor
/// offline.
Future<bool> sendPendingFirst(
  AppScope scope, {
  String? patientId,
  String? deviceUid,
}) async {
  final String? userId = scope.authRepository.currentUser?.id;
  if (userId == null || !scope.syncEngine.isOnline.value) return false;
  final LocalPatientEntry? row = await _pending(
    scope,
    patientId: patientId,
    deviceUid: deviceUid,
  );
  if (row == null || row.isOfAnotherUser(userId) || row.isRejected) {
    return false;
  }
  try {
    final SyncOneResult result = await scope.syncEngine.syncOne(row.patientId);
    if (result == SyncOneResult.busy) {
      await scope.syncEngine.syncAll().timeout(_kRunningSyncWait);
    }
  } catch (e, stack) {
    AppLogger.e('Error enviando el pendiente', error: e, stackTrace: stack);
  }
  return true;
}

/// The copy the profile must open with, given the one just [read] from the
/// server or from a chip.
///
/// A pending row holds what neither of them has, and saving on top of another
/// copy would lose it. Call it after the access checks: it does not make any.
Future<ProfileCopy> chooseProfileCopy(
  AppScope scope,
  PatientFullRecord read, {
  bool readOnly = false,
}) async {
  final ProfileCopy asRead = ProfileCopy(read, readOnly: readOnly);
  final String? userId = scope.authRepository.currentUser?.id;
  if (userId == null) return asRead;

  final LocalPatientEntry? row = await _pending(
    scope,
    patientId: read.patientId,
    deviceUid: read.deviceUid,
  );
  if (row == null) return asRead;
  final PatientFullRecord? local = row.toPatientRecord();
  // A patient device does not carry the patient's id, only the device's: the
  // row must be about the same person.
  if (read.patientId.isEmpty &&
      (local == null || !_isSamePerson(read.patientInfo, local.patientInfo))) {
    return asRead;
  }

  if (row.isOfAnotherUser(userId)) {
    return ProfileCopy(read, readOnly: true, notice: PendingNotice.otherUser);
  }
  // Only the delivery to FHIR is missing: the server has everything.
  if (local == null || row.isSavedOnServer) return asRead;
  return ProfileCopy(
    local,
    notice: row.isRejected ? PendingNotice.rejected : PendingNotice.unsent,
  );
}

bool _isSamePerson(PatientInfo a, PatientInfo b) {
  final String docA = a.identification.documentNumber.trim();
  final String docB = b.identification.documentNumber.trim();
  if (docA.isNotEmpty && docB.isNotEmpty && docA != docB) return false;
  return a.dob.trim() == b.dob.trim();
}
