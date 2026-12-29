import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import 'theme.dart';

/// Di mana sebuah menu bisa dipakai saat ini.
enum MenuPlace { app, web, soon }

enum MenuGroup {
  jualan('Jualan', C.teal, Color(0xFFE4F2F0), Color(0xFFCFE3E0)),
  barang('Barang', Color(0xFF1D4ED8), Color(0xFFDBEAFE), Color(0xFFBFDBFE)),
  uang('Uang', Color(0xFFC2410C), Color(0xFFFFEDD5), Color(0xFFFED7AA)),
  toko('Toko', Color(0xFF6D28D9), Color(0xFFEDE9FE), Color(0xFFDDD6FE));

  const MenuGroup(this.label, this.ink, this.from, this.to);
  final String label;
  final Color ink;
  final Color from;
  final Color to;
}

class MenuEntry {
  const MenuEntry(this.id, this.label, this.icon, this.group, this.place, {this.words = '', this.badge, this.basic = false, this.platform = false});

  final String id;
  final String label;
  final IconData icon;
  final MenuGroup group;
  final MenuPlace place;

  /// Kata kunci tambahan untuk pencarian.
  final String words;
  final String? badge;

  /// Tetap tampil di mode Ringkas.
  final bool basic;

  /// Hanya untuk admin platform (pemilik layanan), bukan pemilik toko.
  final bool platform;

  bool matches(String query) => '$label $words'.toLowerCase().contains(query.trim().toLowerCase());
}

const menus = [
  MenuEntry('kasir', 'Kasir', CupertinoIcons.barcode_viewfinder, MenuGroup.jualan, MenuPlace.app, words: 'jual bayar pos', basic: true),
  MenuEntry('penjualan', 'Penjualan', Icons.shopping_bag_outlined, MenuGroup.jualan, MenuPlace.app, words: 'riwayat transaksi nota', basic: true),
  MenuEntry('proforma', 'Proforma Invoice', Icons.insert_drive_file_outlined, MenuGroup.jualan, MenuPlace.soon, words: 'penawaran faktur'),
  MenuEntry('pelanggan', 'Pelanggan', Icons.person_outline, MenuGroup.jualan, MenuPlace.web, words: 'customer pembeli', basic: true),
  MenuEntry('sales', 'Sales', Icons.track_changes, MenuGroup.jualan, MenuPlace.soon, words: 'target'),
  MenuEntry('komisi', 'Komisi Sales', Icons.percent, MenuGroup.jualan, MenuPlace.soon),
  MenuEntry('produk', 'Produk', Icons.sell_outlined, MenuGroup.barang, MenuPlace.app, words: 'barang katalog', basic: true),
  MenuEntry('stok', 'Stok', Icons.warehouse_outlined, MenuGroup.barang, MenuPlace.app, words: 'gudang persediaan', basic: true),
  MenuEntry('cek_harga', 'Cek Harga', Icons.search, MenuGroup.barang, MenuPlace.app, words: 'scan barcode', basic: true),
  MenuEntry('paket', 'Paket', Icons.inventory_2_outlined, MenuGroup.barang, MenuPlace.soon, words: 'bundling'),
  MenuEntry('supplier', 'Supplier', Icons.people_outline, MenuGroup.barang, MenuPlace.web, words: 'pemasok'),
  MenuEntry('hpp', 'HPP/ Produksi', Icons.calculate_outlined, MenuGroup.barang, MenuPlace.soon, words: 'modal harga pokok'),
  MenuEntry('bahan_baku', 'Bahan Baku', Icons.grass, MenuGroup.barang, MenuPlace.soon, badge: 'Segera'),
  MenuEntry('laporan', 'Laporan', Icons.description_outlined, MenuGroup.uang, MenuPlace.web, words: 'omzet laba', basic: true),
  MenuEntry('laporan_keuangan', 'Laporan Keuangan', Icons.trending_up, MenuGroup.uang, MenuPlace.soon, words: 'neraca laba rugi', badge: 'Beta'),
  MenuEntry('bagi_hasil', 'Bagi Hasil', Icons.percent, MenuGroup.uang, MenuPlace.soon),
  MenuEntry('pengeluaran', 'Pengeluaran', Icons.payments_outlined, MenuGroup.uang, MenuPlace.app, words: 'biaya pembelian', basic: true),
  MenuEntry('bank', 'Bank', Icons.account_balance_outlined, MenuGroup.uang, MenuPlace.soon, words: 'rekening'),
  MenuEntry('qris', 'QRIS', Icons.qr_code_scanner, MenuGroup.uang, MenuPlace.soon, words: 'bayar online'),
  MenuEntry('aset', 'Aset Tetap', Icons.work_outline, MenuGroup.uang, MenuPlace.soon),
  MenuEntry('toko', 'Toko', Icons.storefront_outlined, MenuGroup.toko, MenuPlace.app, words: 'ubah alamat logo pajak pengaturan', basic: true),
  MenuEntry('tagihan', 'Tagihan dan Langganan', Icons.request_quote_outlined, MenuGroup.toko, MenuPlace.app, words: 'invoice bayar perpanjang masa aktif', basic: true),
  MenuEntry('admin_platform', 'Admin Platform', Icons.shield_outlined, MenuGroup.toko, MenuPlace.app, words: 'konfirmasi pembayaran tagihan', basic: true, platform: true),
  MenuEntry('outlet', 'Outlet', Icons.apartment, MenuGroup.toko, MenuPlace.soon, words: 'cabang'),
  MenuEntry('struk', 'Struk', Icons.receipt_long_outlined, MenuGroup.toko, MenuPlace.app, words: 'printer cetak bluetooth', basic: true),
  MenuEntry('tampilan_kasir', 'Tampilan Kasir', Icons.grid_view, MenuGroup.toko, MenuPlace.soon),
  MenuEntry('batas_harga', 'Batas Harga Jual', Icons.error_outline, MenuGroup.toko, MenuPlace.soon),
  MenuEntry('pengguna', 'Pengguna', Icons.how_to_reg_outlined, MenuGroup.toko, MenuPlace.app, words: 'karyawan pegawai kasir'),
  MenuEntry('akses', 'Akses Pengguna', Icons.verified_user_outlined, MenuGroup.toko, MenuPlace.web, words: 'peran hak'),
  MenuEntry('toko_online', 'Toko Online', Icons.shopping_cart_outlined, MenuGroup.toko, MenuPlace.soon),
];
