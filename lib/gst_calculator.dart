/// Indian GST (Goods and Services Tax) calculations.
///
/// Use [GstCalculator.addGST] when you have a GST-exclusive (base) amount and
/// [GstCalculator.removeGST] when you have a GST-inclusive (total) amount.
/// Both return a [GstResult] with the tax split into CGST + SGST
/// (intra-state supply) or IGST (inter-state supply).
library gst_calculator;

/// Result of a GST calculation.
///
/// For an intra-state supply the tax is split equally between [cgst] and
/// [sgst] and [igst] is `0`. For an inter-state supply the whole tax is
/// [igst] and [cgst] / [sgst] are `0`.
///
/// Money values are unrounded unless the calculation was made with
/// `fractionDigits`, in which case they are rounded to that many decimal
/// places and always satisfy `baseAmount + gstAmount == total` in minor units
/// (for example paise). Compare them in minor units, such as
/// `(r.total * 100).round()`, not with `==` on the doubles.
class GstResult {
  /// Amount before GST (the taxable value).
  final double baseAmount;

  /// GST rate as a percentage, for example `18` for 18%.
  final double gstRate;

  /// Central GST. Half of the tax for intra-state supplies, otherwise `0`.
  final double cgst;

  /// State (or Union Territory) GST. Half of the tax for intra-state
  /// supplies, otherwise `0`.
  final double sgst;

  /// Integrated GST. The whole tax for inter-state supplies, otherwise `0`.
  final double igst;

  /// Amount including GST.
  final double total;

  /// Creates a result from already-calculated values.
  ///
  /// Normally you get a [GstResult] from [GstCalculator] rather than
  /// constructing one yourself; no consistency checks are made here.
  const GstResult({
    required this.baseAmount,
    required this.gstRate,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.total,
  });

  /// Total tax charged: `cgst + sgst + igst`.
  double get gstAmount => cgst + sgst + igst;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GstResult &&
          other.baseAmount == baseAmount &&
          other.gstRate == gstRate &&
          other.cgst == cgst &&
          other.sgst == sgst &&
          other.igst == igst &&
          other.total == total;

  @override
  int get hashCode => Object.hash(baseAmount, gstRate, cgst, sgst, igst, total);

  @override
  String toString() => 'GstResult(baseAmount: $baseAmount, gstRate: $gstRate, '
      'cgst: $cgst, sgst: $sgst, igst: $igst, total: $total)';
}

/// GST calculations for GST-exclusive and GST-inclusive amounts.
///
/// All methods are static, pure and synchronous, so they are safe to call
/// from any isolate, widget `build` method or concurrent code.
class GstCalculator {
  /// The largest value accepted for `fractionDigits`.
  static const int maxFractionDigits = 6;

  // Largest integer every platform (including the web) represents exactly.
  static const double _maxSafeInteger = 9007199254740991;

  /// Adds GST to a GST-exclusive [amount].
  ///
  /// [gstRate] is a percentage (`18` means 18%). Set [isInterState] to `true`
  /// to charge IGST instead of CGST + SGST.
  ///
  /// When [fractionDigits] is `null` (the default) the result is unrounded.
  /// When it is set, [amount] is first rounded to that many decimal places,
  /// then CGST and SGST (each at half the rate) or IGST are rounded
  /// individually, and the total is their exact sum. Use `2` for rupees and
  /// paise. Rounding is exact and half away from zero, and applies to the
  /// shortest decimal form of [amount] (what `toString` prints), so `1.005`
  /// rounds to `1.01`.
  ///
  /// ```dart
  /// final result = GstCalculator.addGST(amount: 1000, gstRate: 18);
  /// print(result.cgst);  // 90.0
  /// print(result.total); // 1180.0
  /// ```
  ///
  /// Negative amounts (for example credit notes) are allowed and produce
  /// negative tax values.
  ///
  /// Throws an [ArgumentError] if [amount] is not finite, if [gstRate] is
  /// negative or not finite, if the total including GST is too large to be
  /// represented as a `double`, or if [fractionDigits] is outside
  /// `0..`[maxFractionDigits] or too large for [amount] to be rounded
  /// exactly.
  static GstResult addGST({
    required double amount,
    required double gstRate,
    bool isInterState = false,
    int? fractionDigits,
  }) {
    _checkArguments(amount, gstRate, fractionDigits);

    if (fractionDigits != null) {
      final baseMinor = _Decimal.parse(amount).toMinorUnits(fractionDigits);
      final rate = _Decimal.parse(gstRate);
      final BigInt gstMinor;
      final BigInt halfMinor;
      if (isInterState) {
        gstMinor = _divRound(
            baseMinor * rate.numerator, BigInt.from(100) * rate.denominator);
        halfMinor = BigInt.zero;
      } else {
        halfMinor = _divRound(
            baseMinor * rate.numerator, BigInt.from(200) * rate.denominator);
        gstMinor = halfMinor * BigInt.two;
      }
      return _fromMinorUnits(
        amount: amount,
        baseMinor: baseMinor,
        gstMinor: gstMinor,
        halfMinor: halfMinor,
        totalMinor: baseMinor + gstMinor,
        gstRate: gstRate,
        isInterState: isInterState,
        fractionDigits: fractionDigits,
      );
    }

    var gstAmount = amount * gstRate / 100;
    if (!gstAmount.isFinite) {
      // Only the intermediate amount * gstRate overflowed.
      gstAmount = amount * (gstRate / 100);
    }
    final total = amount + gstAmount;
    if (!gstAmount.isFinite || !total.isFinite) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Too large: the total including GST is not a finite double',
      );
    }

    if (isInterState) {
      return GstResult(
        baseAmount: _noNegativeZero(amount),
        gstRate: _noNegativeZero(gstRate),
        cgst: 0,
        sgst: 0,
        igst: _noNegativeZero(gstAmount),
        total: _noNegativeZero(total),
      );
    }

    final half = gstAmount / 2;

    return GstResult(
      baseAmount: _noNegativeZero(amount),
      gstRate: _noNegativeZero(gstRate),
      cgst: _noNegativeZero(half),
      sgst: _noNegativeZero(half),
      igst: 0,
      total: _noNegativeZero(total),
    );
  }

  /// Extracts GST from a GST-inclusive [amount].
  ///
  /// [gstRate] is a percentage (`18` means 18%). Set [isInterState] to `true`
  /// to report the tax as IGST instead of CGST + SGST. The returned
  /// [GstResult.total] is [amount], rounded to [fractionDigits] when that is
  /// set.
  ///
  /// When [fractionDigits] is `null` (the default) the result is unrounded.
  /// When it is set, [amount] is first rounded to that many decimal places,
  /// then CGST and SGST (each half of the tax) or IGST are rounded
  /// individually, and the base amount is the total minus the rounded tax.
  /// Use `2` for rupees and paise. Rounding is exact and half away from zero,
  /// and applies to the shortest decimal form of [amount] (what `toString`
  /// prints).
  ///
  /// ```dart
  /// final result = GstCalculator.removeGST(amount: 1180, gstRate: 18);
  /// print(result.baseAmount); // 1000.0
  /// print(result.cgst);       // 90.0
  /// ```
  ///
  /// Negative amounts (for example credit notes) are allowed and produce
  /// negative tax values.
  ///
  /// Throws an [ArgumentError] if [amount] is not finite, if [gstRate] is
  /// negative or not finite, or if [fractionDigits] is outside
  /// `0..`[maxFractionDigits] or too large for [amount] to be rounded
  /// exactly.
  static GstResult removeGST({
    required double amount,
    required double gstRate,
    bool isInterState = false,
    int? fractionDigits,
  }) {
    _checkArguments(amount, gstRate, fractionDigits);

    if (fractionDigits != null) {
      final totalMinor = _Decimal.parse(amount).toMinorUnits(fractionDigits);
      final rate = _Decimal.parse(gstRate);
      // tax = total * r / (100 + r), with r = numerator / denominator.
      final divisor = BigInt.from(100) * rate.denominator + rate.numerator;
      final BigInt gstMinor;
      final BigInt halfMinor;
      if (isInterState) {
        gstMinor = _divRound(totalMinor * rate.numerator, divisor);
        halfMinor = BigInt.zero;
      } else {
        halfMinor =
            _divRound(totalMinor * rate.numerator, divisor * BigInt.two);
        gstMinor = halfMinor * BigInt.two;
      }
      return _fromMinorUnits(
        amount: amount,
        baseMinor: totalMinor - gstMinor,
        gstMinor: gstMinor,
        halfMinor: halfMinor,
        totalMinor: totalMinor,
        gstRate: gstRate,
        isInterState: isInterState,
        fractionDigits: fractionDigits,
      );
    }

    final baseAmount = amount / (1 + gstRate / 100);
    final gstAmount = amount - baseAmount;

    if (isInterState) {
      return GstResult(
        baseAmount: _noNegativeZero(baseAmount),
        gstRate: _noNegativeZero(gstRate),
        cgst: 0,
        sgst: 0,
        igst: _noNegativeZero(gstAmount),
        total: _noNegativeZero(amount),
      );
    }

    final half = gstAmount / 2;

    return GstResult(
      baseAmount: _noNegativeZero(baseAmount),
      gstRate: _noNegativeZero(gstRate),
      cgst: _noNegativeZero(half),
      sgst: _noNegativeZero(half),
      igst: 0,
      total: _noNegativeZero(amount),
    );
  }

  static void _checkArguments(
    double amount,
    double gstRate,
    int? fractionDigits,
  ) {
    if (!amount.isFinite) {
      throw ArgumentError.value(amount, 'amount', 'Must be a finite number');
    }
    if (!gstRate.isFinite || gstRate < 0) {
      throw ArgumentError.value(
        gstRate,
        'gstRate',
        'Must be a finite, non-negative percentage',
      );
    }
    if (fractionDigits != null) {
      if (fractionDigits < 0 || fractionDigits > maxFractionDigits) {
        throw RangeError.range(
          fractionDigits,
          0,
          maxFractionDigits,
          'fractionDigits',
        );
      }
      // The total can be larger than the amount, so leave room for the tax.
      final magnitude = amount.abs() * (1 + gstRate / 100);
      if (magnitude * _scaleFor(fractionDigits) > _maxSafeInteger) {
        throw ArgumentError.value(
          amount,
          'amount',
          'Too large to round exactly to $fractionDigits fraction digits',
        );
      }
    }
  }

  static int _scaleFor(int fractionDigits) {
    var scale = 1;
    for (var i = 0; i < fractionDigits; i++) {
      scale *= 10;
    }
    return scale;
  }

  static double _noNegativeZero(double v) => v == 0 ? 0.0 : v;

  /// Divides [n] by [d] (which must be positive), rounding half away from
  /// zero.
  static BigInt _divRound(BigInt n, BigInt d) {
    final q = (n.abs() * BigInt.two + d) ~/ (d * BigInt.two);
    return n.isNegative ? -q : q;
  }

  static GstResult _fromMinorUnits({
    required double amount,
    required BigInt baseMinor,
    required BigInt gstMinor,
    required BigInt halfMinor,
    required BigInt totalMinor,
    required double gstRate,
    required bool isInterState,
    required int fractionDigits,
  }) {
    // The size check in _checkArguments uses doubles, so it can be off by a
    // unit or two right at the limit. Never return an inexact result.
    final maxSafe = BigInt.from(_maxSafeInteger);
    for (final v in [baseMinor, totalMinor]) {
      if (v.abs() > maxSafe) {
        throw ArgumentError.value(
          amount,
          'amount',
          'Too large to round exactly to $fractionDigits fraction digits',
        );
      }
    }
    final scale = _scaleFor(fractionDigits);
    double money(BigInt minor) => _noNegativeZero(minor.toInt() / scale);
    return GstResult(
      baseAmount: money(baseMinor),
      gstRate: _noNegativeZero(gstRate),
      cgst: isInterState ? 0 : money(halfMinor),
      sgst: isInterState ? 0 : money(halfMinor),
      igst: isInterState ? money(gstMinor) : 0,
      total: money(totalMinor),
    );
  }
}

/// A finite double as the exact decimal `digits * 10^exponent` of its
/// shortest representation (what `toString` prints, so `1.005` is
/// `1005 * 10^-3`, not the binary value just below it).
class _Decimal {
  final BigInt digits;
  final int exponent;

  const _Decimal(this.digits, this.exponent);

  factory _Decimal.parse(double value) {
    // Handles "-12.5", "1000" (web), "1e-7", "1.2e+21" and "-0.0".
    var text = value.toString();
    var exponent = 0;
    final e = text.indexOf(RegExp('[eE]'));
    if (e >= 0) {
      exponent = int.parse(text.substring(e + 1));
      text = text.substring(0, e);
    }
    final point = text.indexOf('.');
    if (point >= 0) {
      exponent -= text.length - point - 1;
      text = text.substring(0, point) + text.substring(point + 1);
    }
    return _Decimal(BigInt.parse(text), exponent);
  }

  /// The value as an exact fraction `numerator / denominator`.
  BigInt get numerator =>
      exponent >= 0 ? digits * BigInt.from(10).pow(exponent) : digits;

  /// See [numerator]. Always positive.
  BigInt get denominator =>
      exponent >= 0 ? BigInt.one : BigInt.from(10).pow(-exponent);

  /// The value rounded half away from zero to [fractionDigits] decimal
  /// places, as an integer count of minor units.
  BigInt toMinorUnits(int fractionDigits) {
    final shift = exponent + fractionDigits;
    if (shift >= 0) return digits * BigInt.from(10).pow(shift);
    return GstCalculator._divRound(digits, BigInt.from(10).pow(-shift));
  }
}
