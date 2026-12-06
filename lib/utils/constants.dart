class AppConstants {
  AppConstants._();

  static const String appName = 'Scanote';
  static const String baseUrl = 'http://10.0.2.2:8080';

  static const Duration defaultTimeout = Duration(seconds: 15);
  static const Duration scanTimeout = Duration(seconds: 60);

  static const String tokenStorageKey = 'auth_token';
  static const String userStorageKey = 'auth_user';
}

class AppRoutes {
  AppRoutes._();

  static const String login = '/login';
  static const String register = '/register';
  static const String notes = '/notes';
  static const String scan = '/scan';
  static const String preview = '/preview';
  static const String detail = '/detail';
}
