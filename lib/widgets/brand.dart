import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Logo aplikasi, dipakai di halaman masuk dan menu samping. [size] adalah ukuran hurufnya.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 15});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: size * .6, vertical: size * .4),
        decoration: BoxDecoration(gradient: const LinearGradient(colors: [C.tealLight, C.tealDark]), borderRadius: BorderRadius.circular(size * .47)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.point_of_sale, size: size * 1.2, color: Colors.white),
            SizedBox(width: size * .4),
            Text('WarungKu Kasir', style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: Colors.white)),
          ]),
        ),
      );
}
