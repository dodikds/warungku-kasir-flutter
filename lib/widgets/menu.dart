import 'package:flutter/material.dart';

import '../core/menu.dart';
import '../core/theme.dart';

class MenuIcon extends StatelessWidget {
  const MenuIcon(this.entry, {super.key, this.size = 30});

  final MenuEntry entry;
  final double size;

  @override
  Widget build(BuildContext context) => IconBox(entry.icon, ink: entry.group.ink, from: entry.group.from, to: entry.group.to, size: size);
}

class IconBox extends StatelessWidget {
  const IconBox(this.icon, {super.key, this.ink = C.teal, this.from = C.tint, this.to = const Color(0xFFCFE3E0), this.size = 30});

  final IconData icon;
  final Color ink;
  final Color from;
  final Color to;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [from, to]),
          borderRadius: BorderRadius.circular(size * .28),
        ),
        child: Icon(icon, size: size * .56, color: ink),
      );
}

/// Menu dua kolom, dikelompokkan per kategori.
class MenuGrid extends StatelessWidget {
  const MenuGrid({super.key, required this.entries, required this.onOpen});

  final List<MenuEntry> entries;
  final void Function(MenuEntry) onOpen;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final g in MenuGroup.values)
          if (entries.where((m) => m.group == g).toList() case final list when list.isNotEmpty) ...[
            Padding(padding: const EdgeInsets.only(top: 14, bottom: 8), child: Text(g.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.sub))),
            for (var i = 0; i < list.length; i += 2)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: _tile(list[i])),
                    const SizedBox(width: 8),
                    Expanded(child: i + 1 < list.length ? _tile(list[i + 1]) : const SizedBox()),
                  ]),
                ),
              ),
          ],
      ]);

  Widget _tile(MenuEntry m) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: C.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onOpen(m),
          child: Stack(children: [
            Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(children: [
                MenuIcon(m),
                const SizedBox(width: 10),
                Expanded(child: Text(m.label, style: TextStyle(fontSize: 13.5, height: 1.45, fontWeight: FontWeight.w600, color: m.badge == 'Segera' ? C.sub : C.ink))),
              ]),
            ),
            if (m.badge != null)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: const BoxDecoration(color: C.amber, borderRadius: BorderRadius.only(bottomLeft: Radius.circular(8))),
                  child: Text(m.badge!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.amberInk)),
                ),
              ),
          ]),
        ),
      );
}

class SearchBox extends StatelessWidget {
  const SearchBox({super.key, required this.hint, required this.onChanged, this.controller, this.suffix, this.autofocus = false});

  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final Widget? suffix;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    const border = OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide(color: Color(0xFF86A09B), width: 1.4));
    return TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        hintMaxLines: 1,
        hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF7C8A87)),
        prefixIcon: const Icon(Icons.search, color: C.sub),
        suffixIcon: suffix,
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: const BorderSide(color: C.teal, width: 2)),
      ),
    );
  }
}
