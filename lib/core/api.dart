import 'package:dio/dio.dart';

const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://192.168.1.10:8000');

class Api {
  Api(Future<String?> Function() token, void Function() onUnauthorized)
      : dio = Dio(BaseOptions(
          baseUrl: '$apiUrl/api/',
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 30),
          headers: {'Accept': 'application/json'},
        )) {
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final t = await token();
        // Keluar yang tertunda membawa token lamanya sendiri.
        if (t != null && options.headers['Authorization'] == null) options.headers['Authorization'] = 'Bearer $t';
        handler.next(options);
      },
      onError: (e, handler) {
        if (e.response?.statusCode == 401 && !const ['login', 'logout'].contains(e.requestOptions.path)) onUnauthorized();
        handler.next(e);
      },
    ));
  }

  final Dio dio;

  static String message(Object error) {
    if (error is! DioException) return error.toString();
    final data = error.response?.data;
    if (data is Map) {
      final errors = data['errors'];
      if (errors is Map && errors.isNotEmpty) return (errors.values.first as List).first.toString();
      if (data['message'] != null) return data['message'].toString();
    }
    return error.response == null ? 'Tidak bisa terhubung ke server.' : 'Terjadi kesalahan server.';
  }
}
