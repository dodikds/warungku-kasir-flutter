import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../models.dart';
import '../providers.dart';
import '../widgets/brand.dart';
import '../widgets/form.dart';
import '../widgets/region_picker.dart';
import '../widgets/verify_email.dart';

const _steps = ['Akun', 'Wilayah', 'Konfirmasi'];
const _levels = ['Provinsi', 'Kota / Kabupaten', 'Kecamatan', 'Kelurahan'];
const _levelHints = ['provinsi', 'kota', 'kecamatan', 'kelurahan'];
const _line = Color(0xFFE2E8E6);

/// Pendaftaran akun dalam tiga langkah: akun, wilayah, konfirmasi.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.referral = ''});

  /// Kode referal yang dibawa saat halaman dibuka; pengguna tidak bisa mengubahnya.
  final String referral;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterState();
}

class _RegisterState extends ConsumerState<RegisterScreen> {
  static const _fields = ['email', 'username', 'phone', 'password'];

  final _text = {for (final f in _fields) f: TextEditingController()};
  final _focus = {for (final f in _fields) f: FocusNode()};
  final _scroll = ScrollController();
  final _errors = <String, String>{};

  /// Pilihan berurutan dari provinsi; panjangnya paling banyak empat.
  final _regions = <Region>[];
  int _step = 0;
  bool _busy = false;
  bool _showPassword = false;
  bool _confirmed = false;

  String _value(String field) => field == 'password' ? _text[field]!.text : _text[field]!.text.trim();

  Map<String, String> get _account => {for (final f in _fields) f: _value(f)};

  String get _regionLabel => 'Kel ${_regions[3].name}, Kec ${_regions[2].name}, ${_regions[1].name}, Prov ${_regions[0].name}';

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  void _go(int step, {String? focus}) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _confirmed = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (focus != null) WidgetsBinding.instance.addPostFrameCallback((_) => _focus[focus]!.requestFocus());
  }

  /// Tampilkan pesan di kolomnya, lalu arahkan ke kolom salah yang pertama.
  void _showErrors(Map<String, String> errors) {
    _go(0, focus: _fields.firstWhere(errors.containsKey));
    setState(() => _errors
      ..clear()
      ..addAll(errors));
  }

  void _failed(Object e) {
    final data = e is DioException ? e.response?.data : null;
    final errors = data is Map && data['errors'] is Map ? data['errors'] as Map : const {};
    final known = {for (final f in _fields) if (errors[f] is List) f: (errors[f] as List).first.toString()};
    known.isEmpty ? _toast(Api.message(e)) : _showErrors(known);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) _failed(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _checkAccount() {
    final a = _account;
    final errors = {
      if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(a['email']!)) 'email': 'Isi email yang benar, misalnya nama@email.com.',
      if (!RegExp(r'^[A-Za-z0-9_-]{3,50}$').hasMatch(a['username']!)) 'username': 'Minimal 3 karakter: huruf, angka, garis bawah, atau garis pisah.',
      if (!RegExp(r'^[0-9]{10,15}$').hasMatch(a['phone']!)) 'phone': 'Isi 10 sampai 15 angka.',
      if (a['password']!.length < 8) 'password': 'Kata sandi minimal 8 karakter.',
    };
    if (errors.isNotEmpty) return _showErrors(errors);
    _run(() async {
      await ref.read(apiProvider).dio.post<void>('register/check', data: a);
      if (mounted) _go(1);
    });
  }

  void _checkRegion() => _regions.length < 4 ? _toast('Pilih ${_levelHints[_regions.length]} dulu.') : _go(2);

  void _submit() => _run(() async {
        final message = await ref.read(authProvider.notifier).register({
          ..._account,
          'village_code': _regions[3].code,
          if (widget.referral.isNotEmpty) 'referral_code': widget.referral,
        });
        if (message == null || !mounted) return;
        await showVerifyEmail(context, title: 'Cek email Anda', message: message, account: _value('email'), password: _value('password'));
        if (mounted) Navigator.pop(context, _value('email'));
      });

  Future<void> _pick(int level) async {
    final picked = await pickRegion(context, _levels[level], level == 0 ? '' : _regions[level - 1].code);
    if (picked == null || !mounted) return;
    // Tingkat di bawahnya tidak berlaku lagi bila induknya berganti.
    if (level < _regions.length && _regions[level].code == picked.code) return;
    setState(() => _regions
      ..removeRange(level < _regions.length ? level : _regions.length, _regions.length)
      ..add(picked));
  }

  Widget _input(String field, String label, String hint, {String? help, TextInputType? keyboard, List<TextInputFormatter>? formatters}) {
    final secret = field == 'password';
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: LabeledField(
        label,
        help: help,
        ListenableBuilder(
          listenable: _focus[field]!,
          builder: (_, child) => DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: [if (_focus[field]!.hasFocus && _errors[field] == null) const BoxShadow(color: Color(0xFFD5F5E8), spreadRadius: 4)],
            ),
            child: child,
          ),
          child: TextField(
            key: ValueKey(field),
            controller: _text[field],
            focusNode: _focus[field],
            enabled: !_busy,
            keyboardType: keyboard,
            inputFormatters: formatters,
            autocorrect: false,
            enableSuggestions: !secret,
            obscureText: secret && !_showPassword,
            textInputAction: secret ? TextInputAction.done : TextInputAction.next,
            onChanged: (_) {
              if (_errors.containsKey(field)) setState(() => _errors.remove(field));
            },
            onSubmitted: secret ? (_) => _checkAccount() : null,
            decoration: formDecoration(
              hint,
              error: _errors[field],
              suffix: secret
                  ? Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FormLink(_showPassword ? 'Sembunyikan' : 'Lihat', onTap: () => setState(() => _showPassword = !_showPassword)),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _accountStep() => [
        _input('email', 'Email', 'nama@email.com', keyboard: TextInputType.emailAddress),
        _input('username', 'Username', 'username_kamu', help: 'Dipakai untuk masuk ke aplikasi. Tanpa spasi, boleh huruf, angka, garis bawah (_), dan garis pisah (-).'),
        _input('phone', 'No. Telepon (WhatsApp)', '08xxxxxxxxxx',
            help: 'Untuk verifikasi & dukungan. Angka saja, 10 sampai 15 digit.',
            keyboard: TextInputType.phone,
            formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(15)]),
        _input('password', 'Kata Sandi', 'Minimal 8 karakter'),
        LabeledField(
          'Kode Referal',
          note: '(otomatis terisi jika ada)',
          InputDecorator(
            isEmpty: widget.referral.isEmpty,
            decoration: formDecoration('Otomatis terisi jika ada', enabled: false),
            child: widget.referral.isEmpty ? null : Text(widget.referral),
          ),
        ),
      ];

  List<Widget> _regionStep() => [
        for (final (i, label) in _levels.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: i < 3 ? 18 : 0),
            child: LabeledField(
              label,
              Semantics(
                button: true,
                enabled: i <= _regions.length,
                child: InkWell(
                  key: ValueKey(label),
                  borderRadius: BorderRadius.circular(14),
                  onTap: i <= _regions.length ? () => _pick(i) : null,
                  child: InputDecorator(
                    isEmpty: i >= _regions.length,
                    decoration: formDecoration('Ketik atau pilih ${_levelHints[i]}', enabled: i <= _regions.length),
                    child: i < _regions.length ? Text(_regions[i].name, style: const TextStyle(fontSize: 16, color: C.ink)) : null,
                  ),
                ),
              ),
            ),
          ),
      ];

  Widget _summary(String label, String value, {VoidCallback? onEdit}) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 14, 14),
        decoration: BoxDecoration(border: label == 'Email' ? null : const Border(top: BorderSide(color: _line))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: Color(0xFF64748B))),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, color: C.ink)),
            ]),
          ),
          if (onEdit != null) ...[
            const SizedBox(width: 10),
            OutlinedButton(
              key: ValueKey('ubah $label'),
              onPressed: _busy ? null : onEdit,
              style: OutlinedButton.styleFrom(
                foregroundColor: formGreen,
                backgroundColor: const Color(0xFFE7F5EF),
                side: const BorderSide(color: Color(0xFFCBE9DD)),
                padding: const EdgeInsets.symmetric(horizontal: 15),
                minimumSize: const Size(0, 38),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Ubah', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
          ],
        ]),
      );

  List<Widget> _confirmStep() => [
        DecoratedBox(
          decoration: BoxDecoration(border: Border.all(color: _line), borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            _summary('Email', _value('email'), onEdit: () => _go(0, focus: 'email')),
            _summary('Username', _value('username'), onEdit: () => _go(0, focus: 'username')),
            _summary('No. WhatsApp', _value('phone'), onEdit: () => _go(0, focus: 'phone')),
            _summary('Kata Sandi', '•' * _value('password').length, onEdit: () => _go(0, focus: 'password')),
            _summary('Wilayah', _regionLabel, onEdit: () => _go(1)),
            _summary('Kode Referal', widget.referral.isEmpty ? '-' : widget.referral),
          ]),
        ),
        const SizedBox(height: 18),
        Material(
          color: const Color(0xFFE7F5EF),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFCBE9DD))),
          clipBehavior: Clip.antiAlias,
          child: CheckboxListTile(
            value: _confirmed,
            onChanged: _busy ? null : (v) => setState(() => _confirmed = v!),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            activeColor: formGreen,
            title: const Text('Saya konfirmasi data di atas sudah benar.', style: formText),
          ),
        ),
      ];

  Widget _stepper() => Row(children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2.5,
                margin: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(color: i <= _step ? formGreen : const Color(0xFFE5E7EB), borderRadius: BorderRadius.circular(2)),
              ),
            ),
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < _step ? formGreen : const Color(0xFFE2E8F0),
              gradient: i == _step ? formGradient : null,
            ),
            child: Text('${i + 1}', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: i <= _step ? Colors.white : const Color(0xFF64748B))),
          ),
          if (i == _step)
            Padding(
              padding: const EdgeInsets.only(left: 9),
              child: Text(_steps[i], style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: C.ink)),
            ),
        ],
      ]);

  Widget _buttons() {
    final next = switch (_step) {
      0 => GradientButton('Lanjut', busy: _busy, onPressed: _checkAccount),
      1 => GradientButton('Lanjut', onPressed: _checkRegion),
      _ => GradientButton('Daftar', busy: _busy, onPressed: _confirmed ? _submit : null),
    };
    return Row(children: [
      Expanded(
        child: _step == 0
            ? const SizedBox()
            : OutlinedButton(
                onPressed: _busy ? null : () => _go(_step - 1),
                style: OutlinedButton.styleFrom(
                  foregroundColor: C.ink,
                  side: const BorderSide(color: _line),
                  minimumSize: const Size(0, 54),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Kembali', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
      ),
      const SizedBox(width: 12),
      Expanded(child: next),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle, content) = switch (_step) {
      0 => ('Data akun', 'Buat akun untuk masuk ke aplikasi.', _accountStep()),
      1 => ('Wilayah usaha', 'Pilih lokasi usahamu, dari provinsi sampai kelurahan.', _regionStep()),
      _ => ('Konfirmasi data', 'Periksa lagi, pastikan semua sudah benar sebelum mendaftar.', _confirmStep()),
    };
    return PopScope(
      // Tombol kembali mundur satu langkah dulu, supaya isian tidak hilang.
      canPop: _step == 0 && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _go(_step - 1);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.white,
          body: DecoratedBox(
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF17805E), Color(0xFF22A699)])),
            child: SafeArea(
              bottom: false,
              child: Column(children: [
                const Padding(padding: EdgeInsets.symmetric(vertical: 22), child: BrandLogo(size: 24, boxed: false)),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
                    child: SingleChildScrollView(
                      controller: _scroll,
                      child: SafeArea(
                        top: false,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Center(child: Container(width: 46, height: 4.5, decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(3)))),
                                const SizedBox(height: 24),
                                const Text('Daftar akun aplikasi kasir', style: TextStyle(fontSize: 30, height: 1.3, letterSpacing: -.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                                const SizedBox(height: 10),
                                _stepper(),
                                const SizedBox(height: 26),
                                Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                                const SizedBox(height: 6),
                                Text(subtitle, style: const TextStyle(fontSize: 14, height: 1.5, color: Color(0xFF64748B))),
                                const SizedBox(height: 18),
                                ...content,
                                const SizedBox(height: 20),
                                _buttons(),
                                const SizedBox(height: 20),
                                const Divider(height: 1, color: _line),
                                const SizedBox(height: 6),
                                Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                                  const Text('Sudah punya akun?', style: formText),
                                  FormLink('Masuk di sini', onTap: _busy ? null : () => Navigator.pop(context)),
                                ]),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
