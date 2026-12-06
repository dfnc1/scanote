import 'package:get/get.dart';

import '../models/note_model.dart';
import '../services/api_service.dart';
import '../utils/app_snackbar.dart';

class NoteController extends GetxController {
  NoteController({required this.apiService});

  final ApiService apiService;

  final notes = <NoteModel>[].obs;
  final isLoading = false.obs;
  final isSubmitting = false.obs;
  final errorMessage = RxnString();
  final searchQuery = ''.obs;

  Worker? _searchWorker;
  int _requestSeq = 0;

  bool get isSearching => searchQuery.value.trim().isNotEmpty;

  @override
  void onInit() {
    super.onInit();
    _searchWorker = debounce<String>(
      searchQuery,
      (value) => loadNotes(query: value),
      time: const Duration(milliseconds: 400),
    );
    loadNotes();
  }

  @override
  void onClose() {
    _searchWorker?.dispose();
    super.onClose();
  }

  void search(String query) {
    searchQuery.value = query;
  }

  Future<void> clearSearch() async {
    searchQuery.value = '';
    await loadNotes(query: '');
  }

  Future<void> loadNotes({String? query}) async {
    final seq = ++_requestSeq;
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final activeQuery = query ?? searchQuery.value;
      final fetched = await apiService.getNotes(query: activeQuery);
      if (seq != _requestSeq) return;
      notes.assignAll(fetched);
    } on ApiException catch (e) {
      if (seq != _requestSeq) return;
      errorMessage.value = e.message;
    } catch (_) {
      if (seq != _requestSeq) return;
      errorMessage.value = 'Gagal memuat daftar catatan. Silakan coba lagi.';
    } finally {
      if (seq == _requestSeq) {
        isLoading.value = false;
      }
    }
  }

  Future<void> refreshNotes() async {
    final seq = ++_requestSeq;
    errorMessage.value = null;
    try {
      final fetched = await apiService.getNotes(query: searchQuery.value);
      if (seq != _requestSeq) return;
      notes.assignAll(fetched);
    } on ApiException catch (e) {
      if (seq != _requestSeq) return;
      errorMessage.value = e.message;
      AppSnackbar.error('Gagal Memuat', e.message);
    } catch (_) {
      if (seq != _requestSeq) return;
      const msg = 'Gagal memuat ulang catatan. Periksa koneksi.';
      errorMessage.value = msg;
      AppSnackbar.error('Gagal Memuat', msg);
    }
  }

  Future<NoteModel?> addNote({
    required String title,
    required String content,
  }) async {
    isSubmitting.value = true;
    try {
      final created = await apiService.createNote(
        title: title.trim(),
        content: content.trim(),
      );
      if (isSearching) {
        await loadNotes();
      } else {
        notes.insert(0, created);
      }
      return created;
    } on ApiException catch (e) {
      AppSnackbar.error('Gagal Menyimpan', e.message);
      return null;
    } catch (_) {
      AppSnackbar.error(
        'Gagal Menyimpan',
        'Tidak dapat menyimpan catatan. Silakan coba lagi.',
      );
      return null;
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<NoteModel?> updateNote({
    required int id,
    required String title,
    required String content,
  }) async {
    isSubmitting.value = true;
    try {
      final updated = await apiService.updateNote(
        id: id,
        title: title.trim(),
        content: content.trim(),
      );
      final index = notes.indexWhere((item) => item.id == id);
      if (index != -1) {
        notes[index] = updated;
      } else {
        await loadNotes();
      }
      return updated;
    } on ApiException catch (e) {
      AppSnackbar.error('Gagal Memperbarui', e.message);
      return null;
    } catch (_) {
      AppSnackbar.error(
        'Gagal Memperbarui',
        'Tidak dapat mengubah catatan. Silakan coba lagi.',
      );
      return null;
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<bool> deleteNote(int id) async {
    isSubmitting.value = true;
    try {
      await apiService.deleteNote(id);
      notes.removeWhere((item) => item.id == id);
      return true;
    } on ApiException catch (e) {
      AppSnackbar.error('Gagal Menghapus', e.message);
      return false;
    } catch (_) {
      AppSnackbar.error(
        'Gagal Menghapus',
        'Tidak dapat menghapus catatan. Silakan coba lagi.',
      );
      return false;
    } finally {
      isSubmitting.value = false;
    }
  }

  NoteModel? findNoteById(int id) {
    for (final note in notes) {
      if (note.id == id) return note;
    }
    return null;
  }
}
