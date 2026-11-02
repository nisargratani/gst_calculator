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
/// Without `fractionDigits`, each money value is the `double` nearest to the
/// exact result, worked out on the amount and rate as written (their
/// shortest decimal form). Such values are not rounded to minor units, so
/// they can include fractions of a paisa. With `fractionDigits`, they are
/// rounded to that many decimal places and always satisfy
/// `baseAmount + gstAmount == total` in minor units (for example paise).
/// Compare them in minor units, such as `(r.total * 100).round()`, not with
/// `==` on the doubles.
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
  /// When [fractionDigits] is `null` (the default) the result is not rounded
  /// to minor units: each field is the `double` nearest to the exact value,
  /// worked out on the shortest decimal form of [amount] and [gstRate] (what
  /// `toString` prints). For example, `0.1` at 18% gives a total of `0.118`.
  ///
  /// When [fractionDigits] is set, [amount] is first rounded to that many
  /// decimal places, then CGST and SGST (each at half the rate) or IGST are
  /// rounded individually, and the total is their exact sum. Use `2` for
  /// rupees and paise. Rounding is exact and half away from zero, and applies
  /// to the shortest decimal form of [amount], so `1.005` rounds to `1.01`.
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
  /// negative or not finite, or if the total including GST is too large to
  /// be represented as a `double`. Throws a [RangeError] if [fractionDigits]
  /// is outside `0..`[maxFractionDigits]. With [fractionDigits] set, also
  /// throws an [ArgumentError] unless
  /// `|amount| * (1 + gstRate / 100) * 10^fractionDigits <= 2^53 - 1`. The
  /// error names `amount` when the amount alone is over the limit and
  /// `gstRate` when the tax pushes the total over it.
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
        amountMinor: baseMinor,
        baseMinor: baseMinor,
        gstMinor: gstMinor,
        halfMinor: halfMinor,
        totalMinor: baseMinor + gstMinor,
        gstRate: gstRate,
        isInterState: isInterState,
        fractionDigits: fractionDigits,
      );
    }

    // Exact values, with amount = a and gstRate = r as written:
    // tax = a * r / 100 and total = a * (100 + r) / 100.
    final a = _Decimal.parse(amount), r = _Decimal.parse(gstRate);
    final an = a.numerator, ad = a.denominator;
    final rn = r.numerator, rd = r.denominator;
    final taxNumerator = an * rn;
    final taxDenominator = ad * rd * _hundred;

    final total = _nearestDouble(an * (_hundred * rd + rn), taxDenominator);
    if (!total.isFinite) {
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
        igst: _noNegativeZero(_nearestDouble(taxNumerator, taxDenominator)),
        total: _noNegativeZero(total),
      );
    }

    final half = _noNegativeZero(
      _nearestDouble(taxNumerator, taxDenominator * BigInt.two),
    );

    return GstResult(
      baseAmount: _noNegativeZero(amount),
      gstRate: _noNegativeZero(gstRate),
      cgst: half,
      sgst: half,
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
  /// When [fractionDigits] is `null` (the default) the result is not rounded
  /// to minor units: each field is the `double` nearest to the exact value,
  /// worked out on the shortest decimal form of [amount] and [gstRate] (what
  /// `toString` prints). For example, `112` at 12% gives a base amount of
  /// `100.0` and CGST of `6.0`.
  ///
  /// When [fractionDigits] is set, [amount] is first rounded to that many
  /// decimal places, then CGST and SGST (each half of the tax) or IGST are
  /// rounded individually, and the base amount is the total minus the
  /// rounded tax. Use `2` for rupees and paise. Rounding is exact and half
  /// away from zero, and applies to the shortest decimal form of [amount].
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
  /// Throws an [ArgumentError] if [amount] is not finite or if [gstRate] is
  /// negative or not finite. Throws a [RangeError] if [fractionDigits] is
  /// outside `0..`[maxFractionDigits]. With [fractionDigits] set, also throws
  /// an [ArgumentError] unless
  /// `|amount| * (1 + gstRate / 100) * 10^fractionDigits <= 2^53 - 1`, the
  /// same limit as [addGST]. The error names `amount` when the amount alone
  /// is over the limit and `gstRate` otherwise.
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
        amountMinor: totalMinor,
        baseMinor: totalMinor - gstMinor,
        gstMinor: gstMinor,
        halfMinor: halfMinor,
        totalMinor: totalMinor,
        gstRate: gstRate,
        isInterState: isInterState,
        fractionDigits: fractionDigits,
      );
    }

    // Exact values, with amount = a and gstRate = r as written:
    // base = a * 100 / (100 + r) and tax = a * r / (100 + r).
    final a = _Decimal.parse(amount), r = _Decimal.parse(gstRate);
    final an = a.numerator, ad = a.denominator;
    final rn = r.numerator, rd = r.denominator;
    final taxNumerator = an * rn;
    final divisor = ad * (_hundred * rd + rn);
    final baseAmount = _noNegativeZero(
      _nearestDouble(an * _hundred * rd, divisor),
    );

    if (isInterState) {
      return GstResult(
        baseAmount: baseAmount,
        gstRate: _noNegativeZero(gstRate),
        cgst: 0,
        sgst: 0,
        igst: _noNegativeZero(_nearestDouble(taxNumerator, divisor)),
        total: _noNegativeZero(amount),
      );
    }

    final half = _noNegativeZero(
      _nearestDouble(taxNumerator, divisor * BigInt.two),
    );

    return GstResult(
      baseAmount: baseAmount,
      gstRate: _noNegativeZero(gstRate),
      cgst: half,
      sgst: half,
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
      final scale = _scaleFor(fractionDigits);
      if (amount.abs() * scale > _maxSafeInteger) {
        throw _amountTooLarge(amount, fractionDigits);
      }
      // The total can be larger than the amount, so leave room for the tax.
      if (amount.abs() * (1 + gstRate / 100) * scale > _maxSafeInteger) {
        throw _totalTooLarge(gstRate, fractionDigits);
      }
    }
  }

  static ArgumentError _amountTooLarge(double amount, int fractionDigits) =>
      ArgumentError.value(
        amount,
        'amount',
        'Too large to round exactly to $fractionDigits fraction digits',
      );

  static ArgumentError _totalTooLarge(double gstRate, int fractionDigits) =>
      ArgumentError.value(
        gstRate,
        'gstRate',
        'Too large: the total including GST cannot be rounded exactly to '
            '$fractionDigits fraction digits',
      );

  static int _scaleFor(int fractionDigits) {
    var scale = 1;
    for (var i = 0; i < fractionDigits; i++) {
      scale *= 10;
    }
    return scale;
  }

  static double _noNegativeZero(double v) => v == 0 ? 0.0 : v;

  static final BigInt _hundred = BigInt.from(100);

  /// The `double` nearest to the exact fraction [n] / [d] ([d] must be
  /// positive), with ties to even: what IEEE 754 division gives for exact
  /// operands. Returns an infinity when the value is too large for a
  /// `double`, and a zero when it is too small, with the sign of [n].
  ///
  /// Uses only integer arithmetic and exact power-of-two scaling, so the
  /// result is the same on every platform, including the web.
  static double _nearestDouble(BigInt n, BigInt d) {
    if (n.sign == 0) return 0.0;
    final magnitude = n.abs();

    // Both exactly representable: one IEEE division is correctly rounded.
    if (magnitude.bitLength <= 53 && d.bitLength <= 53) {
      return n.toDouble() / d.toDouble();
    }

    // Pick `shift` so that magnitude / d * 2^shift lies in [2^52, 2^53):
    // its integer part is then the 53-bit significand. This first guess
    // puts it in (2^51, 2^53), so it needs at most one correction.
    var shift = 52 - magnitude.bitLength + d.bitLength;
    if (_shiftedQuotient(magnitude, d, shift).bitLength < 53) shift++;
    // Doubles below 2^-1022 are subnormal: their last bit is worth 2^-1074
    // whatever the value, so round there instead.
    if (shift > 1074) shift = 1074;

    final numerator = shift >= 0 ? magnitude << shift : magnitude;
    final denominator = shift >= 0 ? d : d << -shift;
    var q = numerator ~/ denominator;
    // Round to nearest, ties to even.
    final c = ((numerator - q * denominator) << 1).compareTo(denominator);
    if (c > 0 || (c == 0 && q.isOdd)) q += BigInt.one;

    // q (at most 2^53) and the power of two are exact doubles, so their
    // product is exact unless it overflows, which correctly gives infinity.
    // When -shift > 971, q >= 2^52 makes the value at least 2^1024.
    final value = -shift > 971 ? double.infinity : q.toDouble() * _pow2(-shift);
    return n.isNegative ? -value : value;
  }

  /// `floor(n * 2^shift / d)` for non-negative [n] and positive [d].
  static BigInt _shiftedQuotient(BigInt n, BigInt d, int shift) =>
      shift >= 0 ? (n << shift) ~/ d : n ~/ (d << -shift);

  /// 2^[e], exactly, for `-1074 <= e <= 1023`. Every factor and partial
  /// product is a power of two inside that range, so no step rounds.
  static double _pow2(int e) {
    var base = e < 0 ? 0.5 : 2.0;
    var k = e.abs();
    var result = 1.0;
    while (k > 0) {
      if (k.isOdd) result *= base;
      k >>= 1;
      if (k > 0) base *= base;
    }
    return result;
  }

  /// Divides [n] by [d] (which must be positive), rounding half away from
  /// zero.
  static BigInt _divRound(BigInt n, BigInt d) {
    final q = (n.abs() * BigInt.two + d) ~/ (d * BigInt.two);
    return n.isNegative ? -q : q;
  }

  static GstResult _fromMinorUnits({
    required double amount,
    required BigInt amountMinor,
    required BigInt baseMinor,
    required BigInt gstMinor,
    required BigInt halfMinor,
    required BigInt totalMinor,
    required double gstRate,
    required bool isInterState,
    required int fractionDigits,
  }) {
    // The size checks in _checkArguments use doubles, so they can be off by
    // a unit or two right at the limit. Never return an inexact result.
    final maxSafe = BigInt.from(_maxSafeInteger);
    if (amountMinor.abs() > maxSafe) {
      throw _amountTooLarge(amount, fractionDigits);
    }
    if (baseMinor.abs() > maxSafe || totalMinor.abs() > maxSafe) {
      throw _totalTooLarge(gstRate, fractionDigits);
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
    var e = text.indexOf('e');
    if (e < 0) e = text.indexOf('E');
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
