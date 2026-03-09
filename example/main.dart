import 'package:gst_calculator/gst_calculator.dart';

void main() {
  final addGST = GstCalculator.addGST(
    amount: 1000,
    gstRate: 18,
  );

  print("Base Amount: ${addGST.baseAmount}");
  print("CGST: ${addGST.cgst}");
  print("SGST: ${addGST.sgst}");
  print("Total: ${addGST.total}");

  final removeGST = GstCalculator.removeGST(
    amount: 1180,
    gstRate: 18,
  );

  print("Base Amount: ${removeGST.baseAmount}");
  print("CGST: ${removeGST.cgst}");
  print("SGST: ${removeGST.sgst}");
  print("Total: ${removeGST.total}");
}
