// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../utils/app_theme.dart';

class ScanSourceSelector extends StatelessWidget {
  const ScanSourceSelector({
    super.key,
    required this.activeSource,
    required this.enabled,
    required this.onCameraTap,
    required this.onGalleryTap,
  });

  final ImageSource activeSource;
  final bool enabled;
  final VoidCallback onCameraTap;
  final VoidCallback onGalleryTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SourceButton(
              icon: Icons.camera_alt_outlined,
              label: 'Kamera',
              isSelected: activeSource == ImageSource.camera,
              onTap: enabled ? onCameraTap : null,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _SourceButton(
              icon: Icons.photo_outlined,
              label: 'Galeri',
              isSelected: activeSource == ImageSource.gallery,
              onTap: enabled ? onGalleryTap : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceButton extends StatelessWidget {
  const _SourceButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = isSelected ? AppColors.primary : AppColors.textSecondary;

    return Material(
      color: isSelected ? AppColors.surfaceInput : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
