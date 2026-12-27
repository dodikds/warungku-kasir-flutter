import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

/// Tanya dulu, lalu keluar dari akun. Antrean transaksi tetap tersimpan.
Future<void> confirmLogout(BuildContext context, WidgetRef ref) async {
  final who = ref.read(authProvider).valueOrNull;
  if (who == null) return;
  final auth = ref.read(authProvider.notifier);
  final pending = await ref.read(dbProvider).queuedCount(who);
  if (!context.mounted) return;
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Keluar?'),
      content: Text(pending > 0 ? '$pending transaksi belum terkirim. Data tetap disimpan dan dikirim saat akun ini masuk lagi. Jangan hapus aplikasi.' : 'Anda perlu internet untuk masuk lagi.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Keluar')),
      ],
    ),
  );
  if (yes == true) await auth.logout();
}
