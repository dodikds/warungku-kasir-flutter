import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'menu.dart';

/// Kartu "Outlet aktif", dipakai di beranda dan menu samping.
class OutletCard extends StatelessWidget {
  const OutletCard(this.shop, {super.key});

  final String shop;

  void _pick(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => SafeArea(
          child: ListTile(
            leading: const IconBox(Icons.storefront_outlined, size: 36),
            title: Text(shop, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Akun ini terhubung ke satu outlet.'),
            trailing: const Icon(Icons.check, color: C.teal),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: C.line)),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [C.tint, Colors.white])),
          child: InkWell(
            onTap: () => _pick(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
              child: Row(children: [
                const IconBox(Icons.storefront_outlined, ink: Colors.white, from: C.teal, to: C.teal, size: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Outlet aktif', style: TextStyle(fontSize: 13, height: 1.25, fontWeight: FontWeight.w500, color: C.sub)),
                    Text(shop, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.25, fontWeight: FontWeight.w700, color: C.ink)),
                  ]),
                ),
                const Icon(Icons.keyboard_arrow_down, size: 18, color: C.teal),
              ]),
            ),
          ),
        ),
      );
}
