// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/auth_controller.dart';
import '../utils/app_theme.dart';
import '../utils/constants.dart';
import '../utils/validators.dart';
import '../widgets/error_banner.dart';
import '../widgets/password_field.dart';
import '../widgets/primary_loading_button.dart';
import '../widgets/scanote_brand.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  AuthController get _authController => Get.find<AuthController>();

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await _authController.register(
      name: _nameController.text,
      email: _emailController.text,
      password: _passwordController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ScanoteBrand(showTagline: true),
                const SizedBox(height: 28),
                Container(
                  width: 32,
                  height: 3,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Text('Buat Akun', style: textTheme.headlineLarge),
                const SizedBox(height: 8),
                Text(
                  'Satu tempat untuk semua catatanmu.',
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                Text('Nama lengkap', style: textTheme.labelLarge),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  validator: Validators.validateName,
                  decoration: const InputDecoration(
                    hintText: 'Nama lengkap kamu',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Email', style: textTheme.labelLarge),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  validator: Validators.validateEmail,
                  decoration: const InputDecoration(
                    hintText: 'nama@email.com',
                    prefixIcon: Icon(Icons.mail_outline_rounded),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Password', style: textTheme.labelLarge),
                const SizedBox(height: 8),
                PasswordField(
                  controller: _passwordController,
                  hintText: 'Minimal 8 karakter',
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: Validators.validatePassword,
                ),
                const SizedBox(height: 16),
                Text('Konfirmasi password', style: textTheme.labelLarge),
                const SizedBox(height: 8),
                PasswordField(
                  controller: _confirmPasswordController,
                  hintText: 'Ulangi password',
                  showTooltip: 'Tampilkan konfirmasi password',
                  hideTooltip: 'Sembunyikan konfirmasi password',
                  validator: (value) => Validators.validateConfirmPassword(
                    value,
                    _passwordController.text,
                  ),
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 20),
                Obx(() {
                  final error = _authController.errorMessage.value;
                  if (error == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: ErrorBanner(message: error),
                  );
                }),
                Obx(
                  () => PrimaryLoadingButton(
                    label: 'Daftar',
                    icon: Icons.arrow_forward_rounded,
                    isLoading: _authController.isLoading.value,
                    onPressed: _submit,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Sudah punya akun?',
                      style: textTheme.bodyMedium,
                    ),
                    TextButton(
                      onPressed: () {
                        _authController.errorMessage.value = null;
                        if (Navigator.of(context).canPop()) {
                          Get.back<void>();
                        } else {
                          Get.offNamed<void>(AppRoutes.login);
                        }
                      },
                      child: const Text('Masuk'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
