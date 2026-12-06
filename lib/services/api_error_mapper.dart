import 'package:dio/dio.dart';

import 'api_models.dart';

ApiException mapDioException(DioException e) {
  if (e.type == DioExceptionType.connectionTimeout ||
      e.type == DioExceptionType.sendTimeout ||
      e.type == DioExceptionType.receiveTimeout ||
      e.type == DioExceptionType.connectionError) {
    return const ApiException(
      'Tidak dapat terhubung ke server. Periksa koneksi.',
    );
  }

  final statusCode = e.response?.statusCode;
  final serverMessage = _extractServerError(e.response?.data);

  if (statusCode == 401) {
    if (e.requestOptions.path == '/api/auth/login') {
      return ApiException(
        serverMessage ?? 'Email atau password salah.',
        statusCode: statusCode,
      );
    }
    return const ApiException(
      'Sesi berakhir, silakan masuk kembali.',
      statusCode: 401,
    );
  }
  if (statusCode == 409) {
    return ApiException(
      serverMessage ?? 'Email sudah terdaftar.',
      statusCode: 409,
    );
  }
  if (statusCode == 413) {
    return ApiException(
      serverMessage ?? 'Ukuran foto maksimal 5 MB.',
      statusCode: 413,
    );
  }
  if (statusCode == 415) {
    return ApiException(
      serverMessage ?? 'Format foto harus JPEG atau PNG.',
      statusCode: 415,
    );
  }
  if (statusCode == 429) {
    return ApiException(
      serverMessage ?? 'Layanan AI sedang sibuk, coba lagi nanti.',
      statusCode: 429,
    );
  }
  if (statusCode == 502 || statusCode == 504) {
    return ApiException(
      serverMessage ?? 'Gagal membaca foto, coba lagi.',
      statusCode: statusCode,
    );
  }
  if (statusCode != null && statusCode >= 500) {
    return ApiException(
      'Server sedang bermasalah. Coba lagi nanti.',
      statusCode: statusCode,
    );
  }

  return ApiException(
    serverMessage ?? 'Terjadi kesalahan. Silakan coba lagi.',
    statusCode: statusCode,
  );
}

String? _extractServerError(dynamic data) {
  if (data is Map<String, dynamic>) {
    final value = data['error'];
    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }
  }
  return null;
}
