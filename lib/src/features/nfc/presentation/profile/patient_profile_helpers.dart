// lib/src/features/nfc/presentation/profile/patient_profile_helpers.dart

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_strings.dart';
import '../../../../core/storage/local_database.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../design/tokens/app_colors.dart';
import '../../../auth/domain/user_session.dart';
import '../../domain/patient_record.dart';

DateTime? tryParsePatientDate(String dob) {
  try {
    return DateTime.parse(dob);
  } catch (_) {}

  final slashMatch = RegExp(
    r'^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})\s*$',
  ).firstMatch(dob.trim());
  if (slashMatch != null) {
    final day = int.tryParse(slashMatch.group(1)!);
    final month = int.tryParse(slashMatch.group(2)!);
    final year = int.tryParse(slashMatch.group(3)!);
    if (day != null && month != null && year != null) {
      try {
        return DateTime(year, month, day);
      } catch (_) {}
    }
  }

  return null;
}

// ── Connectivity ─────────────────────────────────────────────────────────
bool hasInternetConnection(List<ConnectivityResult> results) {
  return !results.contains(ConnectivityResult.none);
}

// ── Age ──────────────────────────────────────────────────────────────────
int? computeAge(String dob, DateTime now) {
  final DateTime? dobDateTime = tryParsePatientDate(dob);
  if (dobDateTime == null) return null;

  var age = now.year - dobDateTime.year;
  if (now.month < dobDateTime.month ||
      (now.month == dobDateTime.month && now.day < dobDateTime.day)) {
    age--;
  }
  return age >= 0 ? age : null;
}

// ── Initials ─────────────────────────────────────────────────────────────

String computeInitials(String fullName) {
  final parts = fullName.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || (parts.length == 1 && parts.first.isEmpty)) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

// ── Avatar color index ──────────────────────────────────────────────────
const int avatarColorPaletteLength = 8;

int avatarColorIndex(String initials) {
  var hash = 0;
  for (var i = 0; i < initials.length; i++) {
    hash = hash * 31 + initials.codeUnitAt(i);
  }
  return hash.abs() % avatarColorPaletteLength;
}

// ── Label lookups ────────────────────────────────────────────────────────

String sexLabel(AppStrings s, String biologicalSex) {
  switch (biologicalSex) {
    case 'M':
      return s.sexMale;
    case 'F':
      return s.sexFemale;
    default:
      return s.sexIndeterminate;
  }
}

String docTypeLabel(AppStrings s, String documentType) {
  final map = <String, String>{
    'RC': s.docTypeRC,
    'TI': s.docTypeTI,
    'CC': s.docTypeCC,
    'CE': s.docTypeCE,
    'PA': s.docTypePA,
    'PE': s.docTypePE,
    'PT': s.docTypePT,
    'MS': s.docTypeMS,
    'AS': s.docTypeAS,
    'SC': s.isEs ? 'Salvoconducto' : 'Safe-conduct',
    'CN': s.isEs ? 'Cert. Nacido Vivo' : 'Live Birth Cert.',
    'DE': s.isEs ? 'Doc. Extranjero' : 'Foreign ID',
  };
  return map[documentType] ?? (documentType.isNotEmpty ? documentType : '—');
}

String relLabel(AppStrings s, String relationshipCode) {
  return <String, String>{
        '01': s.relParents,
        '02': s.relSiblings,
        '03': s.relUncles,
        '04': s.relGrandparents,
      }[relationshipCode] ??
      relationshipCode;
}

String allergyCategoryLabel(AppStrings s, String categoryCode) {
  final map = <String, String>{
    '01': s.allergyShortMedication,
    '02': s.allergyShortFood,
    '03': s.allergyShortEnvironment,
    '04': s.allergyShortSkin,
    '05': s.allergyShortInsect,
    '06': s.allergyShortOther,
  };
  return map[categoryCode] ??
      (categoryCode.isNotEmpty ? categoryCode : (s.isEs ? 'Otra' : 'Other'));
}

/// Medication status label.
String medStatusLabel(AppStrings s, String statusCode) {
  switch (statusCode) {
    case 'active':
      return s.medStatusActive;
    case 'completed':
      return s.medStatusCompleted;
    case 'stopped':
      return s.medStatusStopped;
    case 'unknown':
      return s.medStatusUnknown;
    default:
      return statusCode;
  }
}

// ── Confirm Exit Dialog ──────────────────────────────────────────────────

Future<bool> confirmProfileExit(
  BuildContext context,
  bool lastSaveFailed,
) async {
  if (!lastSaveFailed) return true;
  final isEs = AppStrings.of(context).isEs;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(isEs ? 'Cambios sin guardar' : 'Unsaved changes'),
      content: Text(
        isEs
            ? 'El último cambio no pudo guardarse en el dispositivo. Si sale ahora se perderá.'
            : 'The last change could not be saved on this device. Leaving now will discard it.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(AppStrings.of(ctx).cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(
            AppStrings.of(ctx).exit,
            style: const TextStyle(color: AppColors.error),
          ),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

// ── Sync ─────────────────────────────────────────────────────────────────
/// Saves [draft] again so its pending copy names the version the draft just
/// took: edited while a sync was in flight, it still names the old one and
/// the server would take it for an old copy.
Future<void> resavePendingDraft(
  LocalDatabase db,
  UserSession? user,
  PatientFullRecord draft,
) async {
  try {
    await db.savePatient(
      draft,
      ownerUserId: user?.id,
      organizationId: user?.organizationId,
    );
  } catch (e, stack) {
    AppLogger.e(
      'No se pudo re-guardar la edición pendiente',
      error: e,
      stackTrace: stack,
    );
  }
}

// ── Reassignment ─────────────────────────────────────────────────────────
/// Asks whether to write, right after a reassignment, the other devices of
/// the patient that still name the old one. "Later" leaves them marked: the
/// profile keeps showing that the NFC backup is out of date.
Future<bool> confirmRewriteOtherDevices(
  BuildContext context, {
  required bool isEs,
}) async {
  final bool? now = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: Text(
        isEs ? 'Actualizar los otros dispositivos' : 'Update the other devices',
      ),
      content: Text(
        isEs
            ? 'Los otros dispositivos de este paciente todavía guardan el '
                  'dispositivo anterior. Grábelos ahora para que funcionen sin '
                  'conexión con el nuevo.'
            : "This patient's other devices still hold the previous device. "
                  'Write them now so they work offline with the new one.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(isEs ? 'Más tarde' : 'Later'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(isEs ? 'Grabar ahora' : 'Write now'),
        ),
      ],
    ),
  );
  return now ?? false;
}

// ── Saved ────────────────────────────────────────────────────────────────
/// Says that a change is safe on this device. After a removal it names what
/// went and offers to undo it.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSavedNotice(
  BuildContext context, {
  String? notice,
  VoidCallback? onUndo,
}) {
  final s = AppStrings.of(context);
  return ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(notice ?? s.savedOnDeviceMsg),
      backgroundColor: onUndo == null ? AppColors.success : null,
      duration: Duration(seconds: onUndo == null ? 2 : 8),
      persist: false,
      action: onUndo == null
          ? null
          : SnackBarAction(label: s.undo, onPressed: onUndo),
    ),
  );
}
