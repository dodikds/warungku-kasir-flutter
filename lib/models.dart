import 'core/money.dart';

class Product {
  const Product({required this.id, required this.name, this.sku, this.barcode, required this.price, required this.stock});

  final int id;
  final String name;
  final String? sku;
  final String? barcode;
  final int price;
  final int stock;

  /// Dari respons API (sell_price) maupun baris SQLite.
  factory Product.fromMap(Map<String, dynamic> m) => Product(
        id: m['id'] as int,
        name: m['name'] as String,
        sku: m['sku'] as String?,
        barcode: m['barcode'] as String?,
        price: (m['sell_price'] as num).toInt(),
        stock: (m['stock'] as num).toInt(),
      );

  Map<String, Object?> toRow() => {'id': id, 'name': name, 'sku': sku, 'barcode': barcode, 'sell_price': price, 'stock': stock};
}

class CartLine {
  const CartLine(this.product, this.qty, [this.discount = 0]);

  final Product product;
  final int qty;
  final int discount;

  int get gross => product.price * qty;
  int get total => gross - (discount > gross ? gross : discount);

  CartLine copyWith({int? qty, int? discount}) => CartLine(product, qty ?? this.qty, discount ?? this.discount);
}

class Cart {
  const Cart({this.lines = const [], this.discount = 0});

  final List<CartLine> lines;
  final int discount;

  int get subtotal => lines.fold(0, (s, l) => s + l.total);
  int get orderDiscount => discount > subtotal ? subtotal : discount;
  int tax(num percent) => taxOf(subtotal - orderDiscount, percent);
  int total(num percent) => subtotal - orderDiscount + tax(percent);
}

class Profile {
  const Profile(this.user, this.tenant);

  final Map<String, dynamic> user;
  final Map<String, dynamic> tenant;

  bool get isPlatformAdmin => user['is_platform_admin'] == true;
  int get userId => user['id'] as int;
  int get tenantId => tenant['id'] as int;
  String get shopName => tenant['name'] as String;
  num get taxPercent => tenant['tax_percent'] as num? ?? 0;
  int get receiptWidth => (tenant['receipt_width'] as num? ?? 58).toInt();
  DateTime get activeUntil => DateTime.parse(tenant['active_until'] as String);
  bool get isActive => activeUntil.isAfter(DateTime.now());

  Map<String, dynamic> toJson() => {'user': user, 'tenant': tenant};

  factory Profile.fromJson(Map<String, dynamic> j) =>
      Profile(Map<String, dynamic>.from(j['user'] as Map), Map<String, dynamic>.from(j['tenant'] as Map));
}

/// Provinsi, kota, kecamatan, atau kelurahan dengan kode Kemendagri.
class Region {
  const Region(this.code, this.name);

  final String code;
  final String name;

  /// Provinsi sampai kelurahan dari kode kelurahan dan labelnya, "Kel A, Kec B, Kota C, Prov D". Kosong bila tidak lengkap.
  static List<Region> path(String? code, String? label) {
    final names = label?.split(', ').reversed.toList() ?? const [];
    if (code == null || code.length != 13 || names.length != 4) return [];
    String cut(String s, String prefix) => s.startsWith(prefix) ? s.substring(prefix.length) : s;
    return [
      Region(code.substring(0, 2), cut(names[0], 'Prov ')),
      Region(code.substring(0, 5), names[1]),
      Region(code.substring(0, 8), cut(names[2], 'Kec ')),
      Region(code, cut(names[3], 'Kel ')),
    ];
  }
}
