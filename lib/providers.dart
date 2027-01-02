import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import 'core/api.dart';
import 'core/dates.dart';
import 'core/db.dart';
import 'core/menu.dart';
import 'models.dart';
import 'services/overview.dart';
import 'services/sync.dart';

const _store = FlutterSecureStorage();

/// Pengenal ponsel ini, supaya satu akun hanya aktif di satu ponsel.
Future<String> deviceId() async {
  try {
    final id = await const MethodChannel('warungku/device').invokeMethod<String>('id');
    if (id != null && id.isNotEmpty) return id;
  } on MissingPluginException {
    // Selain Android: pakai pengenal acak yang tersimpan.
  } on PlatformException {
    // Sama seperti di atas.
  }
  final saved = await _store.read(key: 'device_id');
  if (saved != null) return saved;
  final id = const Uuid().v4();
  await _store.write(key: 'device_id', value: id);
  return id;
}

final dbProvider = Provider<LocalDb>((ref) => throw UnimplementedError('di-override di main()'));
final apiProvider = Provider<Api>((ref) => Api(
      () => _store.read(key: 'token'),
      () => ref.read(authProvider.notifier).expire(),
    ));
final syncProvider = Provider((ref) => SyncService(ref.read(apiProvider), ref.read(dbProvider)));
final authProvider = AsyncNotifierProvider<AuthNotifier, Profile?>(AuthNotifier.new);
final cartProvider = NotifierProvider<CartNotifier, Cart>(CartNotifier.new);

/// Naikkan untuk memuat ulang daftar produk & riwayat dari SQLite.
final revisionProvider = StateProvider((ref) => 0);
final searchProvider = StateProvider((ref) => '');
final productsProvider = FutureProvider((ref) {
  ref.watch(revisionProvider);
  return ref.watch(dbProvider).products(ref.watch(searchProvider));
});

/// Jam sekarang; di-override saat uji.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
final periodProvider = StateProvider((ref) => const Period(PeriodKind.today));

/// Ringkasan beranda dari server. Bila server tidak bisa dihubungi, dihitung dari transaksi di perangkat ini.
final overviewProvider = FutureProvider<Overview>((ref) async {
  ref.watch(revisionProvider);
  final userId = ref.watch(authProvider.select((a) => a.valueOrNull?.userId));
  final period = ref.watch(periodProvider);
  if (userId == null) throw Exception('Sesi berakhir.');
  final who = ref.read(authProvider).valueOrNull!;
  final now = ref.read(clockProvider)();
  final (from, to) = period.resolve(now);
  try {
    final res = await ref.read(apiProvider).dio.get<Map<String, dynamic>>('dashboard/overview', queryParameters: {'from': isoDate(from), 'to': isoDate(to)});
    return Overview.fromJson(res.data!, period: period, from: from, to: to, at: now);
  } on DioException catch (e) {
    // Mulai dari data tertua yang dipakai: periode pembanding, minggu lalu, atau grafik 7 hari.
    final days = dayCount(from, to);
    final rows = await ref.read(dbProvider).salesSince(who, addDays(from, -(days > 7 ? days : 7)));
    return Overview.fromJson(localOverview(rows, from, to, now), period: period, from: from, to: to, at: now, offlineReason: Api.message(e));
  }
});

/// Transaksi di perangkat ini yang belum sampai ke server.
final unsentProvider = FutureProvider<int>((ref) async {
  ref.watch(revisionProvider);
  final who = ref.watch(authProvider).valueOrNull;
  return who == null ? 0 : ref.watch(dbProvider).queuedCount(who);
});

/// Nilai true selama sinkronisasi berjalan.
final syncingProvider = NotifierProvider<SyncController, bool>(SyncController.new);

class SyncController extends Notifier<bool> {
  @override
  bool build() => false;

  /// Mengembalikan pesan untuk ditampilkan, atau null bila tidak ada yang perlu disampaikan.
  Future<String?> run({bool quiet = false}) async {
    if (state) return null;
    state = true;
    try {
      await ref.read(authProvider.notifier).refreshProfile();
      final who = ref.read(authProvider).valueOrNull;
      if (who == null) return null;
      final rejected = await ref.read(syncProvider).run(who);
      if (ref.read(logoProvider).hasError) ref.invalidate(logoProvider);
      ref.read(revisionProvider.notifier).state++;
      if (rejected > 0) return '$rejected transaksi ditolak server. Lihat Penjualan.';
      return quiet ? null : 'Sinkron selesai.';
    } catch (e) {
      return quiet ? null : Api.message(e);
    } finally {
      state = false;
    }
  }
}

/// Pilihan tampilan beranda, tersimpan di perangkat.
class HomePrefs {
  const HomePrefs({this.full = true, this.shortcuts = const ['produk', 'pelanggan', 'qris'], this.pinned = const ['pelanggan', 'qris']});

  final bool full;
  final List<String> shortcuts;

  /// Menu yang disematkan di menu samping.
  final List<String> pinned;
}

final homePrefsProvider = AsyncNotifierProvider<HomePrefsNotifier, HomePrefs>(HomePrefsNotifier.new);

class HomePrefsNotifier extends AsyncNotifier<HomePrefs> {
  @override
  Future<HomePrefs> build() async {
    final saved = await _store.read(key: 'home_prefs');
    if (saved == null) return const HomePrefs();
    final j = jsonDecode(saved) as Map<String, dynamic>;
    return HomePrefs(
      full: j['full'] as bool,
      shortcuts: List<String>.from(j['shortcuts'] as List),
      // Belum ada di simpanan versi lama.
      pinned: j['pinned'] is List ? List<String>.from(j['pinned'] as List) : const HomePrefs().pinned,
    );
  }

  Future<void> save({bool? full, List<String>? shortcuts, List<String>? pinned}) async {
    final old = state.valueOrNull ?? const HomePrefs();
    final next = HomePrefs(full: full ?? old.full, shortcuts: shortcuts ?? old.shortcuts, pinned: pinned ?? old.pinned);
    state = AsyncData(next);
    await _store.write(key: 'home_prefs', value: jsonEncode({'full': next.full, 'shortcuts': next.shortcuts, 'pinned': next.pinned}));
  }
}

/// Email akun terakhir yang keluar dengan "Ingat saya" dicentang, untuk halaman masuk.
final lastEmailProvider = AsyncNotifierProvider.autoDispose<LastEmail, String?>(LastEmail.new);

class LastEmail extends AutoDisposeAsyncNotifier<String?> {
  @override
  Future<String?> build() => _store.read(key: 'last_email');

  Future<void> forget() async {
    state = const AsyncData(null);
    await _store.delete(key: 'last_email');
  }
}

/// Wilayah satu tingkat di bawah kode induknya; kosong untuk daftar provinsi.
final regionsProvider = FutureProvider.family<List<Region>, String>((ref, parent) async {
  final res = await ref.read(apiProvider).dio.get<Map<String, dynamic>>('regions', queryParameters: {if (parent.isNotEmpty) 'parent': parent});
  return [for (final r in res.data!['data'] as List) Region(r['code'] as String, r['name'] as String)];
});

/// Menu yang boleh dilihat akun yang sedang masuk.
final menusProvider = Provider<List<MenuEntry>>((ref) {
  final admin = ref.watch(authProvider.select((a) => a.valueOrNull?.isPlatformAdmin ?? false));
  return [for (final m in menus) if (admin || !m.platform) m];
});

/// Logo toko untuk struk; disimpan di perangkat supaya tetap tercetak tanpa internet. Null bila toko tidak punya logo.
final logoProvider = FutureProvider<Uint8List?>((ref) async {
  final name = ref.watch(authProvider.select((a) => a.valueOrNull?.tenant['logo'] as String?));
  if (name == null) return null;
  final saved = await _store.read(key: 'logo');
  if (saved != null && saved.startsWith('$name|')) return base64Decode(saved.substring(name.length + 1));
  final res = await ref.read(apiProvider).dio.get<List<int>>('settings/logo', options: Options(responseType: ResponseType.bytes));
  final logo = Uint8List.fromList(res.data!);
  await _store.write(key: 'logo', value: '$name|${base64Encode(logo)}');
  return logo;
});

class AuthNotifier extends AsyncNotifier<Profile?> {
  @override
  Future<Profile?> build() async {
    // "Ingat saya" tidak dicentang: sesi hanya berlaku sampai aplikasi ditutup.
    if (await _store.read(key: 'remember') == '0') {
      await _leaveLater(await _store.read(key: 'token'));
      await _store.delete(key: 'token');
      await _store.delete(key: 'profile');
      return null;
    }
    // Dibaca dari penyimpanan lokal supaya bisa dibuka tanpa internet.
    final token = await _store.read(key: 'token');
    final saved = await _store.read(key: 'profile');
    if (token == null || saved == null) return null;
    return Profile.fromJson(jsonDecode(saved) as Map<String, dynamic>);
  }

  Future<void> login(String email, String password, {bool remember = true}) async {
    final res = await ref.read(apiProvider).dio.post<Map<String, dynamic>>('login', data: {'email': email, 'password': password, 'device_name': 'mobile', 'device_id': await deviceId()});
    await _start(res.data!, remember: remember);
  }

  /// Buat akun baru. Mengembalikan pesan server bila emailnya harus diverifikasi dulu; null bila langsung masuk.
  Future<String?> register(Map<String, String> form) async {
    final res = await ref.read(apiProvider).dio.post<Map<String, dynamic>>('register', data: {...form, 'device_name': 'mobile', 'device_id': await deviceId()});
    if (res.data!['code'] == 'email_unverified') return res.data!['message'] as String;
    await _start(res.data!, remember: true);
    return null;
  }

  /// Kirim ulang email verifikasi; mengembalikan pesan server.
  Future<String> resendVerification(String account, String password) async {
    final res = await ref.read(apiProvider).dio.post<Map<String, dynamic>>('register/resend', data: {'email': account, 'password': password});
    return res.data!['message'] as String;
  }

  Future<void> _start(Map<String, dynamic> data, {required bool remember}) async {
    if (data['tenant'] == null) throw Exception('Akun ini tidak terhubung ke toko.');
    await _store.write(key: 'remember', value: remember ? '1' : '0');
    await _store.delete(key: 'last_email');
    // Server sudah mengakhiri sesi lama ponsel ini saat masuk.
    await _store.delete(key: 'leaving');
    await _store.write(key: 'token', value: data['token'] as String);
    final profile = Profile.fromJson(data);
    final db = ref.read(dbProvider);
    await db.clearProducts();
    await _save(profile);
    try {
      await ref.read(syncProvider).run(profile);
    } catch (_) {
      // Katalog bisa ditarik lagi lewat tombol sinkron.
    }
    ref.read(revisionProvider.notifier).state++;
  }

  Future<void> refreshProfile() async {
    final res = await ref.read(apiProvider).dio.get<Map<String, dynamic>>('me', options: Options(headers: {'X-Device-Id': await deviceId()}));
    await _save(Profile.fromJson(res.data!));
  }

  /// Simpan pengaturan toko ke server, lalu pakai jawabannya di seluruh aplikasi.
  Future<void> saveShop(Map<String, Object?> form) async {
    final res = await ref.read(apiProvider).dio.put<Map<String, dynamic>>('settings', data: form);
    final who = state.valueOrNull;
    if (who != null) await _save(Profile(who.user, res.data!));
  }

  /// Data toko terbaru dari server, misalnya masa aktif setelah tagihan lunas.
  Future<void> updateTenant(Map<String, dynamic> tenant) async {
    final who = state.valueOrNull;
    if (who != null) await _save(Profile(who.user, tenant));
  }

  Future<void> _save(Profile p) async {
    await _store.write(key: 'profile', value: jsonEncode(p.toJson()));
    state = AsyncData(p);
  }

  Future<void> logout() async {
    await _leaveLater(await _store.read(key: 'token'));
    await finishLeaving();
    await expire();
  }

  Future<void> _leaveLater(String? token) async {
    if (token != null) await _store.write(key: 'leaving', value: token);
  }

  /// Beri tahu server bahwa sesi lama sudah ditutup, supaya akunnya bisa dipakai di ponsel lain.
  /// Bila server tidak terjangkau, tokennya disimpan dan dicoba lagi dari halaman masuk.
  Future<void> finishLeaving() async {
    final token = await _store.read(key: 'leaving');
    if (token == null) return;
    try {
      await ref.read(apiProvider).dio.post<void>('logout', options: Options(headers: {'Authorization': 'Bearer $token'}));
    } on DioException catch (e) {
      if (e.response?.statusCode != 401) return;
    }
    if (await _store.read(key: 'leaving') == token) await _store.delete(key: 'leaving');
  }

  /// Hapus sesi. Antrean transaksi tetap tersimpan.
  Future<void> expire() async {
    final email = state.valueOrNull?.user['email'] as String?;
    if (email != null && await _store.read(key: 'remember') != '0') await _store.write(key: 'last_email', value: email);
    await _store.delete(key: 'token');
    await _store.delete(key: 'profile');
    ref.read(cartProvider.notifier).clear();
    state = const AsyncData(null);
  }
}

class CartNotifier extends Notifier<Cart> {
  @override
  Cart build() => const Cart();

  void add(Product p) {
    final i = state.lines.indexWhere((l) => l.product.id == p.id);
    final lines = [...state.lines];
    if (i < 0) {
      lines.add(CartLine(p, 1));
    } else {
      lines[i] = lines[i].copyWith(qty: lines[i].qty + 1);
    }
    state = Cart(lines: lines, discount: state.discount);
  }

  void setQty(int productId, int qty) => state = Cart(discount: state.discount, lines: [
        for (final l in state.lines)
          if (l.product.id != productId) l else if (qty > 0) l.copyWith(qty: qty),
      ]);

  void setDiscount(int value) => state = Cart(lines: state.lines, discount: value < 0 ? 0 : value);

  void clear() => state = const Cart();

  /// Simpan ke antrean lokal; pengiriman ke server dilakukan SyncService.
  Future<Map<String, dynamic>> checkout(Profile who, String method, int paid) async {
    final cart = state;
    final total = cart.total(who.taxPercent);
    if (cart.lines.isEmpty) throw Exception('Keranjang kosong.');
    if (!who.isActive) throw Exception('Masa aktif habis. Perpanjang lewat web, lalu sinkronkan.');
    if (paid < total || (method != 'cash' && paid != total)) throw Exception('Nominal bayar tidak sesuai.');

    final now = DateTime.now();
    final uuid = const Uuid().v4();
    final payload = <String, dynamic>{
      'client_uuid': uuid,
      'sold_at': now.toUtc().toIso8601String(),
      'discount': cart.orderDiscount,
      'tax_percent': who.taxPercent,
      'items': [
        for (final l in cart.lines) {'product_id': l.product.id, 'qty': l.qty, 'price': l.product.price, 'discount': l.discount},
      ],
      'payments': [
        {'method': method, 'amount': paid},
      ],
    };
    final receipt = <String, dynamic>{
      'uuid': uuid,
      'shop': who.shopName,
      'address': who.tenant['address'],
      'phone': who.tenant['phone'],
      'footer': who.tenant['receipt_footer'],
      'width': who.receiptWidth,
      'date': now.toString().substring(0, 16),
      'items': [
        for (final l in cart.lines) {'name': l.product.name, 'qty': l.qty, 'price': l.product.price, 'total': l.total},
      ],
      'discount': cart.orderDiscount,
      'tax': cart.tax(who.taxPercent),
      'total': total,
      'paid': paid,
      'change': paid - total,
    };
    await ref.read(dbProvider).saveSale(who, payload, receipt);
    clear();
    ref.read(revisionProvider.notifier).state++;
    return receipt;
  }
}
