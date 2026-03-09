library gst_calculator;

/// Result model for GST calculation
class GstResult {
  final double baseAmount;
  final double gstRate;
  final double cgst;
  final double sgst;
  final double igst;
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

class GstCalculator {
  /// Calculate GST exclusive (Add GST)
  static GstResult addGST({
    required double amount,
    required double gstRate,
    bool isInterState = false,
  }) {
    double gstAmount = amount * gstRate / 100;

    if (isInterState) {
      return GstResult(
        baseAmount: amount,
        gstRate: gstRate,
        cgst: 0,
        sgst: 0,
        igst: gstAmount,
        total: amount + gstAmount,
      );
    } else {
      double halfGST = gstAmount / 2;

      return GstResult(
        baseAmount: amount,
        gstRate: gstRate,
        cgst: halfGST,
        sgst: halfGST,
        igst: 0,
        total: amount + gstAmount,
      );
    }
  }

  /// Calculate GST inclusive (Remove GST)
  static GstResult removeGST({
    required double amount,
    required double gstRate,
    bool isInterState = false,
  }) {
    double baseAmount = amount / (1 + gstRate / 100);
    double gstAmount = amount - baseAmount;

    if (isInterState) {
      return GstResult(
        baseAmount: baseAmount,
        gstRate: gstRate,
        cgst: 0,
        sgst: 0,
        igst: gstAmount,
        total: amount,
      );
    } else {
      double halfGST = gstAmount / 2;

      return GstResult(
        baseAmount: baseAmount,
        gstRate: gstRate,
        cgst: halfGST,
        sgst: halfGST,
        igst: 0,
        total: amount,
      );
    }
  }
}
