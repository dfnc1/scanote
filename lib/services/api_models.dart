import '../models/user_model.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class AuthResponse {
  const AuthResponse({
    required this.token,
    required this.user,
  });

  final String token;
  final UserModel user;

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    final rawUser = json['user'];
    return AuthResponse(
      token: (json['token'] ?? '').toString(),
      user: rawUser is Map<String, dynamic>
          ? UserModel.fromJson(rawUser)
          : const UserModel(id: 0, name: '', email: ''),
    );
  }
}

class ScanResult {
  const ScanResult({
    required this.title,
    required this.content,
  });

  final String title;
  final String content;

  factory ScanResult.fromJson(Map<String, dynamic> json) {
    return ScanResult(
      title: (json['title'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
    );
  }
}
