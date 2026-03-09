# GST Calculator

A lightweight Dart package for calculating GST.

Supports:

- CGST
- SGST
- IGST
- GST inclusive
- GST exclusive

## Installation

Add dependency

dependencies:
  gst_calculator: ^0.0.1

## Usage

import 'package:gst_calculator/gst_calculator.dart';

final result = GstCalculator.addGST(
  amount: 1000,
  gstRate: 18,
);

print(result.total);

## Features

✔ Add GST  
✔ Remove GST  
✔ Supports interstate IGST  
✔ Supports intrastate CGST/SGST