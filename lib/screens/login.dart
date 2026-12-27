import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api.dart';
import '../core/links.dart';
import '../core/theme.dart';
import '../providers.dart';
import '../widgets/brand.dart';
import '../widgets/whatsapp_icon.dart';

const _green = Color(0xFF047857);
const _link = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _green);
const _text = TextStyle(fontSize: 13.5, color: Color(0xFF475569));

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginState();
}

class _LoginState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _remember = true;
  bool _showPassword = false;

  /// Email yang diingat, atau yang diketik.
  String get _account => ref.read(lastEmailProvider).valueOrNull ?? _email.text.trim();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(authProvider.notifier).login(_account, _password.text, remember: _remember);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(Api.message(e))));
    }
    if (mounted) setState(() => _busy = false);
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open(Uri url, String failed) async {
    if (!await openLink(url) && mounted) _toast(failed);
  }

  void _whatsApp(String message) =>
      supportWhatsApp.isEmpty ? _toast('Nomor WhatsApp bantuan belum diatur.') : _open(whatsAppUrl(supportWhatsApp, message), 'WhatsApp tidak bisa dibuka.');

  void _forgot() => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Lupa kata sandi?'),
          content: const Text('Kasir atau admin: minta pemilik toko mengganti kata sandi Anda lewat website, menu Pengguna.\n\nPemilik toko: hubungi kami lewat WhatsApp untuk mengatur ulang kata sandi.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup')),
            FilledButton(
              onPressed: () {
                Navigator.pop(c);
                final email = _account;
                _whatsApp('Halo, saya lupa kata sandi WarungKu Kasir.${email.isEmpty ? '' : ' Email akun: $email'}');
              },
              child: const Text('Hubungi WhatsApp'),
            ),
          ],
        ),
      );

  Widget _linkButton(String text, VoidCallback onTap, {Widget? icon}) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(foregroundColor: _green, padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(0, 44)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[icon, const SizedBox(width: 6)],
          Text(text, style: _link),
        ]),
      );

  Widget _field(String label, TextField field) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
        const SizedBox(height: 8),
        field,
      ]);

  InputDecoration _decoration(String hint, {Widget? suffix}) {
    const border = OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14)), borderSide: BorderSide(color: Color(0xFFE2E8E6)));
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF6B7280)),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: const BorderSide(color: _green, width: 1.6)),
    );
  }

  /// Kartu akun yang diingat, pengganti kolom Email.
  Widget _accountCard(String email) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        decoration: BoxDecoration(color: const Color(0xFFF3FCF9), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFBFE6D8))),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF10B981), _green])),
            child: Text(email.characters.first.toUpperCase(), textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: Colors.white)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Masuk sebagai', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
              Text(email, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, height: 1.25, fontWeight: FontWeight.w700, color: C.ink)),
            ]),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () {
                    _password.clear();
                    ref.read(lastEmailProvider.notifier).forget();
                  },
            style: TextButton.styleFrom(foregroundColor: _green, padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 44)),
            child: const Text('Bukan kamu?\nGanti akun', textAlign: TextAlign.right, style: TextStyle(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w700)),
          ),
        ]),
      );

  Widget _submitButton() => Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF10B981), _green]),
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [BoxShadow(color: Color(0x40047857), blurRadius: 18, offset: Offset(0, 8))],
        ),
        child: FilledButton(
          onPressed: _busy ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            disabledForegroundColor: Colors.white,
            shadowColor: Colors.transparent,
            minimumSize: const Size(0, 54),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: Text(_busy ? 'Memuat...' : 'Masuk', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final last = ref.watch(lastEmailProvider);
    final email = last.valueOrNull;
    return Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(children: [
                const BrandLogo(size: 26),
                const SizedBox(height: 20),
                const Text('Masuk ke WarungKu Kasir', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink)),
                const SizedBox(height: 20),
                // Kosong sesaat sampai penyimpanan terbaca, supaya kolom Email tidak berkedip.
                if (last.isLoading)
                  const SizedBox(height: 70)
                else if (email != null && email.isNotEmpty)
                  _accountCard(email)
                else
                  _field('Email', TextField(controller: _email, keyboardType: TextInputType.emailAddress, autocorrect: false, decoration: _decoration('Email'))),
                const SizedBox(height: 16),
                _field(
                  'Kata Sandi',
                  TextField(
                    controller: _password,
                    obscureText: !_showPassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    onSubmitted: (_) => _submit(),
                    decoration: _decoration(
                      'Kata sandi',
                      suffix: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _linkButton(_showPassword ? 'Sembunyikan' : 'Lihat', () => setState(() => _showPassword = !_showPassword)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    InkWell(
                      onTap: () => setState(() => _remember = !_remember),
                      borderRadius: BorderRadius.circular(8),
                      child: MergeSemantics(
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Checkbox(value: _remember, activeColor: _green, visualDensity: VisualDensity.compact, onChanged: (v) => setState(() => _remember = v!)),
                          const Text('Ingat saya', style: _text),
                          const SizedBox(width: 8),
                        ]),
                      ),
                    ),
                    _linkButton('Lupa kata sandi?', _forgot),
                  ]),
                ),
                const SizedBox(height: 12),
                _submitButton(),
                const SizedBox(height: 18),
                const Divider(height: 1, color: Color(0xFFDDE5EE)),
                const SizedBox(height: 6),
                Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const Text('Belum punya akun?', style: _text),
                  _linkButton('Daftar sekarang', () => _open(registerUrl, 'Halaman pendaftaran tidak bisa dibuka.')),
                ]),
                const SizedBox(height: 4),
                Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const Text('Butuh bantuan?', style: _text),
                  _linkButton('WhatsApp', () => _whatsApp('Halo, saya butuh bantuan WarungKu Kasir.'), icon: const WhatsAppIcon(color: _green)),
                ]),
              ]),
            ),
          ),
        ),
      );
  }
}
