/// Crex Points. 1 CP stands for one rupee; amounts are whole numbers.
library;

const lakh = 100000;
const crore = 10000000;

/// "12.5 Cr", "30 L" or "5000".
String formatCp(int value) {
  String short(int unit) =>
      (value / unit).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  if (value.abs() >= crore) return '${short(crore)} Cr';
  if (value.abs() >= lakh) return '${short(lakh)} L';
  return '$value';
}

/// Reads "2 Cr", "30L", "1,50,000" or "3000000". Null if it is none of these.
int? parseCp(String text) {
  final match = RegExp(
    r'^\s*([0-9][0-9,]*(?:\.[0-9]+)?)\s*(cr|crore|l|lakh)?\s*$',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  final number = double.parse(match.group(1)!.replaceAll(',', ''));
  final unit = match.group(2)?.toLowerCase();
  final scale = unit == null ? 1 : (unit.startsWith('c') ? crore : lakh);
  final value = number * scale;
  // More decimals than the unit can hold is a typing mistake.
  if ((value - value.round()).abs() > 1e-6) return null;
  return value.round();
}
