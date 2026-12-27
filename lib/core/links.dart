import 'package:url_launcher/url_launcher.dart';

import 'api.dart';

/// Nomor WhatsApp bantuan, format 62xxx tanpa tanda plus. Bisa diganti lewat --dart-define=SUPPORT_WA=62xxx.
const supportWhatsApp = String.fromEnvironment('SUPPORT_WA', defaultValue: '6281233457482');

final registerUrl = Uri.parse('$apiUrl/daftar');

Uri whatsAppUrl(String number, String message) => Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(message)}');

/// Buka di browser atau aplikasi terkait. Mengembalikan false bila gagal.
Future<bool> openLink(Uri url) async {
  try {
    return await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
