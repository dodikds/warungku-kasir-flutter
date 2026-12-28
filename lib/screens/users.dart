import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../providers.dart';
import '../widgets/form.dart';

String roleName(String? role) => switch (role) { 'owner' => 'Pemilik', 'admin' => 'Admin', 'cashier' => 'Kasir', _ => '-' };

final _usersProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final res = await ref.read(apiProvider).dio.get<List<dynamic>>('users');
  return [for (final u in res.data!) Map<String, dynamic>.from(u as Map)];
});

/// Daftar pengguna toko. Hanya untuk pemilik.
class UsersScreen extends ConsumerWidget {
  const UsersScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, [Map<String, dynamic>? user]) async {
    final saved = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true, backgroundColor: Colors.white, builder: (_) => _UserForm(user));
    if (saved ?? false) ref.invalidate(_usersProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(_usersProvider);
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent, title: const Text('Kelola Pengguna', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink))),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(context, ref), backgroundColor: C.teal, foregroundColor: Colors.white, icon: const Icon(Icons.add), label: const Text('Tambah Pengguna')),
      body: users.when(
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(Api.message(e), style: formText), FormLink('Coba lagi', onTap: () => ref.invalidate(_usersProvider))])),
        data: (list) => ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, n) {
            final u = list[n];
            final active = u['is_active'] == true;
            final owner = u['role'] == 'owner';
            return Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: C.line)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: owner ? null : () => _edit(context, ref, u),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(u['name'] as String, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.ink)),
                        Text(u['email'] as String, style: formText),
                        const SizedBox(height: 4),
                        Text('${roleName(u['role'] as String?)} · ${active ? 'Aktif' : 'Nonaktif'}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: active ? formGreen : const Color(0xFFB91C1C))),
                      ]),
                    ),
                    if (!owner) const Icon(Icons.chevron_right, color: C.teal),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _UserForm extends ConsumerStatefulWidget {
  const _UserForm(this.user);

  final Map<String, dynamic>? user;

  @override
  ConsumerState<_UserForm> createState() => _UserFormState();
}

class _UserFormState extends ConsumerState<_UserForm> {
  late final _name = TextEditingController(text: widget.user?['name'] as String?);
  final _email = TextEditingController();
  final _password = TextEditingController();
  late String _role = widget.user?['role'] as String? ?? 'cashier';
  late bool _active = widget.user?['is_active'] as bool? ?? true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final user = widget.user;
    final name = _name.text.trim();
    final password = _password.text;
    final problem = name.isEmpty
        ? 'Isi nama pengguna.'
        : user == null && !_email.text.contains('@')
            ? 'Isi email yang benar.'
            : password.length < 8 && (user == null || password.isNotEmpty)
                ? 'Kata sandi minimal 8 karakter.'
                : null;
    setState(() {
      _error = problem;
      _busy = problem == null;
    });
    if (problem != null) return;
    try {
      final dio = ref.read(apiProvider).dio;
      if (user == null) {
        await dio.post<void>('users', data: {'name': name, 'email': _email.text.trim(), 'password': password, 'role': _role});
      } else {
        await dio.put<void>('users/${user['id']}', data: {'name': name, 'role': _role, 'is_active': _active, if (password.isNotEmpty) 'password': password});
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = Api.message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 20 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(user == null ? 'Tambah Pengguna' : 'Ubah Pengguna', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink)),
        if (user != null) Text(user['email'] as String, style: formText),
        const SizedBox(height: 16),
        LabeledField('Nama', TextField(key: const ValueKey('nama'), controller: _name, textCapitalization: TextCapitalization.words, decoration: formDecoration('Nama pengguna'))),
        if (user == null) ...[
          const SizedBox(height: 14),
          LabeledField('Email', TextField(key: const ValueKey('email'), controller: _email, keyboardType: TextInputType.emailAddress, autocorrect: false, decoration: formDecoration('Dipakai untuk masuk'))),
        ],
        const SizedBox(height: 14),
        LabeledField(
          user == null ? 'Kata Sandi' : 'Kata Sandi Baru',
          note: user == null ? null : '(opsional)',
          help: user == null ? null : 'Mengganti kata sandi juga mengeluarkan akun ini dari HP yang sedang memakainya.',
          TextField(key: const ValueKey('sandi'), controller: _password, obscureText: true, autocorrect: false, enableSuggestions: false, decoration: formDecoration('Minimal 8 karakter')),
        ),
        const SizedBox(height: 14),
        LabeledField(
          'Peran',
          help: _role == 'admin' ? 'Admin bisa berjualan serta mengelola produk, stok, dan pembelian.' : 'Kasir hanya bisa berjualan, tanpa melihat harga modal.',
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'cashier', label: Text('Kasir')), ButtonSegment(value: 'admin', label: Text('Admin'))],
            selected: {_role},
            onSelectionChanged: (v) => setState(() => _role = v.first),
          ),
        ),
        if (user != null) ...[
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _active,
            onChanged: (v) => setState(() => _active = v),
            title: const Text('Bisa masuk', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: const Text('Bila dimatikan, akun ini langsung dikeluarkan.'),
          ),
        ],
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Color(0xFFB91C1C)))),
        const SizedBox(height: 18),
        GradientButton('Simpan', busy: _busy, onPressed: _save),
      ]),
    );
  }
}
