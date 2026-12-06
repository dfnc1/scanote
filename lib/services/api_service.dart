import 'dart:io';

import 'package:dio/dio.dart';
import 'package:get_storage/get_storage.dart';

import '../models/note_model.dart';
import '../utils/constants.dart';
import 'api_error_mapper.dart';
import 'api_models.dart';

export 'api_models.dart';

abstract class ApiService {
  Future<AuthResponse> register({
    required String name,
    required String email,
    required String password,
  });

  Future<AuthResponse> login({
    required String email,
    required String password,
  });

  Future<ScanResult> scanImage(File imageFile);

  Future<List<NoteModel>> getNotes({String? query});

  Future<NoteModel> getNoteById(int id);

  Future<NoteModel> createNote({
    required String title,
    required String content,
  });

  Future<NoteModel> updateNote({
    required int id,
    required String title,
    required String content,
  });

  Future<void> deleteNote(int id);
}

ApiService createApiService({void Function()? onUnauthorized}) {
  return DioApiService(onUnauthorized: onUnauthorized);
}

class DioApiService implements ApiService {
  DioApiService({
    Dio? dio,
    GetStorage? storage,
    String? Function()? tokenReader,
    this.onUnauthorized,
  })  : _tokenReader = _buildTokenReader(
          storage: storage,
          tokenReader: tokenReader,
        ),
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConstants.baseUrl,
                connectTimeout: AppConstants.defaultTimeout,
                receiveTimeout: AppConstants.defaultTimeout,
                sendTimeout: AppConstants.defaultTimeout,
                headers: {'Accept': 'application/json'},
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final isAuthRoute = options.path.startsWith('/api/auth/');
          if (!isAuthRoute) {
            final token = _tokenReader();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
        onError: (error, handler) {
          final isAuthRoute = error.requestOptions.path.startsWith('/api/auth/');
          if (error.response?.statusCode == 401 && !isAuthRoute) {
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  final Dio _dio;
  final String? Function() _tokenReader;
  final void Function()? onUnauthorized;

  static String? Function() _buildTokenReader({
    GetStorage? storage,
    String? Function()? tokenReader,
  }) {
    if (tokenReader != null) return tokenReader;
    final box = storage ?? GetStorage();
    return () => box.read<String>(AppConstants.tokenStorageKey);
  }

  @override
  Future<AuthResponse> register({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/auth/register',
        data: {'name': name, 'email': email, 'password': password},
      );
      return AuthResponse.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  @override
  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/auth/login',
        data: {'email': email, 'password': password},
      );
      return AuthResponse.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  @override
  Future<ScanResult> scanImage(File imageFile) async {
    try {
      final fileName = imageFile.path.split(RegExp(r'[\\/]')).last;
      final formData = FormData.fromMap({
        'image': await MultipartFile.fromFile(
          imageFile.path,
          filename: fileName,
          contentType: _detectImageMediaType(fileName),
        ),
      });

      final response = await _dio.post<Map<String, dynamic>>(
        '/api/scan',
        data: formData,
        options: Options(
          sendTimeout: AppConstants.scanTimeout,
          receiveTimeout: AppConstants.scanTimeout,
        ),
      );
      return ScanResult.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  DioMediaType _detectImageMediaType(String fileName) {
    if (fileName.toLowerCase().endsWith('.png')) {
      return DioMediaType('image', 'png');
    }
    return DioMediaType('image', 'jpeg');
  }

  @override
  Future<List<NoteModel>> getNotes({String? query}) async {
    try {
      final trimmed = query?.trim() ?? '';
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/notes',
        queryParameters: trimmed.isNotEmpty ? {'q': trimmed} : null,
      );
      final rawNotes = response.data?['notes'];
      if (rawNotes is! List) return const [];
      return rawNotes
          .whereType<Map<String, dynamic>>()
          .map(NoteModel.fromJson)
          .toList();
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  @override
  Future<NoteModel> getNoteById(int id) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/api/notes/$id');
      return NoteModel.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  @override
  Future<NoteModel> createNote({
    required String title,
    required String content,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/notes',
        data: {'title': title, 'content': content},
      );
      return NoteModel.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  @override
  Future<NoteModel> updateNote({
    required int id,
    required String title,
    required String content,
  }) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        '/api/notes/$id',
        data: {'title': title, 'content': content},
      );
      return NoteModel.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  @override
  Future<void> deleteNote(int id) async {
    try {
      await _dio.delete<Map<String, dynamic>>('/api/notes/$id');
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }
}
