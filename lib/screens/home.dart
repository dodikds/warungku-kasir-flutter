import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/menu.dart';
import '../core/theme.dart';
import '../providers.dart';
import '../widgets/side_menu.dart';
import 'dashboard.dart';
import 'history.dart';
import 'pos.dart';
import 'products.dart';
import 'search.dart';
import 'settings.dart';
import 'shop.dart';

/// Kerangka aplikasi: Beranda, Produk, Penjualan, Cari. Kasir dibuka sebagai halaman penuh.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeState();
}

class _HomeState extends ConsumerState<HomeScreen> {
  static const _kasir = 2;
  static const _penjualan = 3;
  StreamSubscription<List<ConnectivityResult>>? _network;
  late final AppLifecycleListener _lifecycle;
  final _scaffold = GlobalKey<ScaffoldState>();
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    // Kirim antrean otomatis saat jaringan kembali.
    _network = Connectivity().onConnectivityChanged.listen((r) {
      if (!r.contains(ConnectivityResult.none)) _sync(quiet: true);
    });
    // Angka "hari ini" bisa basi setelah aplikasi lama di latar belakang.
    _lifecycle = AppLifecycleListener(onResume: () {
      ref.invalidate(overviewProvider);
      _sync(quiet: true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync(quiet: true));
  }

  @override
  void dispose() {
    _network?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _sync({bool quiet = false}) async {
    if (!mounted) return;
    final message = await ref.read(syncingProvider.notifier).run(quiet: quiet);
    if (message != null) _toast(message);
  }

  Future<void> _refresh() async {
    await _sync();
    if (!mounted) return;
    ref.invalidate(overviewProvider);
    await ref.read(overviewProvider.future);
  }

  void _push(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  void _select(int i) => i == _kasir ? _push(const PosScreen()) : setState(() => _tab = i);

  void _open(MenuEntry m) {
    switch (m.id) {
      case 'kasir':
        _select(_kasir);
      case 'penjualan':
        _select(_penjualan);
      case 'produk':
        _select(1);
      case 'stok':
        _push(const ProductsScreen(title: 'Stok', lowestStockFirst: true));
      case 'cek_harga':
        _push(const ProductsScreen(title: 'Cek Harga'));
      case 'struk':
        _push(const SettingsScreen());
      case 'toko':
        if (ref.read(authProvider).valueOrNull?.user['role'] == 'owner') {
          _push(ShopScreen(onMenu: () => _scaffold.currentState?.openDrawer()));
        } else {
          _toast('Hanya pemilik yang bisa mengubah toko.');
        }
      case 'pengeluaran':
        showExpenses(context);
      default:
        _toast(m.place == MenuPlace.web ? '${m.label} dikelola lewat website.' : '${m.label} belum tersedia.');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Logo diunduh sejak awal supaya siap dicetak walau nanti tanpa internet.
    ref.listen(logoProvider, (_, __) {});
    return PopScope(
        canPop: _tab == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_scaffold.currentState?.isDrawerOpen ?? false) {
            _scaffold.currentState!.closeDrawer();
          } else {
            setState(() => _tab = 0);
          }
        },
        child: Scaffold(
          key: _scaffold,
          drawer: SideMenu(
            current: switch (_tab) { 0 => 'beranda', 1 => 'produk', _penjualan => 'penjualan', _ => null },
            onHome: () => _select(0),
            onOpen: _open,
            onSync: _refresh,
            onSettings: () => _push(const SettingsScreen()),
          ),
          extendBody: true,
          backgroundColor: C.bg,
          body: switch (_tab) {
            1 => const ProductsScreen(),
            _penjualan => const HistoryScreen(),
            4 => SearchScreen(onOpen: _open),
            _ => DashboardScreen(onOpen: _open, onMenu: () => _scaffold.currentState?.openDrawer(), onRefresh: _refresh),
          },
          bottomNavigationBar: _NavBar(selected: _tab, onSelect: _select),
        ),
      );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.selected, required this.onSelect});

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
