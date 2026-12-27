import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/menu.dart';
import '../core/theme.dart';
import '../providers.dart';
import 'logout.dart';
import 'menu.dart';
import 'outlet.dart';

/// Menu samping yang dibuka dari tombol di pojok kanan atas beranda.
class SideMenu extends ConsumerStatefulWidget {
  const SideMenu({super.key, required this.current, required this.onHome, required this.onOpen, required this.onSync, required this.onSettings});

  /// Id menu yang sedang tampil; 'beranda' untuk beranda.
  final String? current;
  final VoidCallback onHome;
  final void Function(MenuEntry) onOpen;
  final VoidCallback onSync;
  final VoidCallback onSettings;

  @override
  ConsumerState<SideMenu> createState() => _SideMenuState();
}

class _SideMenuState extends ConsumerState<SideMenu> {
  static const _main = ['produk', 'kasir', 'penjualan', 'laporan'];
  static final _mainEntries = [for (final id in _main) menus.firstWhere((m) => m.id == id)];

  final _open = <MenuGroup>{};
  String _query = '';

  void _run(VoidCallback action) {
    Scaffold.of(context).closeDrawer();
    action();
  }

  void _togglePin(List<String> pinned, String id) =>
      ref.read(homePrefsProvider.notifier).save(pinned: pinned.contains(id) ? [for (final p in pinned) if (p != id) p] : [...pinned, id]);

  @override
  Widget build(BuildContext context) {
    final who = ref.watch(authProvider).valueOrNull;
    if (who == null) return const SizedBox.shrink();
    final prefs = ref.watch(homePrefsProvider).valueOrNull ?? const HomePrefs();
    final pinned = prefs.pinned;

    Widget entry(MenuEntry m, {bool pin = true}) {
      final on = pinned.contains(m.id);
      return _Item(
        icon: MenuIcon(m, size: 28),
        activeIcon: m.icon,
        label: m.label,
        badge: m.badge,
        active: widget.current == m.id,
        onTap: () => _run(() => widget.onOpen(m)),
        trailing: pin
            ? IconButton(
                onPressed: () => _togglePin(pinned, m.id),
                tooltip: on ? 'Lepas sematan ${m.label}' : 'Sematkan ${m.label}',
                icon: Icon(on ? Icons.push_pin : Icons.push_pin_outlined, size: 17, color: const Color(0xFF8FA39F)),
              )
            : null,
      );
    }

    final searching = _query.trim().isNotEmpty;
    final found = menus.where((m) => m.matches(_query)).toList();
    final pins = [for (final id in pinned) ...menus.where((m) => m.id == id)];

    return Drawer(
      width: math.min(MediaQuery.sizeOf(context).width * 5 / 6, 360),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(children: [
              const Expanded(child: Align(alignment: Alignment.centerLeft, child: _Brand())),
              IconButton(onPressed: () => Scaffold.of(context).closeDrawer(), tooltip: 'Tutup menu', icon: const Icon(Icons.close, color: C.ink, size: 26)),
            ]),
          ),
          const Divider(height: 1, color: C.line),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 12), children: [
              SearchBox(hint: 'Cari menu', onChanged: (v) => setState(() => _query = v)),
              const SizedBox(height: 8),
              if (searching) ...[
                for (final m in found) entry(m),
                if (found.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Menu tidak ditemukan.', textAlign: TextAlign.center, style: TextStyle(color: C.sub))),
              ] else ...[
                OutletCard(who.shopName),
                if (pins.isNotEmpty) const _Title('Pinned Menu'),
                for (final m in pins) entry(m),
                const _Title('Menu Utama'),
                _Item(
                  icon: const IconBox(Icons.home_outlined, size: 28),
                  activeIcon: Icons.home_outlined,
                  label: 'Beranda',
                  active: widget.current == 'beranda',
                  onTap: () => _run(widget.onHome),
                ),
                for (final m in _mainEntries) entry(m, pin: false),
                for (final g in MenuGroup.values) ...[
                  _Title(g.label, open: _open.contains(g), onTap: () => setState(() => _open.contains(g) ? _open.remove(g) : _open.add(g))),
                  if (_open.contains(g))
                    for (final m in menus)
                      if (m.group == g && !_main.contains(m.id) && (prefs.full || m.basic)) entry(m),
                ],
                const _Title('Aplikasi'),
                _Item(icon: const IconBox(Icons.sync, size: 28), activeIcon: Icons.sync, label: 'Sinkronkan sekarang', onTap: () => _run(widget.onSync)),
                _Item(icon: const IconBox(Icons.settings_outlined, size: 28), activeIcon: Icons.settings_outlined, label: 'Pengaturan', onTap: () => _run(widget.onSettings)),
              ],
            ]),
          ),
          _Account(user: who.user, onLogout: () => confirmLogout(context, ref)),
        ]),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(gradient: const LinearGradient(colors: [C.tealLight, C.tealDark]), borderRadius: BorderRadius.circular(7)),
        child: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.point_of_sale, size: 18, color: Colors.white),
            SizedBox(width: 6),
            Text('WarungKu Kasir', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
          ]),
        ),
      );
}

/// Judul bagian; bisa diketuk untuk buka/tutup bila [onTap] diisi.
class _Title extends StatelessWidget {
  const _Title(this.text, {this.open, this.onTap});

  final String text;
  final bool? open;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Semantics(
          button: onTap != null,
          expanded: open,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              constraints: BoxConstraints(minHeight: onTap == null ? 34 : 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Expanded(child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 11.5, letterSpacing: .7, fontWeight: FontWeight.w700, color: C.sub))),
                if (open case final open?) Icon(open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 20, color: C.sub),
              ]),
            ),
          ),
        ),
      );
}

class _Item extends StatelessWidget {
  const _Item({required this.icon, required this.activeIcon, required this.label, required this.onTap, this.active = false, this.badge, this.trailing});

  final Widget icon;
  final IconData activeIcon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final String? badge;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: active,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(gradient: active ? const LinearGradient(colors: [Color(0xFF00B398), C.teal]) : null),
            child: InkWell(
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 45),
                padding: const EdgeInsets.only(left: 12),
                child: Row(children: [
                  active ? IconBox(activeIcon, ink: Colors.white, from: const Color(0x33FFFFFF), to: const Color(0x33FFFFFF), size: 28) : icon,
                  const SizedBox(width: 10),
                  Expanded(child: Text(label, style: TextStyle(fontSize: 14.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: active ? Colors.white : C.ink))),
                  if (badge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(8)),
                      child: Text(badge!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.amberInk)),
                    ),
                  trailing ?? const SizedBox(width: 12),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Bagian paling bawah: akun yang sedang masuk dan tombol keluar.
class _Account extends StatelessWidget {
  const _Account({required this.user, required this.onLogout});

  final Map<String, dynamic> user;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final name = (user['name'] as String? ?? '').trim();
    final account = (user['username'] ?? user['email']) as String?;
    final role = switch (user['role']) { 'owner' => 'Pemilik', 'admin' => 'Admin', 'cashier' => 'Kasir', _ => null };
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(color: const Color(0xFFF5F9F9), borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
      child: Row(children: [
        CircleAvatar(radius: 16, backgroundColor: C.teal, child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white))),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (role != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: C.tint, borderRadius: BorderRadius.circular(8)),
                  child: Text(role, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: C.teal)),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.ink))),
            ]),
            if (account != null) Text(account, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: C.sub)),
          ]),
        ),
        const SizedBox(width: 6),
        IconButton.outlined(
          onPressed: onLogout,
          tooltip: 'Keluar',
          icon: const Icon(Icons.logout, size: 19, color: Color(0xFFBE123C)),
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            side: const BorderSide(color: Color(0xFFF9C0CD)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ]),
    );
  }
}
