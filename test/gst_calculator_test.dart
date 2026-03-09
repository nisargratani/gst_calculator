import 'package:flutter_test/flutter_test.dart';
import 'package:gst_calculator/gst_calculator.dart';

void main() {
  group('GstCalculator Tests', () {
    test('Add GST (Intra-state CGST + SGST)', () {
      final result = GstCalculator.addGST(
        amount: 1000,
        gstRate: 18,
        isInterState: false,
      );

      expect(result.baseAmount, 1000);
      expect(result.cgst, 90);
      expect(result.sgst, 90);
      expect(result.igst, 0);
      expect(result.total, 1180);
    });

    test('Add GST (Inter-state IGST)', () {
      final result = GstCalculator.addGST(
        amount: 1000,
        gstRate: 18,
        isInterState: true,
      );

      expect(result.baseAmount, 1000);
      expect(result.cgst, 0);
      expect(result.sgst, 0);
      expect(result.igst, 180);
      expect(result.total, 1180);
    });

    test('Remove GST (Intra-state)', () {
      final result = GstCalculator.removeGST(
        amount: 1180,
        gstRate: 18,
        isInterState: false,
      );

      expect(result.total, 1180);
      expect(result.baseAmount, closeTo(1000, 0.01));
      expect(result.cgst, closeTo(90, 0.01));
      expect(result.sgst, closeTo(90, 0.01));
      expect(result.igst, 0);
    });

    test('Remove GST (Inter-state)', () {
      final result = GstCalculator.removeGST(
        amount: 1180,
        gstRate: 18,
        isInterState: true,
      );

      expect(result.total, 1180);
      expect(result.baseAmount, closeTo(1000, 0.01));
      expect(result.cgst, 0);
      expect(result.sgst, 0);
      expect(result.igst, closeTo(180, 0.01));
    });
  });
}
