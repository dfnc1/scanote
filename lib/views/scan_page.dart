// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/scan_controller.dart';
import '../services/api_service.dart';
import '../utils/app_theme.dart';
import '../widgets/error_banner.dart';
import '../widgets/loading_view.dart';
import '../widgets/scan_source_selector.dart';
import '../widgets/scan_viewfinder.dart';

class ScanPage extends StatelessWidget {
  const ScanPage({super.key});

  ScanController _ensureScanController() {
    if (Get.isRegistered<ScanController>()) {
      return Get.find<ScanController>();
    }
    return Get.put<ScanController>(
      ScanController(apiService: Get.find<ApiService>()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _ensureScanController();
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Scan Catatan')),
      body: Obx(() {
        final isScanning = controller.isScanning.value;
        final pickedFile = controller.pickedImage.value;
        final error = controller.errorMessage.value;
        final activeSource = controller.activeSource.value;

        return Stack(
          children: [
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Posisikan catatan di dalam bingkai.',
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    Expanded(child: ScanViewfinder(pickedFile: pickedFile)),
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      ErrorBanner(message: error),
                    ],
                    const SizedBox(height: 16),
                    ScanSourceSelector(
                      activeSource: activeSource,
                      enabled: !isScanning,
                      onCameraTap: controller.pickFromCamera,
                      onGalleryTap: controller.pickFromGallery,
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: (pickedFile == null || isScanning)
                          ? null
                          : controller.scan,
                      icon: const Icon(Icons.document_scanner_outlined, size: 20),
                      label: const Text('Baca Teks'),
                    ),
                  ],
                ),
              ),
            ),
            if (isScanning)
              Positioned.fill(
                child: ColoredBox(
                  color: AppColors.background.withValues(alpha: 0.88),
                  child: const LoadingView(
                    message: 'Membaca teks dari foto...',
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}
