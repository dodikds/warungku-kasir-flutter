import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../core/money.dart';

/// Cetak struk ke printer thermal Bluetooth (ESC/POS).
class Printer {
  static const _store = FlutterSecureStorage();
  static const _key = 'printer_mac';

  static Future<void> _permission() async {
    if (Platform.isAndroid) {
      await [Permission.bluetoothConnect, Permission.bluetoothScan].request();
    }
  }

  static Future<List<BluetoothInfo>> devices() async {
    await _permission();
    return PrintBluetoothThermal.pairedBluetooths;
  }

  static Future<String?> selected() => _store.read(key: _key);
  static Future<void> select(String mac) => _store.write(key: _key, value: mac);

  static Future<void> printReceipt(Map<String, dynamic> receipt) async {
    final mac = await selected();
    if (mac == null) throw Exception('Pilih printer dulu di Pengaturan.');
    await _permission();
    if (!await PrintBluetoothThermal.connectionStatus) {
      if (!await PrintBluetoothThermal.connect(macPrinterAddress: mac)) {
        throw Exception('Printer tidak tersambung.');
      }
    }
    if (!await PrintBluetoothThermal.writeBytes(escPos(receipt))) {
      await PrintBluetoothThermal.disconnect;
      throw Exception('Gagal mencetak. Coba lagi.');
    }
  }

  static List<String> lines(Map<String, dynamic> r) {
    final width = r['width'] == 80 ? 48 : 32;
    String clip(String s) => s.length > width ? s.substring(0, width) : s;
    String row(String a, String b) {
      final space = width - b.length - 1;
      final left = a.length > space ? a.substring(0, space) : a;
      return '${left.padRight(width - b.length)}$b';
    }

    String center(String s) => clip(s).padLeft((width + clip(s).length) ~/ 2);
    final rule = '-' * width;

    return [
      center(r['shop'] as String),
      if ((r['address'] as String?)?.isNotEmpty ?? false) center(r['address'] as String),
      rule,
      clip(r['date'] as String),
      clip('Ref: ${(r['uuid'] as String).substring(0, 8)}'),
      rule,
      for (final i in r['items'] as List) ...[
        clip(i['name'] as String),
        row('${i['qty']} x ${rp(i['price'] as num)}', rp(i['total'] as num)),
      ],
      rule,
      if ((r['discount'] as num) > 0) row('Diskon', '-${rp(r['discount'] as num)}'),
      if ((r['tax'] as num) > 0) row('Pajak', rp(r['tax'] as num)),
      row('TOTAL', rp(r['total'] as num)),
      row('Bayar', rp(r['paid'] as num)),
      row('Kembali', rp(r['change'] as num)),
      if ((r['footer'] as String?)?.isNotEmpty ?? false) center(r['footer'] as String),
    ];
  }

  static List<int> escPos(Map<String, dynamic> receipt) {
    // Printer thermal umumnya hanya mengerti ASCII.
    final text = lines(receipt).join('\n').replaceAll(RegExp(r'[^\x20-\x7E\n]'), '?');
    return [0x1B, 0x40, ...ascii.encode(text), 0x0A, 0x0A, 0x0A, 0x0A];
  }
}
