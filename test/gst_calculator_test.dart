import 'package:gst_calculator/gst_calculator.dart';
import 'package:test/test.dart';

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

  group('edge cases', () {
    test('zero rate charges no tax', () {
      final added = GstCalculator.addGST(amount: 500, gstRate: 0);
      expect(added.gstAmount, 0);
      expect(added.total, 500);

      final removed = GstCalculator.removeGST(amount: 500, gstRate: 0);
      expect(removed.baseAmount, 500);
      expect(removed.gstAmount, 0);
    });

    test('zero amount charges no tax', () {
      expect(GstCalculator.addGST(amount: 0, gstRate: 18).total, 0);
      expect(GstCalculator.removeGST(amount: 0, gstRate: 18).baseAmount, 0);
    });

    test('negative amounts mirror positive ones (credit notes)', () {
      final positive = GstCalculator.addGST(amount: 250, gstRate: 12);
      final negative = GstCalculator.addGST(amount: -250, gstRate: 12);
      expect(negative.cgst, -positive.cgst);
      expect(negative.total, -positive.total);

      final rounded = GstCalculator.removeGST(
        amount: -100,
        gstRate: 28,
        fractionDigits: 2,
      );
      expect(rounded.cgst, -10.94);
      expect(rounded.baseAmount, -78.12);
    });

    test('addGST and removeGST are inverses', () {
      for (final rate in [0.25, 3.0, 5.0, 12.0, 18.0, 28.0, 40.0]) {
        final added = GstCalculator.addGST(amount: 1234.56, gstRate: rate);
        final removed = GstCalculator.removeGST(
          amount: added.total,
          gstRate: rate,
        );
        expect(removed.baseAmount, closeTo(1234.56, 1e-9), reason: '$rate%');
        expect(removed.gstAmount, closeTo(added.gstAmount, 1e-9));
      }
    });

    test('rates above 100% are accepted', () {
      final result = GstCalculator.addGST(amount: 100, gstRate: 150);
      expect(result.total, 250);
    });
  });

  group('invalid input', () {
    final invalidAmounts = [double.nan, double.infinity, -double.infinity];
    final invalidRates = [-1.0, -100.0, double.nan, double.infinity];

    for (final amount in invalidAmounts) {
      test('amount $amount throws', () {
        expect(
          () => GstCalculator.addGST(amount: amount, gstRate: 18),
          throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'amount')),
        );
        expect(
          () => GstCalculator.removeGST(amount: amount, gstRate: 18),
          throwsArgumentError,
        );
      });
    }

    for (final rate in invalidRates) {
      test('rate $rate throws', () {
        expect(
          () => GstCalculator.addGST(amount: 100, gstRate: rate),
          throwsA(
              isA<ArgumentError>().having((e) => e.name, 'name', 'gstRate')),
        );
        // Regression: -100 used to divide by zero and return Infinity.
        expect(
          () => GstCalculator.removeGST(amount: 100, gstRate: rate),
          throwsArgumentError,
        );
      });
    }

    test('fractionDigits outside 0..maxFractionDigits throws', () {
      expect(
        () => GstCalculator.addGST(amount: 1, gstRate: 18, fractionDigits: -1),
        throwsRangeError,
      );
      expect(
        () => GstCalculator.removeGST(
          amount: 1,
          gstRate: 18,
          fractionDigits: GstCalculator.maxFractionDigits + 1,
        ),
        throwsRangeError,
      );
    });

    test('amounts too large to round exactly throw', () {
      expect(
        () =>
            GstCalculator.addGST(amount: 1e14, gstRate: 18, fractionDigits: 2),
        throwsArgumentError,
      );
      // Unrounded calculations have no such limit.
      expect(GstCalculator.addGST(amount: 1e14, gstRate: 18).total, 1.18e14);
    });
  });

  group('fractionDigits rounding', () {
    test('removes floating point noise', () {
      final unrounded = GstCalculator.addGST(amount: 0.1, gstRate: 18);
      expect(unrounded.total, isNot(0.118));

      final result = GstCalculator.addGST(
        amount: 0.1,
        gstRate: 18,
        fractionDigits: 3,
      );
      expect(result.cgst, 0.009);
      expect(result.total, 0.118);
    });

    test('rounds CGST and SGST individually so they are always equal', () {
      // 99.99 * 2.5% = 2.49975 each.
      final result = GstCalculator.addGST(
        amount: 99.99,
        gstRate: 5,
        fractionDigits: 2,
      );
      expect(result.cgst, 2.50);
      expect(result.sgst, 2.50);
      expect(result.gstAmount, 5.00);
      expect(result.total, 104.99);
    });

    test('inclusive amounts keep the total and derive the base', () {
      // Exact values: base 78.125, CGST/SGST 10.9375 each.
      final result = GstCalculator.removeGST(
        amount: 100,
        gstRate: 28,
        fractionDigits: 2,
      );
      expect(result.total, 100);
      expect(result.cgst, 10.94);
      expect(result.sgst, 10.94);
      expect(result.baseAmount, 78.12);
    });

    test('inter-state rounds IGST once', () {
      final result = GstCalculator.removeGST(
        amount: 100,
        gstRate: 28,
        isInterState: true,
        fractionDigits: 2,
      );
      expect(result.igst, 21.88);
      expect(result.baseAmount, 78.12);
      expect(result.cgst, 0);
      expect(result.sgst, 0);
    });

    test('rounds half away from zero despite binary representation', () {
      // 1.005 * 100 is 100.49999999999999 in binary floating point.
      final result = GstCalculator.addGST(
        amount: 1.005,
        gstRate: 0,
        fractionDigits: 2,
      );
      expect(result.baseAmount, 1.01);
    });

    test('tax is computed on the rounded base amount', () {
      final result = GstCalculator.addGST(
        amount: 999.996,
        gstRate: 18,
        fractionDigits: 2,
      );
      expect(result.baseAmount, 1000);
      expect(result.cgst, 90);
      expect(result.total, 1180);
    });

    test('fractionDigits: 0 rounds to whole rupees', () {
      final result = GstCalculator.addGST(
        amount: 999,
        gstRate: 18,
        fractionDigits: 0,
      );
      expect(result.cgst, 90); // 89.91
      expect(result.total, 1179);
    });

    test('base + GST always equals total in minor units', () {
      const rates = [0.1, 0.25, 1.5, 3, 5, 7.5, 12, 18, 28, 40];
      for (var paise = 1; paise <= 20000; paise += 7) {
        final amount = paise / 100;
        for (final rate in rates) {
          for (final inter in [false, true]) {
            for (final r in [
              GstCalculator.addGST(
                  amount: amount,
                  gstRate: rate.toDouble(),
                  isInterState: inter,
                  fractionDigits: 2),
              GstCalculator.removeGST(
                  amount: amount,
                  gstRate: rate.toDouble(),
                  isInterState: inter,
                  fractionDigits: 2),
            ]) {
              int minor(double v) => (v * 100).round();
              expect(
                minor(r.baseAmount) + minor(r.gstAmount),
                minor(r.total),
                reason: '$r',
              );
              expect(r.cgst, r.sgst);
            }
          }
        }
      }
    });

    test('unrounded results are unchanged when fractionDigits is null', () {
      final result = GstCalculator.addGST(amount: 99.99, gstRate: 5);
      expect(result.cgst, 99.99 * 5 / 100 / 2);
    });
  });

  group('GstResult', () {
    test('gstAmount sums all components', () {
      expect(GstCalculator.addGST(amount: 1000, gstRate: 18).gstAmount, 180);
      expect(
        GstCalculator.addGST(amount: 1000, gstRate: 18, isInterState: true)
            .gstAmount,
        180,
      );
    });

    test('has value equality and a readable toString', () {
      final a = GstCalculator.addGST(amount: 1000, gstRate: 18);
      final b = GstCalculator.addGST(amount: 1000, gstRate: 18);
      final c = GstCalculator.addGST(amount: 1000, gstRate: 5);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
      expect(
        a.toString(),
        // Interpolated so the expectation matches each platform's double
        // formatting (the web prints 1000.0 as "1000").
        'GstResult(baseAmount: ${1000.0}, gstRate: ${18.0}, cgst: ${90.0}, '
        'sgst: ${90.0}, igst: ${0.0}, total: ${1180.0})',
      );
    });

    test('can be constructed as a const', () {
      const result = GstResult(
        baseAmount: 100,
        gstRate: 18,
        cgst: 9,
        sgst: 9,
        igst: 0,
        total: 118,
      );
      expect(result.gstAmount, 18);
    });
  });
}
