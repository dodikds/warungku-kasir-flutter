import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api.dart';
import '../providers.dart';
import 'form.dart';

/// Peringatan bahwa akun belum aktif, dengan tombol kirim ulang email verifikasi.
Future<void> showVerifyEmail(BuildContext context, {required String title, required String message, required String account, required String password}) =>
    showDialog<void>(context: context, builder: (_) => _VerifyEmailDialog(title, message, account, password));

class _VerifyEmailDialog extends ConsumerStatefulWidget {
  const _VerifyEmailDialog(this.title, this.message, this.account, this.password);

  final String title;
  final String message;

  /// Email atau username yang dipakai masuk.
  final String account;
  final String password;

  @override
  ConsumerState<_VerifyEmailDialog> createState() => _VerifyEmailDialogState();
}

class _VerifyEmailDialogState extends ConsumerState<_VerifyEmailDialog> {
  bool _busy = false;
  bool _failed = false;
  String? _result;

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _result = null;
    });
    String result;
    var failed = false;
    try {
      result = await ref.read(authProvider.notifier).resendVerification(widget.account, widget.password);
    } catch (e) {
      result = Api.message(e);
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = failed;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        icon: const Icon(Icons.mark_email_unread_outlined, size: 36, color: Color(0xFFB45309)),
        title: Text(widget.title),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.message),
          if (_result != null) ...[
            const SizedBox(height: 12),
            Text(_result!, style: TextStyle(fontWeight: FontWeight.w600, color: _failed ? const Color(0xFFB91C1C) : formGreen)),
          ],
        ]),
        actions: [
          TextButton(onPressed: _busy ? null : _resend, child: Text(_busy ? 'Mengirim...' : 'Kirim ulang email')),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Mengerti')),
        ],
      );
}
