// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'controllers/auth_controller.dart';
import 'controllers/note_controller.dart';
import 'controllers/scan_controller.dart';
import 'services/api_service.dart';
import 'utils/app_theme.dart';
import 'utils/constants.dart';
import 'views/login_page.dart';
import 'views/note_detail_page.dart';
import 'views/note_list_page.dart';
import 'views/preview_page.dart';
import 'views/register_page.dart';
import 'views/scan_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GetStorage.init();

  final apiService = DioApiService(
    onUnauthorized: () {
      if (Get.isRegistered<AuthController>()) {
        Get.find<AuthController>().logout(sessionExpired: true);
      }
    },
  );
  Get.put<ApiService>(apiService, permanent: true);

  final authController = Get.put<AuthController>(
    AuthController(apiService: apiService),
    permanent: true,
  );
  final hasSession = authController.checkSession();

  runApp(
    ScanoteApp(
      initialRoute: hasSession ? AppRoutes.notes : AppRoutes.login,
    ),
  );
}

class ScanoteApp extends StatelessWidget {
  const ScanoteApp({
    super.key,
    this.initialRoute,
    this.apiService,
    this.authStorage,
  });

  final String? initialRoute;
  final ApiService? apiService;
  final AuthStorage? authStorage;

  Bindings _noteBinding() => BindingsBuilder<void>(() {
        if (!Get.isRegistered<NoteController>()) {
          Get.put<NoteController>(
            NoteController(apiService: Get.find<ApiService>()),
          );
        }
      });

  Bindings _scanBinding() => BindingsBuilder<void>(() {
        if (!Get.isRegistered<ScanController>()) {
          Get.put<ScanController>(
            ScanController(apiService: Get.find<ApiService>()),
          );
        }
      });

  @override
  Widget build(BuildContext context) {
    final resolvedApi = Get.isRegistered<ApiService>()
        ? Get.find<ApiService>()
        : Get.put<ApiService>(
            apiService ?? DioApiService(),
            permanent: true,
          );

    final authController = Get.isRegistered<AuthController>()
        ? Get.find<AuthController>()
        : Get.put<AuthController>(
            AuthController(
              apiService: resolvedApi,
              storage: authStorage,
            ),
            permanent: true,
          );

    final startRoute = initialRoute ??
        (authController.checkSession() ? AppRoutes.notes : AppRoutes.login);

    return GetMaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      initialRoute: startRoute,
      getPages: [
        GetPage(name: AppRoutes.login, page: () => const LoginPage()),
        GetPage(name: AppRoutes.register, page: () => const RegisterPage()),
        GetPage(
          name: AppRoutes.notes,
          page: () => const NoteListPage(),
          binding: _noteBinding(),
        ),
        GetPage(
          name: AppRoutes.scan,
          page: () => const ScanPage(),
          binding: _scanBinding(),
        ),
        GetPage(
          name: AppRoutes.preview,
          page: () => const PreviewPage(),
          binding: _noteBinding(),
        ),
        GetPage(
          name: AppRoutes.detail,
          page: () => const NoteDetailPage(),
          binding: _noteBinding(),
        ),
      ],
    );
  }
}
