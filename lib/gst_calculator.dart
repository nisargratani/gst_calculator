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
/// (for example paise).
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
  /// paise. Rounding is half away from zero.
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
  /// negative or not finite, or if [fractionDigits] is outside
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
      final scale = _scaleFor(fractionDigits);
      final baseMinor = _toMinorUnits(amount, scale);
      final base = baseMinor / scale;
      final int gstMinor;
      final int halfMinor;
      if (isInterState) {
        gstMinor = _toMinorUnits(base * gstRate / 100, scale);
        halfMinor = 0;
      } else {
        halfMinor = _toMinorUnits(base * gstRate / 200, scale);
        gstMinor = halfMinor * 2;
      }
      return _fromMinorUnits(
        baseMinor: baseMinor,
        gstMinor: gstMinor,
        halfMinor: halfMinor,
        totalMinor: baseMinor + gstMinor,
        gstRate: gstRate,
        isInterState: isInterState,
        scale: scale,
      );
    }

    final gstAmount = amount * gstRate / 100;

    if (isInterState) {
      return GstResult(
        baseAmount: amount,
        gstRate: gstRate,
        cgst: 0,
        sgst: 0,
        igst: gstAmount,
        total: amount + gstAmount,
      );
    }

    final half = gstAmount / 2;

    return GstResult(
      baseAmount: amount,
      gstRate: gstRate,
      cgst: half,
      sgst: half,
      igst: 0,
      total: amount + gstAmount,
    );
  }

  /// Extracts GST from a GST-inclusive [amount].
  ///
  /// [gstRate] is a percentage (`18` means 18%). Set [isInterState] to `true`
  /// to report the tax as IGST instead of CGST + SGST. The returned
  /// [GstResult.total] is always [amount].
  ///
  /// When [fractionDigits] is `null` (the default) the result is unrounded.
  /// When it is set, [amount] is first rounded to that many decimal places,
  /// then CGST and SGST (each half of the tax) or IGST are rounded
  /// individually, and the base amount is the total minus the rounded tax.
  /// Use `2` for rupees and paise. Rounding is half away from zero.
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
      final scale = _scaleFor(fractionDigits);
      final totalMinor = _toMinorUnits(amount, scale);
      final total = totalMinor / scale;
      final rawGst = total - total / (1 + gstRate / 100);
      final int gstMinor;
      final int halfMinor;
      if (isInterState) {
        gstMinor = _toMinorUnits(rawGst, scale);
        halfMinor = 0;
      } else {
        halfMinor = _toMinorUnits(rawGst / 2, scale);
        gstMinor = halfMinor * 2;
      }
      return _fromMinorUnits(
        baseMinor: totalMinor - gstMinor,
        gstMinor: gstMinor,
        halfMinor: halfMinor,
        totalMinor: totalMinor,
        gstRate: gstRate,
        isInterState: isInterState,
        scale: scale,
      );
    }

    final baseAmount = amount / (1 + gstRate / 100);
    final gstAmount = amount - baseAmount;

    if (isInterState) {
      return GstResult(
        baseAmount: baseAmount,
        gstRate: gstRate,
        cgst: 0,
        sgst: 0,
        igst: gstAmount,
        total: amount,
      );
    }

    final half = gstAmount / 2;

    return GstResult(
      baseAmount: baseAmount,
      gstRate: gstRate,
      cgst: half,
      sgst: half,
      igst: 0,
      total: amount,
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

  /// Rounds [value] to the nearest multiple of `1 / scale`, half away from
  /// zero, returned as an integer count of minor units.
  static int _toMinorUnits(double value, int scale) {
    // Trimming to 15 significant digits removes binary noise such as
    // 1.005 * 100 == 100.49999999999999 before rounding.
    return double.parse((value * scale).toStringAsPrecision(15)).round();
  }

  static GstResult _fromMinorUnits({
    required int baseMinor,
    required int gstMinor,
    required int halfMinor,
    required int totalMinor,
    required double gstRate,
    required bool isInterState,
    required int scale,
  }) {
    return GstResult(
      baseAmount: baseMinor / scale,
      gstRate: gstRate,
      cgst: isInterState ? 0 : halfMinor / scale,
      sgst: isInterState ? 0 : halfMinor / scale,
      igst: isInterState ? gstMinor / scale : 0,
      total: totalMinor / scale,
    );
  }
}
