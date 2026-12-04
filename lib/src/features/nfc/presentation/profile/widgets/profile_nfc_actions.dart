// lib/src/features/nfc/presentation/profile/widgets/profile_nfc_actions.dart

import 'package:flutter/material.dart';

import '../../../../../core/di/app_scope.dart';
import '../../../../../core/i18n/app_strings.dart';
import '../../../../../core/nfc/nfc_guardian_payload.dart';
import '../../../../../core/nfc/nfc_keyring.dart';
import '../../../../../core/nfc/nfc_payload_codec.dart';
import '../../../../../core/nfc/nfc_payload_service.dart';
import '../../../../../core/nfc/nfc_triage_payload.dart';
import '../../../../../core/nfc/nfc_write_metric.dart';
import '../../../../../core/nfc/partial_card_notice.dart';
import '../../../../../core/utils/app_logger.dart';
import '../../../../../design/tokens/app_colors.dart';
import '../../../domain/patient_record.dart';
import '../../nfc_guided_write.dart';
import 'reassign_device_dialog.dart';

/// Builds the [NfcPayloadService] that talks to the chip.
///
/// Production leaves it null and gets the real NFC radio; tests pass a fake so
/// the guided flows can be driven end to end without hardware.
typedef NfcPayloadServiceBuilder =
    NfcPayloadService Function(NfcPayloadCodec codec);

/// Ejecuta el flujo guiado de actualización de chips NFC (paciente y cuidadores).
Future<bool> executeUpdateNfcChips({
  required BuildContext context,
  required PatientFullRecord record,
  required NfcKeyring keyring,
  required bool patientChipDirty,
  required bool guardianChipDirty,
  NfcPayloadServiceBuilder? serviceBuilder,
}) async {
  final isEs = AppStrings.of(context).isEs;
  final messenger = ScaffoldMessenger.of(context);
  // Sizes of each write, for the next sync to report. Absent in widget tests
  // that mount no AppScope.
  final NfcWriteObserver? onWritten = AppScope.maybeOf(
    context,
  )?.localDatabase.recordNfcWriteMetric;

  final NfcPayloadCodec codec;
  try {
    codec = NfcPayloadCodec.fromKeyring(keyring: keyring);
  } catch (e, stack) {
    // A keyring with no usable key must not take down the screen: report it
    // and let the caller unwind normally.
    AppLogger.e('Anillo de llaves NFC inválido', error: e, stackTrace: stack);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          isEs
              ? 'La clave NFC no es válida. Contacte al administrador.'
              : 'The NFC key is invalid. Contact your administrator.',
        ),
        backgroundColor: AppColors.error,
      ),
    );
    return false;
  }

  NfcPayloadService makeService() =>
      serviceBuilder?.call(codec) ??
      NfcPayloadService(codec: codec, onWritten: onWritten);

  if (patientChipDirty) {
    final ok = await showNfcGuidedWrite(
      context,
      title: isEs ? 'Dispositivo del paciente' : 'Patient device',
      instruction: isEs
          ? 'Acerque el dispositivo del paciente al teléfono'
          : 'Bring the patient device to the phone',
      write: () => makeService().writeTriagePayload(
        NfcTriagePayload.buildPatientPayload(record: record),
        expectedUid: record.deviceUid,
      ),
    );
    if (!ok) return false;
  }

  if (!context.mounted) return false;

  if (guardianChipDirty) {
    final guardian1Uid = (record.guardianInfo.deviceUid ?? '').trim();
    final guardian2Uid = (record.guardian2Info?.deviceUid ?? '').trim();
    final hasTwoGuardians = guardian1Uid.isNotEmpty && guardian2Uid.isNotEmpty;

    Future<bool> writeGuardianCard({
      required String expectedUid,
      required String title,
      required String instruction,
    }) async {
      GuardianPayloadFit? fit;
      final written = await showNfcGuidedWrite(
        context,
        title: title,
        instruction: instruction,
        write: () async {
          final result = await makeService().writeGuardianRecord(
            buildFit: guardianFitBuilder(record: record, codec: codec),
            expectedUid: expectedUid,
            patientId: record.patientId,
          );
          fit = result.fit;
        },
      );
      if (written && (fit?.isPartial ?? false)) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(partialCardNoticeMessage(fit!, isEs)),
            duration: const Duration(seconds: 6),
          ),
        );
      }
      return written;
    }

    var allWritten = true;

    if (guardian1Uid.isNotEmpty) {
      final ok = await writeGuardianCard(
        expectedUid: guardian1Uid,
        title: hasTwoGuardians
            ? (isEs ? 'Dispositivo del cuidador 1' : 'Guardian device 1')
            : (isEs ? 'Dispositivo del cuidador' : 'Guardian device'),
        instruction: hasTwoGuardians
            ? (isEs
                  ? 'Acerque el dispositivo del cuidador 1 al teléfono'
                  : 'Bring guardian device 1 to the phone')
            : (isEs
                  ? 'Acerque el dispositivo del cuidador al teléfono'
                  : 'Bring the guardian device to the phone'),
      );
      allWritten = allWritten && ok;
    }

    if (guardian2Uid.isNotEmpty) {
      if (!context.mounted) return false;
      final ok = await writeGuardianCard(
        expectedUid: guardian2Uid,
        title: isEs ? 'Dispositivo del cuidador 2' : 'Guardian device 2',
        instruction: isEs
            ? 'Acerque el dispositivo del cuidador 2 al teléfono'
            : 'Bring guardian device 2 to the phone',
      );
      allWritten = allWritten && ok;
    }

    return allWritten;
  }

  return true;
}

/// UIDs a reassignment took out of use: each device of [before] whose slot
/// in [after] holds another one. The server retires them on the next sync.
List<String> devicesReplacedByReassign({
  required PatientFullRecord before,
  required PatientFullRecord after,
}) {
  final List<(String?, String?)> slots = <(String?, String?)>[
    (before.deviceUid, after.deviceUid),
    (before.guardianInfo.deviceUid, after.guardianInfo.deviceUid),
    (before.guardian2Info?.deviceUid, after.guardian2Info?.deviceUid),
  ];
  return <String>[
    for (final (String? old, String? now) in slots)
      if ((old ?? '').trim().isNotEmpty && old!.trim() != (now ?? '').trim())
        old.trim(),
  ];
}

/// Ejecuta el proceso de reasignación de un dispositivo individual.
/// Which other devices of the patient still describe the old binding after
/// the reassignments in [done], in the order they were written.
///
/// The patient device's triage lists the guardian devices (`gUid`/`g2Uid`),
/// which is what lets a guardian device open a minor's record offline. Each
/// guardian device's copy names the patient device and both guardian devices.
/// A device written before a later change to one of those, or not written at
/// all, still names the old one.
({bool patient, bool guardian}) devicesStaleAfterReassign({
  required List<ReassignTarget> done,
  required bool hasGuardianDevice,
  required bool hasTwoGuardianDevices,
}) {
  final int lastGuardianChange = done.lastIndexWhere(
    (ReassignTarget t) => t != ReassignTarget.patient,
  );
  final int lastPatientWrite = done.lastIndexOf(ReassignTarget.patient);
  final bool guardianChanged = lastGuardianChange >= 0;
  return (
    patient: guardianChanged && lastPatientWrite < lastGuardianChange,
    guardian:
        hasGuardianDevice &&
        (lastPatientWrite >= 0 || (guardianChanged && hasTwoGuardianDevices)),
  );
}

Future<PatientFullRecord?> executeReassignOne({
  required BuildContext context,
  required ReassignTarget target,
  required PatientFullRecord record,
  required NfcPayloadCodec codec,
  required bool isEs,
  required void Function(String message, {bool error}) showSnack,
  NfcPayloadServiceBuilder? serviceBuilder,
}) async {
  final NfcWriteObserver? onWritten = AppScope.maybeOf(
    context,
  )?.localDatabase.recordNfcWriteMetric;
  NfcPayloadService makeService() =>
      serviceBuilder?.call(codec) ??
      NfcPayloadService(codec: codec, onWritten: onWritten);

  final hasTwo = (record.guardian2Info?.deviceUid ?? '').trim().isNotEmpty;
  String title;
  switch (target) {
    case ReassignTarget.patient:
      title = isEs ? 'dispositivo del paciente' : 'Patient device';
      break;
    case ReassignTarget.guardian1:
      title = hasTwo
          ? (isEs ? 'Dispositivo del cuidador 1' : 'Guardian device 1')
          : (isEs ? 'Dispositivo del cuidador' : 'Guardian device');
      break;
    case ReassignTarget.guardian2:
      title = isEs ? 'Dispositivo del cuidador 2' : 'Guardian device 2';
      break;
  }

  String? newUid;
  HwbChipKind? kind;
  final readOk = await showNfcGuidedRead(
    context,
    title: title,
    instruction: isEs
        ? 'Acerque el dispositivo NUEVO (en blanco) para verificarlo'
        : 'Bring the NEW (blank) device close to verify it',
    read: () async {
      final result = await makeService().readHwbChip();
      newUid = result.uid;
      kind = result.kind;
    },
  );
  if (!readOk || newUid == null || newUid!.trim().isEmpty) return null;

  if (kind == HwbChipKind.unreadable) {
    showSnack(
      deviceInUseMessage(isEs: isEs, patientDevice: false, unreadable: true),
      error: true,
    );
    return null;
  }
  if (kind != HwbChipKind.none) {
    showSnack(
      isEs
          ? 'Ese dispositivo ya está en uso. Use uno en blanco.'
          : 'That device is already in use. Use a blank one.',
      error: true,
    );
    return null;
  }

  final normalizedNew = newUid!.trim();
  final existingUids = <String>{
    record.deviceUid.trim(),
    (record.guardianInfo.deviceUid ?? '').trim(),
    (record.guardian2Info?.deviceUid ?? '').trim(),
  }..removeWhere((e) => e.isEmpty);

  if (existingUids.contains(normalizedNew)) {
    showSnack(
      isEs
          ? 'Ese dispositivo ya pertenece a este paciente.'
          : 'That device already belongs to this patient.',
      error: true,
    );
    return null;
  }

  PatientFullRecord updated;
  switch (target) {
    case ReassignTarget.patient:
      updated = record.copyWith(deviceUid: normalizedNew);
      break;
    case ReassignTarget.guardian1:
      updated = record.copyWith(
        guardianInfo: record.guardianInfo.copyWith(deviceUid: normalizedNew),
      );
      break;
    case ReassignTarget.guardian2:
      final g2 = record.guardian2Info;
      updated = g2 == null
          ? record
          : record.copyWith(
              guardian2Info: g2.copyWith(deviceUid: normalizedNew),
            );
      break;
  }

  if (!context.mounted) return null;

  final writeOk = await showNfcGuidedWrite(
    context,
    title: title,
    instruction: isEs
        ? 'Acerque el MISMO dispositivo nuevo para grabarlo'
        : 'Bring the SAME new device close to write it',
    write: () async {
      final service = makeService();
      if (target == ReassignTarget.patient) {
        await service.writeTriagePayload(
          NfcTriagePayload.buildPatientPayload(record: updated),
          expectedUid: normalizedNew,
          newDevice: true,
        );
      } else {
        await service.writeGuardianRecord(
          buildFit: guardianFitBuilder(record: updated, codec: codec),
          expectedUid: normalizedNew,
          patientId: updated.patientId,
          newDevice: true,
        );
      }
    },
  );

  return writeOk ? updated : null;
}
