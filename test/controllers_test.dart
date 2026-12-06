import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:scanote/controllers/auth_controller.dart';
import 'package:scanote/controllers/note_controller.dart';
import 'package:scanote/controllers/scan_controller.dart';
import 'package:scanote/models/note_model.dart';
import 'package:scanote/models/user_model.dart';
import 'package:scanote/services/api_service.dart';

class _MemoryAuthStorage implements AuthStorage {
  String? token;
  Map<String, dynamic>? user;

  @override
  String? readToken() => token;

  @override
  Future<void> writeToken(String value) async => token = value;

  @override
  Map<String, dynamic>? readUser() => user;

  @override
  Future<void> writeUser(Map<String, dynamic> userJson) async =>
      user = userJson;

  @override
  Future<void> clear() async {
    token = null;
    user = null;
  }
}

class _StubApiService implements ApiService {
  Future<List<NoteModel>> Function(String? query)? onGetNotes;
  Future<NoteModel> Function(String title, String content)? onCreateNote;
  Future<NoteModel> Function(int id, String title, String content)? onUpdateNote;
  Future<void> Function(int id)? onDeleteNote;
  Future<AuthResponse> Function(String email, String password)? onLogin;
  Future<ScanResult> Function(File imageFile)? onScan;

  @override
  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    if (onLogin != null) return onLogin!(email, password);
    return const AuthResponse(
      token: 'jwt-token',
      user: UserModel(id: 1, name: 'Rani', email: 'rani@mail.com'),
    );
  }

  @override
  Future<AuthResponse> register({
    required String name,
    required String email,
    required String password,
  }) async {
    return AuthResponse(
      token: 'jwt-token',
      user: UserModel(id: 1, name: name, email: email),
    );
  }

  @override
  Future<List<NoteModel>> getNotes({String? query}) async {
    if (onGetNotes != null) return onGetNotes!(query);
    return const [];
  }

  @override
  Future<NoteModel> createNote({
    required String title,
    required String content,
  }) async {
    if (onCreateNote != null) return onCreateNote!(title, content);
    return NoteModel(
      id: 10,
      title: title,
      content: content,
      createdAt: DateTime(2026, 12, 6),
    );
  }

  @override
  Future<NoteModel> updateNote({
    required int id,
    required String title,
    required String content,
  }) async {
    if (onUpdateNote != null) return onUpdateNote!(id, title, content);
    return NoteModel(
      id: id,
      title: title,
      content: content,
      createdAt: DateTime(2026, 12, 6),
    );
  }

  @override
  Future<void> deleteNote(int id) async {
    if (onDeleteNote != null) return onDeleteNote!(id);
  }

  @override
  Future<ScanResult> scanImage(File imageFile) async {
    if (onScan != null) return onScan!(imageFile);
    return const ScanResult(title: 'Judul', content: 'Isi');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Get.testMode = true;
  });

  tearDown(Get.reset);

  group('AuthController', () {
    test('checkSession membaca token dan user tersimpan', () {
      final storage = _MemoryAuthStorage()
        ..token = 'abc'
        ..user = {'id': 1, 'name': 'Rani', 'email': 'rani@mail.com'};
      final controller = AuthController(
        apiService: _StubApiService(),
        storage: storage,
      );

      expect(controller.checkSession(), isTrue);
      expect(controller.user.value?.email, 'rani@mail.com');

      storage.token = '   ';
      expect(controller.checkSession(), isFalse);
      expect(controller.user.value, isNull);
    });

    test('login gagal menyimpan errorMessage tanpa mengubah storage', () async {
      final storage = _MemoryAuthStorage();
      final api = _StubApiService()
        ..onLogin = (_, _) async =>
            throw const ApiException('Email atau password salah.', statusCode: 401);
      final controller = AuthController(apiService: api, storage: storage);

      final ok = await controller.login(
        email: 'rani@mail.com',
        password: 'salahpassword',
      );
      expect(ok, isFalse);
      expect(controller.errorMessage.value, 'Email atau password salah.');
      expect(storage.readToken(), isNull);
    });

    test('logout menghapus sesi serta NoteController dan ScanController', () async {
      final storage = _MemoryAuthStorage()..token = 'abc';
      final api = _StubApiService();
      Get.put<NoteController>(NoteController(apiService: api));
      Get.put<ScanController>(ScanController(apiService: api));
      final controller = AuthController(apiService: api, storage: storage);

      await controller.logout(sessionExpired: true);

      expect(storage.readToken(), isNull);
      expect(Get.isRegistered<NoteController>(), isFalse);
      expect(Get.isRegistered<ScanController>(), isFalse);
    });
  });

  group('NoteController', () {
    test('mengabaikan respons pencarian lama yang datang belakangan', () async {
      final slowCompleter = Completer<List<NoteModel>>();
      final fastCompleter = Completer<List<NoteModel>>();
      var calls = 0;

      final api = _StubApiService()
        ..onGetNotes = (query) {
          calls++;
          if (calls == 1) return slowCompleter.future;
          return fastCompleter.future;
        };

      final controller = NoteController(apiService: api);
      final first = controller.loadNotes(query: 'lama');
      final second = controller.loadNotes(query: '');

      final freshNote = NoteModel(
        id: 2,
        title: 'Semua Catatan',
        content: 'Terbaru',
        createdAt: DateTime(2026, 12, 6),
      );
      fastCompleter.complete([freshNote]);
      await second;

      slowCompleter.complete([
        NoteModel(
          id: 1,
          title: 'Hasil Lama',
          content: 'Basi',
          createdAt: DateTime(2026, 12, 5),
        ),
      ]);
      await first;

      expect(controller.notes.length, 1);
      expect(controller.notes.first.id, 2);
      expect(controller.isLoading.value, isFalse);
    });

    test('addNote menyisipkan langsung di awal tanpa getNotes ulang saat tidak mencari', () async {
      var getNotesCalls = 0;
      final api = _StubApiService()
        ..onGetNotes = (_) async {
          getNotesCalls++;
          return const [];
        };

      final controller = NoteController(apiService: api);
      final created = await controller.addNote(
        title: 'Catatan Baru',
        content: 'Isi baru',
      );

      expect(created, isNotNull);
      expect(getNotesCalls, 0);
      expect(controller.notes.length, 1);
      expect(controller.notes.first.title, 'Catatan Baru');
    });
  });

  group('ScanController', () {
    test('menghapus file hasil kompresi sementara setelah scan selesai atau gagal', () async {
      final tempDir = await Directory.systemTemp.createTemp('scan_ctrl_test_');
      final original = File('${tempDir.path}${Platform.pathSeparator}orig.jpg');
      final compressed =
          File('${tempDir.path}${Platform.pathSeparator}compressed.jpg');
      await original.writeAsBytes([1, 2, 3]);
      await compressed.writeAsBytes([4, 5, 6]);

      try {
        final api = _StubApiService()
          ..onScan = (_) async =>
              throw const ApiException('Layanan AI sedang sibuk.', statusCode: 429);

        final controller = ScanController(
          apiService: api,
          imageCompressor: (_) async => compressed,
        );
        controller.pickedImage.value = original;

        final ok = await controller.scan();
        expect(ok, isFalse);
        expect(controller.errorMessage.value, 'Layanan AI sedang sibuk.');
        expect(await compressed.exists(), isFalse);
        expect(await original.exists(), isTrue);
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}
