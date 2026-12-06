import 'package:get_storage/get_storage.dart';

import '../utils/constants.dart';

abstract class AuthStorage {
  String? readToken();
  Future<void> writeToken(String token);
  Map<String, dynamic>? readUser();
  Future<void> writeUser(Map<String, dynamic> userJson);
  Future<void> clear();
}

class GetStorageAuthStorage implements AuthStorage {
  GetStorageAuthStorage([GetStorage? box]) : _box = box ?? GetStorage();

  final GetStorage _box;

  @override
  String? readToken() => _box.read<String>(AppConstants.tokenStorageKey);

  @override
  Future<void> writeToken(String token) =>
      _box.write(AppConstants.tokenStorageKey, token);

  @override
  Map<String, dynamic>? readUser() {
    final raw = _box.read<dynamic>(AppConstants.userStorageKey);
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  @override
  Future<void> writeUser(Map<String, dynamic> userJson) =>
      _box.write(AppConstants.userStorageKey, userJson);

  @override
  Future<void> clear() async {
    await _box.remove(AppConstants.tokenStorageKey);
    await _box.remove(AppConstants.userStorageKey);
  }
}
