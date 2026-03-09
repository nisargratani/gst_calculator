library gst_calculator;

/// Result model for GST calculation
class GstResult {
  /// Original amount before GST
  final double baseAmount;

  /// GST percentage used
  final double gstRate;

  /// Central GST
  final double cgst;

  /// State GST
  final double sgst;

  /// Integrated GST
  final double igst;

  /// Final total amount
  final double total;

  GstResult({
    required this.baseAmount,
    required this.gstRate,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.total,
  });
}

/// Utility class for GST calculations
class GstCalculator {
  /// Add GST to a base amount (GST Exclusive)
  ///
  /// Example:
  /// ```dart
  /// final result = GstCalculator.addGST(
  ///   amount: 1000,
  ///   gstRate: 18,
  /// );
  /// ```
  static GstResult addGST({
    required double amount,
    required double gstRate,
    bool isInterState = false,
  }) {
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

  /// Remove GST from total amount (GST Inclusive)
  ///
  /// Example:
  /// ```dart
  /// final result = GstCalculator.removeGST(
  ///   amount: 1180,
  ///   gstRate: 18,
  /// );
  /// ```
  static GstResult removeGST({
    required double amount,
    required double gstRate,
    bool isInterState = false,
  }) {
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
}
