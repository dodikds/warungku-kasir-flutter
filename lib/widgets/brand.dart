import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Logo aplikasi, dipakai di halaman masuk dan menu samping. [size] adalah ukuran hurufnya.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 15, this.boxed = true});

  final double size;

  /// Tanpa kotak latar, untuk ditaruh di atas latar berwarna.
  final bool boxed;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: size * .6, vertical: size * .4),
        decoration: !boxed ? null : BoxDecoration(gradient: const LinearGradient(colors: [C.tealLight, C.tealDark]), borderRadius: BorderRadius.circular(size * .47)),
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
