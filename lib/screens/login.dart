import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api.dart';
import '../core/links.dart';
import '../core/theme.dart';
import '../providers.dart';
import '../widgets/brand.dart';
import '../widgets/form.dart';
import '../widgets/verify_email.dart';
import '../widgets/whatsapp_icon.dart';
import 'register.dart';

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
  late final StreamSubscription<List<ConnectivityResult>> _network;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Selesaikan keluar yang tertunda karena tadi tanpa internet.
    void leave() => ref.read(authProvider.notifier).finishLeaving();
    _network = Connectivity().onConnectivityChanged.listen((r) {
      if (!r.contains(ConnectivityResult.none)) leave();
    });
    _lifecycle = AppLifecycleListener(onResume: leave);
    leave();
  }

  /// Email yang diingat, atau yang diketik.
  String get _account => ref.read(lastEmailProvider).valueOrNull ?? _email.text.trim();

  @override
  void dispose() {
    _network.cancel();
    _lifecycle.dispose();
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
      if (e is DioException && e.response?.statusCode == 409 && mounted) {
        await _inUse(Api.message(e));
      } else if (e is DioException && e.response?.data is Map && (e.response!.data as Map)['code'] == 'email_unverified' && mounted) {
        await showVerifyEmail(context, title: 'Email belum diverifikasi', message: Api.message(e), account: _account, password: _password.text);
      } else {
        messenger.showSnackBar(SnackBar(content: Text(Api.message(e))));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _inUse(String message) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.phonelink_lock, size: 36, color: Color(0xFFB91C1C)),
          title: const Text('Akun sedang dipakai'),
          content: Text(message),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Mengerti'))],
        ),
      );

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open(Uri url, String failed) async {
    if (!await openLink(url) && mounted) _toast(failed);
  }

  void _whatsApp(String message) =>
      supportWhatsApp.isEmpty ? _toast('Nomor WhatsApp bantuan belum diatur.') : _open(whatsAppUrl(supportWhatsApp, message), 'WhatsApp tidak bisa dibuka.');

  /// Setelah mendaftar, kolom Email langsung terisi akun baru.
  Future<void> _register() async {
    final email = await Navigator.push(context, MaterialPageRoute<String>(builder: (_) => const RegisterScreen()));
    if (email == null || !mounted) return;
    ref.read(lastEmailProvider.notifier).forget();
    _email.text = email;
    _password.clear();
  }

  /// Kirim tautan reset ke email. Jawaban server selalu sama, jadi tidak membocorkan email yang terdaftar.
  Future<void> _forgot() async {
    final email = TextEditingController(text: _account);
    var sending = false;
    var sent = false;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setDialog) {
          Future<void> send() async {
            setDialog(() => sending = true);
            try {
              await ref.read(apiProvider).dio.post<void>('password/forgot', data: {'email': email.text.trim()});
              setDialog(() => sent = true);
            } catch (e) {
              if (mounted) _toast(Api.message(e));
            }
            setDialog(() => sending = false);
          }

          return AlertDialog(
            title: const Text('Lupa kata sandi?'),
            content: sent
                ? const Text('Jika email terdaftar, tautan untuk mengatur ulang kata sandi sudah dikirim. Cek juga folder spam.')
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Masukkan email akun Anda. Kami akan mengirim tautan untuk membuat kata sandi baru.'),
                      const SizedBox(height: 12),
                      TextField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                    ],
                  ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: Text(sent ? 'Tutup' : 'Batal')),
              if (!sent) FilledButton(onPressed: sending ? null : send, child: Text(sending ? 'Mengirim…' : 'Kirim tautan')),
            ],
          );
        },
      ),
    );
    email.dispose();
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
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF10B981), formGreen])),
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
            style: TextButton.styleFrom(foregroundColor: formGreen, padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 44)),
            child: const Text('Bukan kamu?\nGanti akun', textAlign: TextAlign.right, style: TextStyle(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w700)),
          ),
        ]),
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
                const Text('Masuk ke DeePOS', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink)),
                const SizedBox(height: 20),
                // Kosong sesaat sampai penyimpanan terbaca, supaya kolom Email tidak berkedip.
                if (last.isLoading)
                  const SizedBox(height: 70)
                else if (email != null && email.isNotEmpty)
                  _accountCard(email)
                else
                  LabeledField('Email', TextField(controller: _email, keyboardType: TextInputType.emailAddress, autocorrect: false, decoration: formDecoration('Email atau username'))),
                const SizedBox(height: 16),
                LabeledField(
                  'Kata Sandi',
                  TextField(
                    controller: _password,
                    obscureText: !_showPassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    onSubmitted: (_) => _submit(),
                    decoration: formDecoration(
                      'Kata sandi',
                      suffix: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FormLink(_showPassword ? 'Sembunyikan' : 'Lihat', onTap: () => setState(() => _showPassword = !_showPassword)),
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
                          Checkbox(value: _remember, activeColor: formGreen, visualDensity: VisualDensity.compact, onChanged: (v) => setState(() => _remember = v!)),
                          const Text('Ingat saya', style: formText),
                          const SizedBox(width: 8),
                        ]),
                      ),
                    ),
                    FormLink('Lupa kata sandi?', onTap: _forgot),
                  ]),
                ),
                const SizedBox(height: 12),
                GradientButton('Masuk', busy: _busy, onPressed: _submit),
                const SizedBox(height: 18),
                const Divider(height: 1, color: Color(0xFFDDE5EE)),
                const SizedBox(height: 6),
                Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const Text('Belum punya akun?', style: formText),
                  FormLink('Daftar sekarang', onTap: _register),
                ]),
                const SizedBox(height: 4),
                Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const Text('Butuh bantuan?', style: formText),
                  FormLink('WhatsApp', onTap: () => _whatsApp('Halo, saya butuh bantuan DeePOS.'), icon: const WhatsAppIcon(color: formGreen)),
                ]),
              ]),
            ),
          ),
        ),
      );
  }
}
