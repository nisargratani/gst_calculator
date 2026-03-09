import 'package:gst_calculator/gst_calculator.dart';

void main() {
  final result = GstCalculator.addGST(
    amount: 1000,
    gstRate: 18,
  );

  print("Base Amount: ${result.baseAmount}");
  print("CGST: ${result.cgst}");
  print("SGST: ${result.sgst}");
  print("Total: ${result.total}");
}
