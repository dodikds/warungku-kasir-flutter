import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/money.dart';
import '../providers.dart';
import '../services/printer.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutState();
}

class _CheckoutState extends ConsumerState<CheckoutScreen> {
  static const methods = {'cash': 'Tunai', 'qris': 'QRIS', 'transfer': 'Transfer', 'debit': 'Debit', 'ewallet': 'E-Wallet'};
  final _paid = TextEditingController();
  String _method = 'cash';
  bool _busy = false;
  Map<String, dynamic>? _receipt;

  @override
  void dispose() {
    _paid.dispose();
    super.dispose();
  }

  void _toast(Object e) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))));
  }

  Future<void> _pay(int total) async {
    final who = ref.read(authProvider).valueOrNull!;
    setState(() => _busy = true);
    try {
      final paid = _method == 'cash' ? int.tryParse(_paid.text) ?? 0 : total;
      final receipt = await ref.read(cartProvider.notifier).checkout(who, _method, paid);
      if (!mounted) return;
      setState(() => _receipt = receipt);
      // Kirim di belakang layar; kalau offline tetap di antrean. Setelah terkirim, beranda dimuat ulang.
      final revision = ref.read(revisionProvider.notifier);
      ref.read(syncProvider).run(who).then((_) => revision.state++, onError: (_) => 0);
    } catch (e) {
      _toast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _print() async {
    try {
      await Printer.printReceipt(_receipt!, logo: ref.read(logoProvider.future));
    } catch (e) {
      _toast(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    if (receipt != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Transaksi tersimpan')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(Printer.lines(receipt).join('\n'), style: const TextStyle(fontFamily: 'monospace')))),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: _print, icon: const Icon(Icons.print), label: const Text('Cetak'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Selesai'))),
            ]),
          ),
        ),
      );
    }

    final cart = ref.watch(cartProvider);
    final who = ref.watch(authProvider).valueOrNull;
    if (who == null) return const SizedBox.shrink();
    final total = cart.total(who.taxPercent);
    final notifier = ref.read(cartProvider.notifier);
    final digits = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)];
    final paid = int.tryParse(_paid.text) ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Pembayaran')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        for (final l in cart.lines)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.product.name),
            subtitle: Text('${rp(l.product.price)} · ${rp(l.total)}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(onPressed: () => notifier.setQty(l.product.id, l.qty - 1), icon: const Icon(Icons.remove_circle_outline)),
              Text('${l.qty}'),
              IconButton(onPressed: () => notifier.setQty(l.product.id, l.qty + 1), icon: const Icon(Icons.add_circle_outline)),
            ]),
          ),
        const Divider(),
        TextFormField(
          initialValue: cart.discount == 0 ? '' : '${cart.discount}',
          keyboardType: TextInputType.number,
          inputFormatters: digits,
          decoration: const InputDecoration(labelText: 'Diskon (Rp)', border: OutlineInputBorder()),
          onChanged: (v) => notifier.setDiscount(int.tryParse(v) ?? 0),
        ),
        const SizedBox(height: 8),
        if (cart.tax(who.taxPercent) > 0) Text('Pajak: ${rp(cart.tax(who.taxPercent))}'),
        Text('Total ${rp(total)}', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final m in methods.entries)
            ChoiceChip(label: Text(m.value), selected: _method == m.key, onSelected: (_) => setState(() => _method = m.key)),
        ]),
        if (_method == 'cash') ...[
          const SizedBox(height: 8),
          TextField(
            controller: _paid,
            keyboardType: TextInputType.number,
            inputFormatters: digits,
            decoration: InputDecoration(
              labelText: 'Uang diterima',
              border: const OutlineInputBorder(),
              suffixIcon: TextButton(onPressed: () => setState(() => _paid.text = '$total'), child: const Text('Uang pas')),
            ),
            onChanged: (_) => setState(() {}),
          ),
          Text('Kembalian: ${rp(paid > total ? paid - total : 0)}'),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy || cart.lines.isEmpty || (_method == 'cash' && paid < total) ? null : () => _pay(total),
          child: const Text('Simpan transaksi'),
        ),
      ]),
    );
  }
}
