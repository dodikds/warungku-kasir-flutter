import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerState();
}

class _ScannerState extends State<ScannerScreen> {
  bool _done = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Scan barcode')),
        body: MobileScanner(
          onDetect: (capture) {
            final code = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
            if (_done || code == null) return;
            _done = true;
            Navigator.pop(context, code);
          },
        ),
      );
}
