import 'package:get/get.dart';

import '../models/user_model.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';
import '../utils/app_snackbar.dart';
import '../utils/constants.dart';
import 'note_controller.dart';
import 'scan_controller.dart';

export '../services/auth_storage.dart';

class AuthController extends GetxController {
  AuthController({
    required this.apiService,
    AuthStorage? storage,
  }) : _storage = storage ?? GetStorageAuthStorage();

  final ApiService apiService;
  final AuthStorage _storage;

  final user = Rxn<UserModel>();
  final isLoading = false.obs;
  final errorMessage = RxnString();
  bool _isLoggingOut = false;

  bool checkSession() {
    final token = _storage.readToken();
    if (token == null || token.trim().isEmpty) {
      user.value = null;
      return false;
    }
    final storedUser = _storage.readUser();
    if (storedUser != null) {
      user.value = UserModel.fromJson(storedUser);
    }
    return true;
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final response = await apiService.login(
        email: email.trim(),
        password: password,
      );
      await _persistSession(response);
      Get.offAllNamed(AppRoutes.notes);
      return true;
    } on ApiException catch (e) {
      _handleError(e.message);
      return false;
    } catch (_) {
      _handleError('Gagal masuk ke akun. Silakan coba lagi.');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
  }) async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final response = await apiService.register(
        name: name.trim(),
        email: email.trim(),
        password: password,
      );
      await _persistSession(response);
      Get.offAllNamed(AppRoutes.notes);
      return true;
    } on ApiException catch (e) {
      _handleError(e.message);
      return false;
    } catch (_) {
      _handleError('Gagal membuat akun. Silakan coba lagi.');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> logout({bool sessionExpired = false}) async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;
    try {
      await _storage.clear();
      user.value = null;
      errorMessage.value = null;

      if (Get.isRegistered<NoteController>()) {
        await Get.delete<NoteController>();
      }
      if (Get.isRegistered<ScanController>()) {
        await Get.delete<ScanController>();
      }

      Get.offAllNamed(AppRoutes.login);

      if (sessionExpired) {
        AppSnackbar.error(
          'Sesi Berakhir',
          'Sesi berakhir, silakan masuk kembali.',
        );
      }
    } finally {
      _isLoggingOut = false;
    }
  }

  Future<void> _persistSession(AuthResponse response) async {
    await _storage.writeToken(response.token);
    await _storage.writeUser(response.user.toJson());
    user.value = response.user;
  }

  void _handleError(String message) {
    errorMessage.value = message;
    AppSnackbar.error('Gagal', message);
  }
}
