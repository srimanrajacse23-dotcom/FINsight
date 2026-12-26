enum Currency {
  inr;

  String get code => name.toUpperCase();
}

/// The only supported currency is INR. Bound all results for Dart web and JSON.
extension type MonetaryAmount._(int minor) {
  factory MonetaryAmount(int minor) {
    if (minor < -9007199254740991 || minor > 9007199254740991) {
      throw RangeError('Unsafe minor units');
    }
    return MonetaryAmount._(minor);
  }
  Currency get currency => Currency.inr;
  MonetaryAmount operator +(MonetaryAmount other) =>
      MonetaryAmount(minor + other.minor);
  MonetaryAmount operator -(MonetaryAmount other) =>
      MonetaryAmount(minor - other.minor);
  MonetaryAmount abs() => MonetaryAmount(minor.abs());
}

MonetaryAmount? parseAmount(String input) {
  final match = RegExp(r'^(\d{1,10})(?:\.(\d{1,2}))?$')
      .firstMatch(input.trim());
  if (match == null) return null;
  final value =
      int.parse(match[1]!) * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
  return value > 0 ? MonetaryAmount(value) : null;
}

String formatRupees(MonetaryAmount amount) {
  final digits = amount.minor.abs().toString().padLeft(3, '0');
  final split = digits.length - 2;
  var whole = digits.substring(0, split);
  for (var i = whole.length - 3; i > 0; i -= 2) {
    whole = '${whole.substring(0, i)},${whole.substring(i)}';
  }
  return '${amount.minor < 0 ? '-' : ''}₹$whole.${digits.substring(split)}';
}
