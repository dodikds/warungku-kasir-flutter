import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/core/money.dart';
import 'package:warungku_kasir/models.dart';

void main() {
  test('format rupiah', () {
    expect(rp(0), 'Rp0');
    expect(rp(20000), 'Rp20.000');
    expect(rp(1234567), 'Rp1.234.567');
  });

  test('total keranjang sama dengan aturan server', () {
    const p = Product(id: 1, name: 'Kopi', price: 10000, stock: 5);
    const cart = Cart(lines: [CartLine(p, 2, 500)], discount: 1000);
    expect(cart.subtotal, 19500);
    expect(cart.tax(11), 2035);
    expect(cart.total(11), 20535);
    expect(taxOf(50, 11), 6); // 5,5 dibulatkan ke atas
  });
}
