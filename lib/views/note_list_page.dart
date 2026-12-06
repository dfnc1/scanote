// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/auth_controller.dart';
import '../controllers/note_controller.dart';
import '../services/api_service.dart';
import '../utils/app_theme.dart';
import '../utils/constants.dart';
import '../widgets/empty_state_card.dart';
import '../widgets/error_banner.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';
import '../widgets/note_card.dart';
import '../widgets/scanote_brand.dart';

class NoteListPage extends StatefulWidget {
  const NoteListPage({super.key});

  @override
  State<NoteListPage> createState() => _NoteListPageState();
}

class _NoteListPageState extends State<NoteListPage> {
  late final TextEditingController _searchController;
  late final NoteController _noteController;

  @override
  void initState() {
    super.initState();
    _noteController = Get.isRegistered<NoteController>()
        ? Get.find<NoteController>()
        : Get.put<NoteController>(
            NoteController(apiService: Get.find<ApiService>()),
          );
    _searchController = TextEditingController(
      text: _noteController.searchQuery.value,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _clearSearch() async {
    _searchController.clear();
    FocusScope.of(context).unfocus();
    await _noteController.clearSearch();
  }

  @override
  Widget build(BuildContext context) {
    final authController = Get.find<AuthController>();
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const ScanoteBrand(compact: true),
        actions: [
          TextButton.icon(
            onPressed: authController.logout,
            icon: const Icon(
              Icons.logout_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
            label: const Text(
              'Keluar',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Text('Catatanku', style: textTheme.headlineLarge),
                  ),
                  Obx(() {
                    if (_noteController.isLoading.value) {
                      return const SizedBox.shrink();
                    }
                    return Text(
                      '${_noteController.notes.length} dokumen',
                      style: textTheme.bodyMedium,
                    );
                  }),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Obx(() {
                final hasQuery = _noteController.searchQuery.value.isNotEmpty;
                return TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onChanged: _noteController.search,
                  decoration: InputDecoration(
                    hintText: 'Cari judul atau isi catatan',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: hasQuery
                        ? IconButton(
                            tooltip: 'Hapus pencarian',
                            onPressed: _clearSearch,
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                  ),
                );
              }),
            ),
            Expanded(
              child: Obx(() {
                if (_noteController.isLoading.value) {
                  return const LoadingView(message: 'Memuat daftar catatan...');
                }

                final error = _noteController.errorMessage.value;
                if (error != null && _noteController.notes.isEmpty) {
                  return ErrorView(
                    message: error,
                    onRetry: () => _noteController.loadNotes(),
                  );
                }

                if (_noteController.notes.isEmpty) {
                  final isSearching = _noteController.isSearching;
                  final query = _noteController.searchQuery.value.trim();
                  return RefreshIndicator(
                    color: AppColors.primary,
                    backgroundColor: AppColors.surface,
                    onRefresh: _noteController.refreshNotes,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 40,
                      ),
                      children: [
                        if (isSearching)
                          EmptyStateCard(
                            icon: Icons.search_off_rounded,
                            iconColor: AppColors.textSecondary,
                            title: 'Catatan tidak ditemukan',
                            description:
                                'Tidak ada catatan yang cocok dengan kata kunci "$query".',
                            actionIcon: Icons.restart_alt_rounded,
                            actionLabel: 'Tampilkan semua',
                            onAction: _clearSearch,
                          )
                        else
                          EmptyStateCard(
                            icon: Icons.note_add_outlined,
                            iconColor: AppColors.primary,
                            title: 'Belum ada catatan',
                            description:
                                'Pindai catatan tulisan tanganmu agar tersimpan rapi dan mudah dicari kapan saja.',
                            actionIcon: Icons.document_scanner_outlined,
                            actionLabel: 'Mulai Scan Pertama',
                            onAction: () => Get.toNamed<void>(AppRoutes.scan),
                          ),
                      ],
                    ),
                  );
                }

                return RefreshIndicator(
                  color: AppColors.primary,
                  backgroundColor: AppColors.surface,
                  onRefresh: _noteController.refreshNotes,
                  child: Column(
                    children: [
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                          child: ErrorBanner(
                            message: error,
                            onRetry: () => _noteController.loadNotes(),
                          ),
                        ),
                      Expanded(
                        child: ListView.separated(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                          itemCount: _noteController.notes.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final note = _noteController.notes[index];
                            return NoteCard(
                              note: note,
                              onTap: () => Get.toNamed<void>(
                                AppRoutes.detail,
                                arguments: note,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: ElevatedButton.icon(
          onPressed: () => Get.toNamed<void>(AppRoutes.scan),
          icon: const Icon(Icons.add_rounded, size: 22),
          label: const Text('Scan'),
        ),
      ),
    );
  }
}
