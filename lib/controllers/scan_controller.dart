import 'dart:io';

import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api_service.dart';
import '../services/image_service.dart';
import '../utils/app_snackbar.dart';
import '../utils/constants.dart';

typedef ImagePickFn = Future<File?> Function(ImageSource source);
typedef ImageCompressFn = Future<File> Function(File file);

class ScanController extends GetxController {
  ScanController({
    required this.apiService,
    ImagePickFn? imagePicker,
    ImageCompressFn? imageCompressor,
  })  : _imagePicker = imagePicker ?? ImageService.pick,
        _imageCompressor = imageCompressor ?? ImageService.compress;

  final ApiService apiService;
  final ImagePickFn _imagePicker;
  final ImageCompressFn _imageCompressor;

  final pickedImage = Rxn<File>();
  final isScanning = false.obs;
  final errorMessage = RxnString();
  final activeSource = ImageSource.camera.obs;

  Future<void> pickFromCamera() => _pick(ImageSource.camera);

  Future<void> pickFromGallery() => _pick(ImageSource.gallery);

  Future<void> _pick(ImageSource source) async {
    activeSource.value = source;
    errorMessage.value = null;
    try {
      final file = await _imagePicker(source);
      if (file != null) {
        pickedImage.value = file;
      }
    } catch (_) {
      final msg = source == ImageSource.camera
          ? 'Gagal membuka kamera. Periksa izin kamera perangkat.'
          : 'Gagal membuka galeri. Silakan coba lagi.';
      errorMessage.value = msg;
      AppSnackbar.error('Gagal Memindai', msg);
    }
  }

  Future<bool> scan() async {
    final image = pickedImage.value;
    if (image == null) {
      errorMessage.value = 'Pilih atau potret foto catatan terlebih dahulu.';
      return false;
    }

    isScanning.value = true;
    errorMessage.value = null;
    File? compressed;
    try {
      compressed = await _imageCompressor(image);
      final result = await apiService.scanImage(compressed);

      final isEmptyResult =
          result.title.trim().isEmpty && result.content.trim().isEmpty;

      final warning = isEmptyResult
          ? 'Teks tidak terbaca. Coba foto ulang dengan pencahayaan lebih baik.'
          : null;

      await Get.toNamed<void>(
        AppRoutes.preview,
        arguments: {
          'title': result.title,
          'content': result.content,
          'emptyWarning': warning,
        },
      );
      return true;
    } on ApiException catch (e) {
      errorMessage.value = e.message;
      AppSnackbar.error('Gagal Memindai', e.message);
      return false;
    } catch (_) {
      const msg = 'Gagal membaca foto, coba lagi.';
      errorMessage.value = msg;
      AppSnackbar.error('Gagal Memindai', msg);
      return false;
    } finally {
      if (compressed != null && compressed.path != image.path) {
        try {
          if (await compressed.exists()) {
            await compressed.delete();
          }
        } catch (_) {}
      }
      isScanning.value = false;
    }
  }

  void clearScan() {
    pickedImage.value = null;
    errorMessage.value = null;
  }
}
