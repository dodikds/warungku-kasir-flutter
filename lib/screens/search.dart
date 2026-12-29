import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/menu.dart';
import '../core/theme.dart';
import '../providers.dart';
import '../widgets/menu.dart';
import 'products.dart';

/// Tab "Cari": menu dan produk sekaligus.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, required this.onOpen});

  final void Function(MenuEntry) onOpen;

  @override
  ConsumerState<SearchScreen> createState() => _SearchState();
}

class _SearchState extends ConsumerState<SearchScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final found = _query.trim().isEmpty ? const <MenuEntry>[] : ref.watch(menusProvider).where((m) => m.matches(_query)).take(4).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Cari')),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: SearchBox(hint: 'Cari menu atau produk', onChanged: (v) => setState(() => _query = v))),
        for (final m in found)
          ListTile(dense: true, leading: MenuIcon(m), title: Text(m.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)), trailing: const Icon(Icons.chevron_right), onTap: () => widget.onOpen(m)),
        if (found.isNotEmpty) const Divider(height: 1, color: C.line),
        Expanded(child: ProductList(query: _query)),
      ]),
    );
  }
}
