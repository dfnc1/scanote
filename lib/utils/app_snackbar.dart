// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'app_theme.dart';

class AppSnackbar {
  AppSnackbar._();

  static void error(String title, String message) {
    _show(
      title: title,
      message: message,
      colorText: AppColors.error,
      borderColor: AppColors.error,
      duration: const Duration(seconds: 3),
    );
  }

  static void success(String title, String message) {
    _show(
      title: title,
      message: message,
      colorText: AppColors.primary,
      borderColor: AppColors.border,
      duration: const Duration(seconds: 2),
    );
  }

  static void info(String title, String message) {
    _show(
      title: title,
      message: message,
      colorText: AppColors.textPrimary,
      borderColor: AppColors.border,
      duration: const Duration(seconds: 2),
    );
  }

  static void _show({
    required String title,
    required String message,
    required Color colorText,
    required Color borderColor,
    required Duration duration,
  }) {
    if (Get.overlayContext == null) return;
    Get.snackbar(
      title,
      message,
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: AppColors.surfaceInput,
      colorText: colorText,
      borderColor: borderColor,
      borderWidth: 1,
      margin: const EdgeInsets.all(16),
      duration: duration,
    );
  }
}
