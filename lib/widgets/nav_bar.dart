import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Menu bawah. [selected] -1 bila halaman yang terbuka bukan salah satunya.
class NavBar extends StatelessWidget {
  const NavBar({super.key, required this.selected, required this.onSelect});

  static const _items = [
    (Icons.home_outlined, 'Beranda'),
    (Icons.sell_outlined, 'Produk'),
    (CupertinoIcons.barcode_viewfinder, 'Kasir'),
    (Icons.shopping_bag_outlined, 'Penjualan'),
    (Icons.search, 'Cari'),
  ];
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => SafeArea(
        minimum: const EdgeInsets.fromLTRB(13, 0, 13, 12),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: C.line),
            boxShadow: const [BoxShadow(color: Color(0x2614211F), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: Row(children: [
            for (final (i, item) in _items.indexed)
              Expanded(
                flex: i == 0 || i == 3 ? 6 : 5,
                child: Semantics(
                  selected: i == selected,
                  button: true,
                  child: Material(
                    color: i == selected ? C.tint : Colors.transparent,
                    borderRadius: BorderRadius.circular(26),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onSelect(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(item.$1, size: 21, color: i == selected ? C.teal : C.sub),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(item.$2, style: TextStyle(fontSize: 11.5, fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500, color: i == selected ? C.teal : C.sub)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}
