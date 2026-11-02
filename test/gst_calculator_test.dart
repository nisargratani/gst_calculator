import 'dart:math';

import 'package:gst_calculator/gst_calculator.dart';
import 'package:test/test.dart';

/// [units] * 10^-[scale], parsed from its exact decimal digits.
double decimal(int units, int scale) {
  final digits = units.abs().toString().padLeft(scale + 1, '0');
  final point = digits.length - scale;
  return double.parse('${units < 0 ? '-' : ''}${digits.substring(0, point)}'
      '.${digits.substring(point)}');
}

/// The shortest decimal form of [v] as an exact fraction [numerator,
/// denominator], parsed independently of the package.
List<BigInt> fraction(double v) {
  final m = RegExp(r'^(-?)(\d+)(?:\.(\d+))?(?:e([+-]?\d+))?$')
      .firstMatch(v.toString())!;
  final fractionDigits = m[3] ?? '';
  final exponent = int.parse(m[4] ?? '0') - fractionDigits.length;
  final digits = BigInt.parse('${m[1]}${m[2]}$fractionDigits');
  return exponent >= 0
      ? [digits * BigInt.from(10).pow(exponent), BigInt.one]
      : [digits, BigInt.from(10).pow(-exponent)];
}

/// The double nearest to [n] / [d] (with [d] positive), found a different
/// way from the package: 40 significant decimal digits plus a sticky digit
/// for any remainder, then [double.parse].
double nearestByDecimal(BigInt n, BigInt d) {
  if (n == BigInt.zero) return 0.0;
  final m = n.abs();
  final k = 40 - (m.toString().length - d.toString().length);
  final scaled = k >= 0 ? m * BigInt.from(10).pow(k) : m;
  final divisor = k >= 0 ? d : d * BigInt.from(10).pow(-k);
  final q = scaled ~/ divisor;
  final sticky = scaled.remainder(divisor) == BigInt.zero ? '' : '1';
  final v = double.parse('$q${sticky}e${-(k + sticky.length)}');
  return n.isNegative ? -v : v;
}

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

    test('addGST stays finite when only the intermediate product overflows',
        () {
      // 1e307 * 18 overflows a double, but the tax 1.8e306 does not.
      final intra = GstCalculator.addGST(amount: 1e307, gstRate: 18);
      expect(intra.cgst, closeTo(9e305, 1e291));
      expect(intra.total, closeTo(1.18e307, 1e293));

      final inter = GstCalculator.addGST(
        amount: -1e307,
        gstRate: 18,
        isInterState: true,
      );
      expect(inter.igst, closeTo(-1.8e306, 1e292));
      expect(inter.total, closeTo(-1.18e307, 1e293));

      // 1e300 * 1e10 overflows; the tax 1e308 does not.
      final hugeRate = GstCalculator.addGST(amount: 1e300, gstRate: 1e10);
      expect(hugeRate.total, closeTo(1.00000001e308, 1e294));
    });

    test('no result field is ever negative zero', () {
      // A nil-rated line on a credit note used to show CGST "-0.00".
      final nilRated = GstCalculator.addGST(amount: -100, gstRate: 0);
      expect(nilRated.cgst.isNegative, isFalse);
      expect(nilRated.sgst.isNegative, isFalse);
      expect(nilRated.cgst.toStringAsFixed(2), '0.00');

      final nilInter = GstCalculator.addGST(
        amount: -100,
        gstRate: 0,
        isInterState: true,
      );
      expect(nilInter.igst.isNegative, isFalse);
      expect(
        GstCalculator.removeGST(amount: -100, gstRate: 0, isInterState: true)
            .igst
            .isNegative,
        isFalse,
      );

      for (final r in [
        GstCalculator.addGST(amount: 100, gstRate: -0.0),
        GstCalculator.addGST(amount: -0.0, gstRate: 18),
        GstCalculator.addGST(amount: -0.0, gstRate: 18, isInterState: true),
        GstCalculator.removeGST(amount: -0.0, gstRate: 18),
        GstCalculator.removeGST(amount: -0.0, gstRate: -0.0),
        GstCalculator.addGST(amount: -0.0, gstRate: -0.0, fractionDigits: 2),
        GstCalculator.removeGST(
            amount: -0.001, gstRate: 18, fractionDigits: 2), // rounds to 0
      ]) {
        for (final v in [
          r.baseAmount,
          r.gstRate,
          r.cgst,
          r.sgst,
          r.igst,
          r.total,
        ]) {
          expect(v.isNegative, isFalse, reason: '$r');
        }
      }

      // Unrounded taxes too small for a double underflow to 0.0, not -0.0.
      for (final r in [
        GstCalculator.addGST(amount: -5e-324, gstRate: 18),
        GstCalculator.addGST(amount: -5e-324, gstRate: 18, isInterState: true),
        GstCalculator.removeGST(amount: -5e-324, gstRate: 18),
        GstCalculator.removeGST(amount: -5e-324, gstRate: 1e-300),
      ]) {
        expect(r.baseAmount, lessThan(0), reason: '$r');
        for (final v in [r.cgst, r.sgst, r.igst]) {
          expect(v, 0);
          expect(v.isNegative, isFalse, reason: '$r');
        }
      }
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
        throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'amount')),
      );
      expect(
        () => GstCalculator.addGST(amount: 1e14, gstRate: 0, fractionDigits: 2),
        throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'amount')),
      );
      expect(
        () => GstCalculator.removeGST(
            amount: 1e14, gstRate: 18, fractionDigits: 2),
        throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'amount')),
      );
      // Unrounded calculations have no such limit.
      expect(GstCalculator.addGST(amount: 1e14, gstRate: 18).total, 1.18e14);
    });

    test('addGST throws when the total cannot be represented', () {
      expect(
        () => GstCalculator.addGST(amount: double.maxFinite, gstRate: 100),
        throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'amount')),
      );
      expect(
        () => GstCalculator.addGST(
          amount: -double.maxFinite,
          gstRate: 100,
          isInterState: true,
        ),
        throwsArgumentError,
      );
      // Still throws when only the total, not the tax, overflows.
      for (final amount in [1.6e308, -1.6e308]) {
        expect(
          () => GstCalculator.addGST(amount: amount, gstRate: 18),
          throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'amount')),
        );
      }
      // removeGST never grows the amount, so it has no such limit.
      final removed = GstCalculator.removeGST(amount: 1.7e308, gstRate: 18);
      expect(removed.total, 1.7e308);
      expect(removed.baseAmount, closeTo(1.7e308 / 1.18, 1e294));
    });

    test('GST-02: a rate that makes the total too large is blamed', () {
      Matcher blames(String name) => throwsA(isA<ArgumentError>()
          .having((e) => e.name, 'name', name)
          .having((e) => e.message, 'message', contains('total including')));
      expect(
        () => GstCalculator.addGST(amount: 1, gstRate: 1e20, fractionDigits: 2),
        blames('gstRate'),
      );
      expect(
        () => GstCalculator.removeGST(
            amount: 1, gstRate: 1e20, fractionDigits: 2),
        blames('gstRate'),
      );
      // ₹8 × 10¹³ fits in paise, but not once 18% is added.
      expect(
        () =>
            GstCalculator.addGST(amount: 8e13, gstRate: 18, fractionDigits: 2),
        blames('gstRate'),
      );
      expect(
        () => GstCalculator.addGST(
            amount: -1, gstRate: 1e20, isInterState: true, fractionDigits: 0),
        throwsA(isA<ArgumentError>()
            .having((e) => e.name, 'name', 'gstRate')
            .having((e) => e.invalidValue, 'invalidValue', 1e20)),
      );
      // At the limit itself: (2^53 - 1) / 118 is about 7.63e13.
      expect(
        GstCalculator.addGST(amount: 7.6e13, gstRate: 18, fractionDigits: 2)
            .total,
        8.968e13,
      );
    });
  });

  group('fractionDigits rounding', () {
    test('rounds fractions of a minor unit', () {
      // Unrounded CGST is 0.009, less than a paisa.
      expect(GstCalculator.addGST(amount: 0.1, gstRate: 18).cgst, 0.009);

      final paise = GstCalculator.addGST(
        amount: 0.1,
        gstRate: 18,
        fractionDigits: 2,
      );
      expect(paise.cgst, 0.01);
      expect(paise.total, 0.12);

      final thousandths = GstCalculator.addGST(
        amount: 0.1,
        gstRate: 18,
        fractionDigits: 3,
      );
      expect(thousandths.cgst, 0.009);
      expect(thousandths.total, 0.118);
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

    test('removeGST rounds exact half-unit ties away from zero', () {
      // [amount, rate, exact CGST = SGST, expected CGST, expected base]
      const cases = [
        [12.39, 18.0, 0.945, 0.95, 10.49],
        [10.01, 0.1, 0.005, 0.01, 9.99],
        [2.31, 5.0, 0.055, 0.06, 2.19],
        [3.09, 3.0, 0.045, 0.05, 2.99],
        [2.03, 1.5, 0.015, 0.02, 1.99],
        [4.01, 0.25, 0.005, 0.01, 3.99],
        [271.89, 6.0, 7.695, 7.70, 256.49],
        [0.59, 18.0, 0.045, 0.05, 0.49],
        [1.77, 18.0, 0.135, 0.14, 1.49],
      ];
      for (final c in cases) {
        final r = GstCalculator.removeGST(
          amount: c[0],
          gstRate: c[1],
          fractionDigits: 2,
        );
        expect(r.cgst, c[3], reason: '${c[0]} @ ${c[1]}%');
        expect(r.sgst, c[3]);
        expect(r.baseAmount, c[4], reason: '${c[0]} @ ${c[1]}%');
        expect(r.total, c[0]);

        final negative = GstCalculator.removeGST(
          amount: -c[0],
          gstRate: c[1],
          fractionDigits: 2,
        );
        expect(negative.cgst, -c[3]);
        expect(negative.baseAmount, -c[4]);
      }

      // Tax 51 exactly, so each half is 25.5.
      final whole = GstCalculator.removeGST(
        amount: 3451,
        gstRate: 1.5,
        fractionDigits: 0,
      );
      expect(whole.cgst, 26);
      expect(whole.baseAmount, 3399);
    });

    test('removeGST matches the exact answer for every total up to ₹2,000', () {
      // Rates as exact fractions rn / rd.
      const rates = [
        [1, 10], [1, 4], [3, 2], [3, 1], [5, 1], [6, 1], //
        [12, 1], [18, 1], [28, 1], [40, 1],
      ];
      // Exact integer division rounded half away from zero, for d > 0.
      int divRound(int n, int d) => (n * 2 + d) ~/ (2 * d);
      for (final rate in rates) {
        final rn = rate[0], rd = rate[1];
        final d = 100 * rd + rn;
        for (var totalMinor = 1; totalMinor <= 200000; totalMinor++) {
          final amount = totalMinor / 100;
          final intra = GstCalculator.removeGST(
            amount: amount,
            gstRate: rn / rd,
            fractionDigits: 2,
          );
          final inter = GstCalculator.removeGST(
            amount: amount,
            gstRate: rn / rd,
            isInterState: true,
            fractionDigits: 2,
          );
          final half = divRound(totalMinor * rn, 2 * d);
          final igst = divRound(totalMinor * rn, d);
          if ((intra.cgst * 100).round() != half ||
              (inter.igst * 100).round() != igst) {
            fail('$amount @ ${rn / rd}%: expected CGST $half, IGST $igst '
                'paise; got $intra / $inter');
          }
        }
      }
    });

    test('large amounts inside the accepted range are exact', () {
      expect(
        GstCalculator.addGST(
          amount: 12345678901234.56,
          gstRate: 0,
          fractionDigits: 2,
        ).total,
        12345678901234.56,
      );
      expect(
        GstCalculator.removeGST(
          amount: 12345678901234.56,
          gstRate: 18,
          fractionDigits: 2,
        ).total,
        12345678901234.56,
      );
      expect(
        GstCalculator.addGST(
          amount: 1234567890.123456,
          gstRate: 0,
          fractionDigits: 6,
        ).baseAmount,
        1234567890.123456,
      );

      // Exact IGST 171660578531.0248.
      final igst = GstCalculator.addGST(
        amount: 613073494753.66,
        gstRate: 28,
        isInterState: true,
        fractionDigits: 2,
      );
      expect(igst.igst, 171660578531.02);
      expect(igst.total, 784734073284.68);

      // Exact IGST 17166057.85310248 (about ₹6 crore of base).
      expect(
        GstCalculator.addGST(
          amount: 61307349.475366,
          gstRate: 28,
          isInterState: true,
          fractionDigits: 6,
        ).igst,
        17166057.853102,
      );
    });

    test('the input amount is rounded as its shortest decimal form', () {
      // The double just below 1.005 is no longer pushed up to 1.01.
      expect(
        GstCalculator.addGST(
          amount: 1.0049999999999997,
          gstRate: 0,
          fractionDigits: 2,
        ).baseAmount,
        1.00,
      );
      // Large and small exponents.
      expect(
        GstCalculator.addGST(amount: 1e-7, gstRate: 18, fractionDigits: 6)
            .total,
        0,
      );
      expect(
        GstCalculator.addGST(amount: 5e-7, gstRate: 0, fractionDigits: 6).total,
        0.000001,
      );
      expect(
        GstCalculator.addGST(amount: 1e13, gstRate: 5, fractionDigits: 2).cgst,
        2.5e11,
      );
    });

    test('removeGST total is the amount rounded to fractionDigits', () {
      final result = GstCalculator.removeGST(
        amount: 100.005,
        gstRate: 18,
        fractionDigits: 2,
      );
      expect(result.total, 100.01);
    });

    test('compare rounded results in minor units, not with == on doubles', () {
      // Base 58548.76 + IGST 58.55 is not == 58607.31 as doubles.
      final r = GstCalculator.removeGST(
        amount: 58607.31,
        gstRate: 0.1,
        isInterState: true,
        fractionDigits: 2,
      );
      expect(r.baseAmount, 58548.76);
      expect(r.igst, 58.55);
      expect(
        (r.baseAmount * 100).round() + (r.gstAmount * 100).round(),
        (r.total * 100).round(),
      );
    });

    test('results are not rounded to minor units when fractionDigits is null',
        () {
      final result = GstCalculator.addGST(amount: 99.99, gstRate: 5);
      expect(result.cgst, 2.49975);
    });
  });

  group('unrounded results are the nearest double (GST-01)', () {
    test('reported examples are exact', () {
      final removed = GstCalculator.removeGST(amount: 112, gstRate: 12);
      expect(removed.baseAmount, 100.0); // 0.0.3: 99.99999999999999
      expect(removed.cgst, 6.0); // 0.0.3: 6.000000000000007
      expect(removed.sgst, 6.0);
      expect(removed.gstAmount, 12.0);
      expect(
        GstCalculator.removeGST(amount: 36.09, gstRate: 0.25).baseAmount,
        36.0, // 0.0.3: 36.00000000000001
      );
      expect(
        GstCalculator.addGST(amount: 0.1, gstRate: 18).total,
        0.118, // 0.0.3: 0.11800000000000001
      );
      expect(
        GstCalculator.addGST(amount: 0.07, gstRate: 0.25, isInterState: true)
            .igst,
        0.000175, // 0.0.3: 0.00017500000000000003
      );
    });

    test('removeGST of round totals gives round results', () {
      final intra = GstCalculator.removeGST(amount: 1180, gstRate: 18);
      expect(intra.baseAmount, 1000.0);
      expect(intra.cgst, 90.0);
      expect(intra.sgst, 90.0);

      final inter = GstCalculator.removeGST(
        amount: 1180,
        gstRate: 18,
        isInterState: true,
      );
      expect(inter.baseAmount, 1000.0);
      expect(inter.igst, 180.0);

      expect(GstCalculator.removeGST(amount: -112, gstRate: 12).cgst, -6.0);
    });

    test('addGST tax for every paisa up to ₹2,000 is the nearest double', () {
      for (final bp in const [25, 300, 500, 1800, 4000]) {
        for (var p = 1; p <= 200000; p++) {
          final igst = GstCalculator.addGST(
            amount: p / 100,
            gstRate: bp / 100,
            isInterState: true,
          ).igst;
          // Exact tax: p paise * bp basis points = p * bp / 10^6 rupees.
          final expected = decimal(p * bp, 6);
          if (igst != expected) {
            fail('addGST(${p / 100}, ${bp / 100}%): IGST $igst, '
                'expected $expected');
          }
        }
      }
    });

    test('removeGST is exact whenever the exact answer is a short decimal', () {
      var checked = 0;
      for (final bp in const [25, 300, 500, 1200, 1800, 2800, 4000]) {
        for (var p = 1; p <= 200000; p++) {
          // base = (p / 100) * 100 / (100 + bp / 100) rupees, in millionths.
          final scaled = p * 100000000;
          if (scaled % (10000 + bp) != 0) continue;
          final baseMicros = scaled ~/ (10000 + bp);
          final r = GstCalculator.removeGST(amount: p / 100, gstRate: bp / 100);
          final expectedBase = decimal(baseMicros, 6);
          // Half the tax, in ten-millionths of a rupee.
          final expectedHalf = decimal((p * 10000 - baseMicros) * 5, 7);
          checked++;
          if (r.baseAmount != expectedBase || r.cgst != expectedHalf) {
            fail('removeGST(${p / 100}, ${bp / 100}%): $r, expected base '
                '$expectedBase, CGST $expectedHalf');
          }
        }
      }
      expect(checked, greaterThan(10000));
    });

    test('matches an independent exact calculation for awkward inputs', () {
      final random = Random(42);
      double randomDecimal(int maxDigits, int minExponent, int maxExponent) {
        final digits = StringBuffer('${1 + random.nextInt(9)}');
        for (var i = random.nextInt(maxDigits); i > 0; i--) {
          digits.write(random.nextInt(10));
        }
        final exponent =
            minExponent + random.nextInt(maxExponent - minExponent + 1);
        return double.parse('${digits}e$exponent');
      }

      final hundred = BigInt.from(100);
      for (var i = 0; i < 3000; i++) {
        final amount =
            randomDecimal(17, -12, 15) * (random.nextBool() ? 1 : -1);
        final rate = i.isEven
            ? const [0.1, 0.25, 1.5, 3.0, 5.0, 18.0, 28.0, 40.0][i % 8]
            : randomDecimal(12, -6, 3);
        final a = fraction(amount), r = fraction(rate);
        final taxNumerator = a[0] * r[0];
        final addDenominator = a[1] * r[1] * hundred;
        final removeDenominator = a[1] * (hundred * r[1] + r[0]);
        final reason = 'amount $amount, rate $rate';

        final added = GstCalculator.addGST(amount: amount, gstRate: rate);
        final addedInter = GstCalculator.addGST(
            amount: amount, gstRate: rate, isInterState: true);
        expect(
          added.total,
          nearestByDecimal(a[0] * (hundred * r[1] + r[0]), addDenominator),
          reason: reason,
        );
        expect(
          added.cgst,
          nearestByDecimal(taxNumerator, addDenominator * BigInt.two),
          reason: reason,
        );
        expect(addedInter.igst, nearestByDecimal(taxNumerator, addDenominator),
            reason: reason);
        // Halving is exact, so CGST + SGST is also the nearest double.
        expect(added.gstAmount, addedInter.igst, reason: reason);

        final removed = GstCalculator.removeGST(amount: amount, gstRate: rate);
        final removedInter = GstCalculator.removeGST(
            amount: amount, gstRate: rate, isInterState: true);
        expect(
          removed.baseAmount,
          nearestByDecimal(a[0] * hundred * r[1], removeDenominator),
          reason: reason,
        );
        expect(
          removed.cgst,
          nearestByDecimal(taxNumerator, removeDenominator * BigInt.two),
          reason: reason,
        );
        expect(
          removedInter.igst,
          nearestByDecimal(taxNumerator, removeDenominator),
          reason: reason,
        );
        expect(removed.total, amount);
      }
    });

    test('exact halfway cases round to the even double', () {
      // Exact total 2^53 + 1, halfway between 2^53 and 2^53 + 2.
      expect(
        GstCalculator.addGST(amount: 3002399751580331, gstRate: 200).total,
        9007199254740992,
      );
      // Exact total 2^53 + 3, halfway between 2^53 + 2 and 2^53 + 4.
      expect(
        GstCalculator.addGST(amount: 1801439850948199, gstRate: 400).total,
        9007199254740996,
      );
    });

    test('tiny and huge values', () {
      // 18% of the smallest double rounds to zero; the total rounds back to
      // the amount.
      final tiny = GstCalculator.addGST(amount: 5e-324, gstRate: 18);
      expect(tiny.cgst, 0.0);
      expect(tiny.total, 5e-324);
      expect(
        GstCalculator.addGST(amount: 1e-320, gstRate: 50, isInterState: true)
            .igst,
        5e-321,
      );
      // Intermediate products far beyond the double range are fine.
      expect(
        GstCalculator.addGST(amount: 1e300, gstRate: 1e10).total,
        1.00000001e308,
      );
      expect(
        GstCalculator.removeGST(amount: 1e300, gstRate: 1e300).baseAmount,
        1e2,
      );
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
