## 0.0.2

### Fixed

- `addGST` and `removeGST` now throw an `ArgumentError` when the amount is
  `NaN` or infinite, or the rate is negative, `NaN` or infinite. Before, they
  returned `NaN`/`Infinity` values, and `removeGST` with a rate of `-100`
  divided by zero.

### Added

- Optional `fractionDigits` parameter on `addGST` and `removeGST` for
  invoice-ready rounding. CGST and SGST are rounded individually and stay
  equal, and base + GST equals total exactly at the chosen precision.
- `GstCalculator.maxFractionDigits`.
- `GstResult.gstAmount` getter (`cgst + sgst + igst`).
- `GstResult` value equality, `hashCode` and a readable `toString()`.
- `GstResult` now has a `const` constructor.

### Changed

- The package no longer needs the Flutter SDK for development: dev
  dependencies moved from `flutter_test` to `test`. It is now listed on pub.dev
  as supporting pure Dart as well as Flutter.
- Added lints, API documentation, a rewritten README, a fuller example and
  CI.

Results for valid input without `fractionDigits` are unchanged.

## 0.0.1

Initial release

- Add GST calculator
- Remove GST calculator
- CGST SGST IGST support
