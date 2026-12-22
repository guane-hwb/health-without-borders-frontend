// lib/src/features/nfc/presentation/profile/sheets/edit_vital_signs_helpers.dart

/// A measure in full: at least [minDecimals], and as many more as it has.
/// Rounding it here would save the rounded value back (7.85 kg became 7.8).
String measureText(double value, {int minDecimals = 0}) {
  final String fixed = value.toStringAsFixed(minDecimals);
  return double.parse(fixed) == value ? fixed : value.toString();
}

String weightInitText(double? weight) =>
    weight != null ? measureText(weight, minDecimals: 1) : '';

String heightInitText(double? height) =>
    height != null ? measureText(height) : '';

double? parseWeight(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

double? parseHeight(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

bool isWeightInRange(double weight) => weight > 0.2 && weight <= 350.0;

bool isHeightInRange(double height) => height > 20.0 && height <= 250.0;

bool showPreviousWeight(double? previousWeight) => previousWeight != null;

bool showPreviousHeight(double? previousHeight) => previousHeight != null;

String previousWeightText(String previousLabel, double previousWeight) =>
    '$previousLabel: ${measureText(previousWeight, minDecimals: 1)} kg';

String previousHeightText(String previousLabel, double previousHeight) =>
    '$previousLabel: ${measureText(previousHeight)} cm';

String weightErrorMessage({required bool isEs}) => isEs
    ? 'El peso debe estar entre 0.2 kg y 350 kg'
    : 'Weight must be between 0.2 kg and 350 kg';

String heightErrorMessage({required bool isEs}) => isEs
    ? 'La altura debe estar entre 20 cm y 250 cm'
    : 'Height must be between 20 cm and 250 cm';

String muacInitText(double? muac) =>
    muac != null ? measureText(muac, minDecimals: 1) : '';

bool showPreviousMuac(double? previousMuac) => previousMuac != null;

String previousMuacText(String previousLabel, double previousMuac) =>
    '$previousLabel: ${measureText(previousMuac, minDecimals: 1)} cm';
