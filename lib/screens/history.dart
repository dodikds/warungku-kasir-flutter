import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/money.dart';
import '../providers.dart';
import '../services/printer.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(revisionProvider);
    final who = ref.watch(authProvider).valueOrNull;
    if (who == null) return const SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat di perangkat ini')),
      body: FutureBuilder(
        future: ref.read(dbProvider).sales(who),
        builder: (context, snapshot) {
          final rows = snapshot.data;
          if (rows == null) return const Center(child: CircularProgressIndicator());
          if (rows.isEmpty) return const Center(child: Text('Belum ada transaksi.'));
          return ListView.separated(
            itemCount: rows.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final row = rows[i];
              final receipt = jsonDecode(row['receipt'] as String) as Map<String, dynamic>;
              final status = switch (row['status']) {
                'synced' => 'Terkirim · ${row['code']}',
                'failed' => 'Ditolak: ${row['error']}',
                _ => 'Menunggu sinkron',
              };
              return ListTile(
                title: Text(rp(receipt['total'] as num)),
                subtitle: Text('${receipt['date']}\n$status'),
                isThreeLine: true,
                trailing: IconButton(
                  icon: const Icon(Icons.print),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await Printer.printReceipt(receipt, logo: ref.read(logoProvider.future));
                    } catch (e) {
                      messenger.showSnackBar(SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))));
                    }
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
