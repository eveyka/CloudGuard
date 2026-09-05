import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/auth_service.dart';
import '../services/lock_service.dart';
import 'package:personalcloud/utils/app_theme.dart';
import 'scale_tap.dart';

class EnhancedDialog {
  // Modern Password Entry Dialog
  static Future<String?> showPasswordDialog({
    required BuildContext context,
    required String title,
    String subtitle = 'Enter your PIN to continue',
    String hint = 'PIN',
    bool showForgotPassword = false,
    VoidCallback? onForgotPassword,
    String? expectedPassword,
    bool allowBiometrics = true,
  }) {
    final controller = TextEditingController();
    bool obscureText = true;

    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final primaryColor = Theme.of(context).colorScheme.primary;
        final secondaryColor = Theme.of(context).colorScheme.secondary;
        final isCute = AppTheme.isCuteTheme(AppTheme.themeNotifier.value);
        final buttonTextColor = isCute ? const Color(0xFF13151B) : Colors.white;

        return StatefulBuilder(
          builder: (context, setState) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            elevation: 12,
            backgroundColor: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 400),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                color: Theme.of(context).cardColor,
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.4),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Lock Icon
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: primaryColor.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.lock_outline_rounded,
                      color: primaryColor,
                      size: 36,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Title
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),

                  // Subtitle
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.white70 : Colors.black54,
                      height: 1.4,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),

                  // Password Field
                  TextField(
                    controller: controller,
                    obscureText: obscureText,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: hint,
                      labelStyle: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
                      hintText: 'Enter your PIN',
                      hintStyle: TextStyle(color: isDark ? Colors.white38 : Colors.black38),
                      prefixIcon: Icon(
                        Icons.vpn_key_rounded,
                        color: primaryColor,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscureText ? Icons.visibility_off : Icons.visibility,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                        onPressed: () {
                          setState(() {
                            obscureText = !obscureText;
                          });
                        },
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: primaryColor,
                          width: 2,
                        ),
                      ),
                      filled: true,
                      fillColor: (isDark ? Colors.white : Colors.black87).withOpacity(0.05),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                    ),
                    onSubmitted: (value) {
                      if (value.trim().isNotEmpty) {
                        Navigator.pop(context, value.trim());
                      }
                    },
                  ),

                  // Forgot Password Link
                  if (showForgotPassword) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          Navigator.pop(context);
                          onForgotPassword?.call();
                        },
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 0),
                          padding: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 8,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Forgot PIN?',
                          style: TextStyle(
                            fontSize: 13,
                            color: primaryColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (allowBiometrics) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final success = await LockService().authenticateWithSystem(
                            reason: 'Authenticate to unlock $title',
                          );
                          if (success && context.mounted) {
                            HapticFeedback.mediumImpact();
                            Navigator.pop(
                              context,
                              expectedPassword ?? '__BIOMETRIC_SUCCESS__',
                            );
                          }
                        },
                        icon: Icon(
                          Icons.fingerprint_rounded,
                          color: primaryColor,
                          size: 22,
                        ),
                        label: Text(
                          'Unlock with Biometrics',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: primaryColor,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(color: primaryColor.withOpacity(0.35)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),

                  // Buttons
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.pop(context),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
                            ),
                          ),
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                primaryColor,
                                secondaryColor,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: primaryColor.withOpacity(0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: () {
                              if (controller.text.trim().isNotEmpty) {
                                Navigator.pop(context, controller.text.trim());
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              'Unlock',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: buttonTextColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Modern Set Category Password Dialog
  static Future<String?> showSetPasswordDialog({
    required BuildContext context,
    String? currentPassword,
  }) {
    final currentPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    bool obscureCurrentPassword = true;
    bool obscureNewPassword = true;
    bool isCurrentPasswordVerified =
        currentPassword == null || currentPassword.isEmpty;
    String? errorMessage;

    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          elevation: 12,
          backgroundColor: Colors.transparent,
          child: Container(
            constraints: BoxConstraints(maxWidth: 400),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              color: Theme.of(context).cardColor, // Premium dark card
              border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.4),
                  blurRadius: 20,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            padding: EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Shield Icon
                Container(
                  padding: EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.purple.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.shield_outlined,
                    color: Colors.purpleAccent,
                    size: 36,
                  ),
                ),
                SizedBox(height: 24),

                // Title
                Text(
                  !isCurrentPasswordVerified
                      ? 'Verify Current PIN'
                      : (currentPassword != null && currentPassword.isNotEmpty
                            ? 'Update PIN'
                            : 'Set New PIN'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 8),

                // Subtitle
                Text(
                  !isCurrentPasswordVerified
                      ? 'Enter your current PIN to continue'
                      : (currentPassword != null && currentPassword.isNotEmpty
                            ? 'Enter a new PIN or leave empty to remove'
                            : 'Enter a numeric PIN for this category'),
                  style: TextStyle(
                    fontSize: 14,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 28),

                // Current Password Field (if not verified yet)
                if (!isCurrentPasswordVerified) ...[
                  TextField(
                    controller: currentPasswordController,
                    obscureText: obscureCurrentPassword,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                    decoration: InputDecoration(
                      labelText: 'Current PIN',
                      labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
                      hintText: 'Enter current PIN',
                      hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38)),
                      prefixIcon: Icon(
                        Icons.lock_outline_rounded,
                        color: Colors.purpleAccent,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscureCurrentPassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                        ),
                        onPressed: () {
                          setState(() {
                            obscureCurrentPassword = !obscureCurrentPassword;
                          });
                        },
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: Colors.purpleAccent,
                          width: 2,
                        ),
                      ),
                      filled: true,
                      fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                    ),
                  ),
                  if (errorMessage != null) ...[
                    SizedBox(height: 12),
                    Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.withOpacity(0.2)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: Colors.red.shade400,
                            size: 18,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              errorMessage!,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.red.shade400,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ] else ...[
                  // New Password Field (after verification)
                  TextField(
                    controller: newPasswordController,
                    obscureText: obscureNewPassword,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                    decoration: InputDecoration(
                      labelText: 'New PIN',
                      labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
                      hintText: 'Leave empty to remove PIN',
                      hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38)),
                      prefixIcon: Icon(
                        Icons.lock_outline_rounded,
                        color: Colors.purpleAccent,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscureNewPassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                        ),
                        onPressed: () {
                          setState(() {
                            obscureNewPassword = !obscureNewPassword;
                          });
                        },
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: Colors.purpleAccent,
                          width: 2,
                        ),
                      ),
                      filled: true,
                      fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                    ),
                    onSubmitted: (value) {
                      Navigator.pop(context, value.trim());
                    },
                  ),
                  SizedBox(height: 12),

                  // Info Text
                  Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.purple.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.purple.withOpacity(0.2)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: Colors.purpleAccent,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'PIN will be required to access this category',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.purpleAccent,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: 24),

                // Buttons
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                          ),
                        ),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.purple.shade400,
                              Colors.purple.shade700,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.purple.withOpacity(0.4),
                              blurRadius: 8,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed: () {
                            if (!isCurrentPasswordVerified) {
                              // Verify current password
                              if (currentPasswordController.text.trim() ==
                                  currentPassword) {
                                setState(() {
                                  isCurrentPasswordVerified = true;
                                  errorMessage = null;
                                });
                              } else {
                                setState(() {
                                  errorMessage = 'Incorrect PIN';
                                });
                              }
                            } else {
                              // Save new password
                              Navigator.pop(
                                context,
                                newPasswordController.text.trim(),
                              );
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            padding: EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            isCurrentPasswordVerified ? 'Save' : 'Verify',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            ),
                          ),
                        ),
                      ),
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

  // Modern File Name Dialog
  static Future<String?> showFileNameDialog({
    required BuildContext context,
    String defaultName = '',
    String title = 'Enter File Name',
    String hint = 'File name',
  }) {
    final controller = TextEditingController(text: defaultName);

    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        elevation: 12,
        backgroundColor: Colors.transparent,
        child: Container(
          constraints: BoxConstraints(maxWidth: 400),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            color: Theme.of(context).cardColor, // Dark premium color
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
            boxShadow: [
              BoxShadow(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                blurRadius: 20,
                offset: Offset(0, 10),
              ),
            ],
          ),
          padding: EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // File Icon
              Container(
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.insert_drive_file_outlined,
                  color: Colors.greenAccent,
                  size: 36,
                ),
              ),
              SizedBox(height: 24),

              // Title
              Text(
                title,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 8),

              // Subtitle
              Text(
                'Choose a name for your file',
                style: TextStyle(
                  fontSize: 14,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 28),

              // File Name Field
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                decoration: InputDecoration(
                  labelText: 'File Name',
                  labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                  hintText: hint,
                  hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                  prefixIcon: Icon(
                    Icons.text_fields_rounded,
                    color: Colors.green.shade400,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: Colors.green.shade400,
                      width: 2,
                    ),
                  ),
                  filled: true,
                  fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                ),
                onSubmitted: (value) {
                  if (value.trim().isNotEmpty) {
                    Navigator.pop(context, value.trim());
                  }
                },
              ),
              SizedBox(height: 24),

              // Buttons
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1),
                          ),
                        ),
                      ),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.green.shade500,
                            Colors.green.shade700,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.green.withOpacity(0.3),
                            blurRadius: 8,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        onPressed: () {
                          if (controller.text.trim().isNotEmpty) {
                            Navigator.pop(context, controller.text.trim());
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          padding: EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          'Upload',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Premium Delete Confirmation Dialog ───────────────────────────────────
  static Future<bool?> showDeleteConfirmation({
    required BuildContext context,
    required String title,
    required String message,
    String confirmText = 'Delete',
    String cancelText = 'Cancel',
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        elevation: 0,
        backgroundColor: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 350),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: Theme.of(context).cardColor,
            border: Border.all(
              color: (isDark ? Colors.white : Colors.black87).withValues(alpha: 0.08),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Refined Layered Trash Icon
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.red.withValues(alpha: 0.1),
                  border: Border.all(
                    color: Colors.red.withValues(alpha: 0.22),
                    width: 1.5,
                  ),
                ),
                child: Center(
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Colors.red.shade400, Colors.red.shade600],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Title
              Text(
                title,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.2,
                  color: isDark ? Colors.white : Colors.black87,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              // Message
              Text(
                message,
                style: TextStyle(
                  fontSize: 13.5,
                  color: isDark ? Colors.white60 : Colors.black54,
                  height: 1.45,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),

              // Trash info badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: isDark ? 0.12 : 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: isDark ? 0.28 : 0.22),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.restore_from_trash_rounded,
                      color: isDark ? Colors.amber.shade400 : Colors.amber.shade800,
                      size: 15,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'You can restore it from Trash',
                        style: TextStyle(
                          color: isDark ? Colors.amber.shade300 : Colors.amber.shade900,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // Buttons
              Row(
                children: [
                  Expanded(
                    child: ScaleTap(
                      onTap: () => Navigator.pop(context, false),
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark ? Colors.white12 : Colors.black12,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          cancelText,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ScaleTap(
                      onTap: () => Navigator.pop(context, true),
                      child: Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.red.shade500, Colors.red.shade700],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.red.withValues(alpha: 0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.delete_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                confirmText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }


  // ─── Premium Rename Dialog ──────────────────────────────────────────────────
  static Future<String?> showRenameDialog({
    required BuildContext context,
    required String currentName,
    String title = 'Rename',
    String hint = 'Enter new name',
  }) {
    final controller = TextEditingController(text: currentName);
    // Select all text so user can quickly clear
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: currentName.length,
    );

    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black87,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        elevation: 0,
        backgroundColor: Colors.transparent,
        child: Container(
          constraints: BoxConstraints(maxWidth: 400),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            color: Theme.of(context).cardColor,
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
            boxShadow: [
              BoxShadow(
                color: Colors.orange.withValues(alpha: 0.2),
                blurRadius: 40,
                offset: Offset(0, 20),
              ),
            ],
          ),
          padding: EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.orange.shade400,
                          Colors.deepOrange.shade500,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.orange.withValues(alpha: 0.4),
                          blurRadius: 14,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.edit_rounded,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      size: 24,
                    ),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Give it a new name',
                          style: TextStyle(fontSize: 12, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 24),

              // Input field
              TextField(
                controller: controller,
                autofocus: true,
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                decoration: InputDecoration(
                  labelText: 'New Name',
                  labelStyle: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                    fontSize: 13,
                  ),
                  hintText: hint,
                  hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                  prefixIcon: Icon(
                    Icons.label_outline,
                    color: Colors.orangeAccent,
                    size: 20,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.12),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.12),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: Colors.orangeAccent,
                      width: 1.5,
                    ),
                  ),
                  filled: true,
                  fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.06),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                ),
                onSubmitted: (value) {
                  if (value.trim().isNotEmpty) {
                    Navigator.pop(context, value.trim());
                  }
                },
              ),

              SizedBox(height: 24),

              // Buttons
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: EdgeInsets.symmetric(vertical: 15),
                        decoration: BoxDecoration(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.12),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        if (controller.text.trim().isNotEmpty) {
                          Navigator.pop(context, controller.text.trim());
                        }
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(vertical: 15),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.orange.shade400,
                              Colors.deepOrange.shade500,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.orange.withValues(alpha: 0.4),
                              blurRadius: 12,
                              offset: Offset(0, 6),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.check_rounded,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                              size: 17,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Rename',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Modern Numeric Password Dialog (for Hidden Folder)
  static Future<String?> showNumericPasswordDialog({
    required BuildContext context,
    required String title,
    String subtitle = 'Enter numeric PIN to continue',
    bool isCreating = false,
    bool showForgotPin = false,
    VoidCallback? onForgotPin,
    String? correctPin,
    int? pinLength,
    bool allowBiometrics = true,
  }) {
    final controller = TextEditingController();
    bool obscureText = true;

    final int dotCount = (correctPin != null && correctPin.isNotEmpty)
        ? correctPin.length
        : (pinLength ?? 4);

    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final primaryColor = Theme.of(context).colorScheme.primary;
          final secondaryColor = Theme.of(context).colorScheme.secondary;
          final isCute = AppTheme.isCuteTheme(AppTheme.themeNotifier.value);
          final buttonTextColor = isCute ? const Color(0xFF13151B) : Colors.white;

          return Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            elevation: 12,
            backgroundColor: Colors.transparent,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Main Dialog Container
                Container(
                  constraints: const BoxConstraints(maxWidth: 380),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    color: Theme.of(context).cardColor,
                    border: Border.all(
                      color: isDark ? Colors.white10 : Colors.black12,
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: primaryColor.withOpacity(isDark ? 0.25 : 0.1),
                        blurRadius: 30,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 12),
                      // Key Illustration
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 90,
                            height: 90,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: primaryColor.withOpacity(0.12),
                              border: Border.all(
                                color: primaryColor.withOpacity(0.25),
                                width: 1.5,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.shield_rounded,
                            color: primaryColor,
                            size: 68,
                          ),
                          Icon(
                            Icons.vpn_key_rounded,
                            color: buttonTextColor,
                            size: 28,
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Title
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),

                      // Subtitle
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),

                      // Custom Dot PIN Input Box with transparent TextField overlay
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                            decoration: BoxDecoration(
                              color: primaryColor.withOpacity(0.06),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: primaryColor.withOpacity(0.35),
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                // Dots/Digits indicators
                                Expanded(
                                  child: Center(
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: List.generate(dotCount, (index) {
                                        final text = controller.text;
                                        final hasInput = text.length > index;
                                        final double dotMargin = dotCount <= 4 ? 12 : 8;
                                        final double dotSize = dotCount <= 4 ? 12 : 10;

                                        if (hasInput) {
                                          if (obscureText) {
                                            return Container(
                                              margin: EdgeInsets.symmetric(horizontal: dotMargin),
                                              width: dotSize,
                                              height: dotSize,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: primaryColor,
                                              ),
                                            );
                                          } else {
                                            return Padding(
                                              padding: EdgeInsets.symmetric(horizontal: dotMargin),
                                              child: Text(
                                                text[index],
                                                style: TextStyle(
                                                  fontSize: dotCount <= 4 ? 22 : 18,
                                                  fontWeight: FontWeight.bold,
                                                  color: isDark ? Colors.white : Colors.black87,
                                                ),
                                              ),
                                            );
                                          }
                                        } else {
                                          return Container(
                                            margin: EdgeInsets.symmetric(horizontal: dotMargin),
                                            width: dotSize - 2,
                                            height: dotSize - 2,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: isDark ? Colors.white24 : Colors.black26,
                                            ),
                                          );
                                        }
                                      }),
                                    ),
                                  ),
                                ),
                                // Eye toggle icon
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      obscureText = !obscureText;
                                    });
                                  },
                                  child: Icon(
                                    obscureText
                                        ? Icons.visibility_off_rounded
                                        : Icons.visibility_rounded,
                                    color: isDark ? Colors.white38 : Colors.black38,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Hidden overlay TextField capturing key inputs
                          Positioned.fill(
                            child: Opacity(
                              opacity: 0.0,
                              child: TextField(
                                controller: controller,
                                keyboardType: TextInputType.number,
                                maxLength: dotCount,
                                autofocus: true,
                                decoration: const InputDecoration(
                                  counterText: '',
                                  border: InputBorder.none,
                                ),
                                style: const TextStyle(fontSize: 1),
                                onChanged: (val) {
                                  final clean = val.replaceAll(RegExp(r'[^0-9]'), '');
                                  if (clean != val) {
                                    controller.text = clean;
                                    controller.selection = TextSelection.fromPosition(
                                      TextPosition(offset: clean.length),
                                    );
                                  }
                                  setState(() {});

                                  // Auto unlock when correct PIN is entered!
                                  if (!isCreating && correctPin != null && correctPin.isNotEmpty) {
                                    if (clean.length == correctPin.length) {
                                      if (clean == correctPin) {
                                        HapticFeedback.mediumImpact();
                                        Navigator.pop(context, clean);
                                      } else {
                                        HapticFeedback.vibrate();
                                        Future.delayed(const Duration(milliseconds: 250), () {
                                          if (context.mounted) {
                                            controller.clear();
                                            setState(() {});
                                            showErrorSnackbar(context, 'Incorrect PIN');
                                          }
                                        });
                                      }
                                    }
                                  } else if (!isCreating && (correctPin == null || correctPin.isEmpty) && clean.length == dotCount) {
                                    HapticFeedback.lightImpact();
                                    Navigator.pop(context, clean);
                                  }
                                },
                                onSubmitted: (value) {
                                  final pin = value.trim();
                                  if (pin.isNotEmpty && pin.length == dotCount) {
                                    if (correctPin != null && correctPin.isNotEmpty && pin != correctPin) {
                                      showErrorSnackbar(context, 'Incorrect PIN');
                                    } else {
                                      Navigator.pop(context, pin);
                                    }
                                  }
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Info box
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: primaryColor.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: primaryColor.withOpacity(0.18),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: primaryColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isCreating
                                    ? 'PIN must be $dotCount digits (numbers only)'
                                    : 'Enter your $dotCount-digit PIN to access hidden files securely',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.white70 : Colors.black87,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Forgot PIN
                      if (showForgotPin && !isCreating)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {
                              Navigator.pop(context);
                              onForgotPin?.call();
                            },
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            ),
                            child: Text(
                              'Forgot PIN?',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: primaryColor,
                                decoration: TextDecoration.underline,
                                decorationColor: primaryColor,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      if (!isCreating && allowBiometrics) ...[
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final success = await LockService().authenticateWithSystem(
                                reason: 'Authenticate to unlock $title',
                              );
                              if (success && context.mounted) {
                                HapticFeedback.mediumImpact();
                                Navigator.pop(
                                  context,
                                  correctPin ?? '__BIOMETRIC_SUCCESS__',
                                );
                              }
                            },
                            icon: Icon(
                              Icons.fingerprint_rounded,
                              color: primaryColor,
                              size: 20,
                            ),
                            label: Text(
                              'Unlock with Biometrics',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: primaryColor,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              side: BorderSide(color: primaryColor.withOpacity(0.35)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Cancel / Unlock buttons
                      Row(
                        children: [
                          Expanded(
                            child: ScaleTap(
                              onTap: () => Navigator.pop(context),
                              child: Container(
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                decoration: BoxDecoration(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark ? Colors.white24 : Colors.black26,
                                    width: 1.2,
                                  ),
                                ),
                                child: Text(
                                  'Cancel',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ScaleTap(
                              onTap: () {
                                final pin = controller.text.trim();
                                if (pin.isNotEmpty && pin.length == dotCount) {
                                  if (correctPin != null && correctPin.isNotEmpty && pin != correctPin) {
                                    showErrorSnackbar(context, 'Incorrect PIN');
                                  } else {
                                    Navigator.pop(context, pin);
                                  }
                                } else {
                                  showErrorSnackbar(context, 'PIN must be $dotCount digits');
                                }
                              },
                              child: Container(
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  gradient: LinearGradient(
                                    colors: [primaryColor, secondaryColor],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: primaryColor.withOpacity(0.35),
                                      blurRadius: 8,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (!isCreating) ...[
                                      Icon(
                                        Icons.lock_open_rounded,
                                        color: buttonTextColor,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Text(
                                      isCreating ? 'Create' : 'Unlock',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: buttonTextColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Top Right Close Button
                Positioned(
                  top: -8,
                  right: -8,
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Theme.of(context).cardColor,
                        border: Border.all(
                          color: isDark ? Colors.white10 : Colors.black12,
                          width: 1.2,
                        ),
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        color: isDark ? Colors.white70 : Colors.black54,
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static Future<bool?> showSetupUniqueIdAndPasswordDialog({
    required BuildContext context,
    required bool requirePassword,
  }) {
    final uniqueIdController = TextEditingController();
    final passwordController = TextEditingController();
    bool obscurePassword = true;
    bool isLoading = false;
    String? errorMessage;
    final formKey = GlobalKey<FormState>();

    return showDialog<bool>(
      context: context,
      barrierDismissible: false, // Force them to explicitly dismiss via buttons
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          elevation: 12,
          backgroundColor: Colors.transparent,
          child: Container(
            constraints: BoxConstraints(maxWidth: 400),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              color: Theme.of(context).cardColor, // Premium dark card
              border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.4),
                  blurRadius: 20,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            padding: EdgeInsets.all(24),
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Shield Icon
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withOpacity(0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.shield_rounded,
                          color: Theme.of(context).colorScheme.primary,
                          size: 32,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Title
                    Text(
                      'Direct Login Setup',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),

                    // Subtitle
                    Text(
                      requirePassword
                          ? 'Set up a Unique ID and Password to enable fast, direct login without Google.'
                          : 'Set up your Unique ID and optional password to log in using a username.',
                      style: TextStyle(
                        fontSize: 13,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                        height: 1.4,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),

                    if (errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.redAccent.withOpacity(0.3)),
                        ),
                        child: Text(
                          errorMessage!,
                          style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Email Address Field (Read-only reference)
                    Text(
                      'Email Address',
                      style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      initialValue: AuthService().currentUser?.email ?? '',
                      readOnly: true,
                      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45), fontSize: 14),
                      decoration: InputDecoration(
                        prefixIcon: Icon(Icons.email_outlined, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26), size: 20),
                        filled: true,
                        fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.02),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04)),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Unique ID Field
                    Text(
                      'Unique ID',
                      style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: uniqueIdController,
                      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                      enabled: !isLoading,
                      decoration: InputDecoration(
                        hintText: 'e.g. rohan.dev',
                        hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
                        prefixIcon: Icon(Icons.alternate_email_rounded, color: Theme.of(context).colorScheme.primary),
                        filled: true,
                        fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Please enter a Unique ID';
                        }
                        final idRegex = RegExp(r'^[a-zA-Z0-9_\.]+$');
                        if (!idRegex.hasMatch(val.trim())) {
                          return 'Only alphanumeric, dots, and underscores';
                        }
                        if (val.trim().length < 3) {
                          return 'Must be at least 3 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Password Field
                    Text(
                      requirePassword ? 'Password' : 'Password (Optional to Update)',
                      style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: passwordController,
                      obscureText: obscurePassword,
                      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                      enabled: !isLoading,
                      decoration: InputDecoration(
                        hintText: requirePassword ? 'Minimum 6 characters' : 'Leave blank to keep current',
                        hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
                        prefixIcon: Icon(Icons.lock_outline_rounded, color: Theme.of(context).colorScheme.primary),
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                          ),
                          onPressed: () {
                            setState(() {
                              obscurePassword = !obscurePassword;
                            });
                          },
                        ),
                        filled: true,
                        fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      validator: (val) {
                        if (val == null || val.isEmpty) {
                          if (requirePassword) {
                            return 'Please enter a password';
                          }
                          return null;
                        }
                        if (val.length < 6) {
                          return 'Password must be at least 6 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: isLoading ? null : () => Navigator.pop(context, false),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1)),
                              ),
                            ),
                            child: Text(
                              'Later',
                              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54), fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Theme.of(context).colorScheme.primary,
                                  Theme.of(context).colorScheme.secondary,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: Theme.of(context).colorScheme.primary.withOpacity(0.35),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ElevatedButton(
                              onPressed: isLoading
                                  ? null
                                  : () async {
                                      if (formKey.currentState!.validate()) {
                                        setState(() {
                                          isLoading = true;
                                          errorMessage = null;
                                        });
                                        try {
                                          final authService = AuthService();
                                          await authService.setupUniqueIdAndPassword(
                                            uniqueIdController.text.trim(),
                                            passwordController.text.isNotEmpty
                                                ? passwordController.text
                                                : null,
                                          );
                                          if (context.mounted) {
                                            Navigator.pop(context, true);
                                          }
                                        } catch (e) {
                                          setState(() {
                                            isLoading = false;
                                            errorMessage = e.toString().replaceAll(RegExp(r'\[.*?\]'), '').trim();
                                          });
                                        }
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: isLoading
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        valueColor: AlwaysStoppedAnimation<Color>(
                                          AppTheme.isCuteTheme(AppTheme.themeNotifier.value)
                                              ? const Color(0xFF13151B)
                                              : Colors.white,
                                        ),
                                      ),
                                    )
                                  : Text(
                                      'Submit',
                                      style: TextStyle(
                                        color: AppTheme.isCuteTheme(AppTheme.themeNotifier.value)
                                            ? const Color(0xFF13151B)
                                            : Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static OverlayEntry? _activeNotificationEntry;

  static void dismissNotification() {
    if (_activeNotificationEntry != null) {
      try {
        _activeNotificationEntry!.remove();
      } catch (_) {}
      _activeNotificationEntry = null;
    }
  }

  static void showNotification(BuildContext context, String message, {bool isError = false, bool isPersistent = false}) {
    dismissNotification();

    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).padding.top + 75,
        right: 16,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.8,
          ),
          child: SlidingNotification(
            message: message,
            isError: isError,
            isPersistent: isPersistent,
            onDismissed: () {
              try {
                entry.remove();
              } catch (_) {}
              if (_activeNotificationEntry == entry) {
                _activeNotificationEntry = null;
              }
            },
          ),
        ),
      ),
    );

    _activeNotificationEntry = entry;
    overlay.insert(entry);
  }

  // Success Snackbar
  static void showSuccessSnackbar(BuildContext context, String message) {
    showNotification(context, message, isError: false);
  }

  // Error Snackbar
  static void showErrorSnackbar(BuildContext context, String message) {
    showNotification(context, message, isError: true);
  }
}

// Global Sliding Notification Widget
class SlidingNotification extends StatefulWidget {
  final String message;
  final bool isError;
  final bool isPersistent;
  final VoidCallback onDismissed;

  const SlidingNotification({
    super.key,
    required this.message,
    this.isError = false,
    this.isPersistent = false,
    required this.onDismissed,
  });

  @override
  State<SlidingNotification> createState() => _SlidingNotificationState();
}

class _SlidingNotificationState extends State<SlidingNotification>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _offsetAnimation;
  Timer? _dismissTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 350),
    );

    _offsetAnimation = Tween<Offset>(
      begin: Offset(1.5, 0.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ));

    _controller.forward();

    if (!widget.isPersistent) {
      _dismissTimer = Timer(Duration(milliseconds: 2500), () {
        _dismiss();
      });
    }
  }

  void _dismiss() async {
    if (!mounted) return;
    await _controller.reverse();
    widget.onDismissed();
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  IconData _getIcon() {
    if (widget.isError) return Icons.error_outline_rounded;
    final msg = widget.message.toLowerCase();
    if (msg.contains('added') || msg.contains('starred') || msg.contains('important') || msg.contains('favorite')) {
      return Icons.star_rounded;
    }
    if (msg.contains('removed') || msg.contains('unstarred')) {
      return Icons.star_border_rounded;
    }
    if (msg.contains('renamed') || msg.contains('updated') || msg.contains('edit')) {
      return Icons.edit_rounded;
    }
    if (msg.contains('trash') || msg.contains('delete')) {
      return Icons.delete_outline_rounded;
    }
    if (msg.contains('archive')) {
      return Icons.archive_outlined;
    }
    if (msg.contains('download')) {
      return Icons.download_done_rounded;
    }
    if (msg.contains('pin') || msg.contains('lock')) {
      return Icons.lock_outline_rounded;
    }
    return Icons.check_circle_outline_rounded;
  }

  Color _getIconColor() {
    if (widget.isError) return (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87);
    final msg = widget.message.toLowerCase();
    if (msg.contains('added') || msg.contains('starred') || msg.contains('removed') || msg.contains('unstarred') || msg.contains('important') || msg.contains('favorite')) {
      return Colors.amber;
    }
    return Theme.of(context).colorScheme.primary;
  }

  Widget _buildIconOrSpinner() {
    final msg = widget.message.toLowerCase();
    if (msg.contains('downloading')) {
      return SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(Theme.of(context).colorScheme.primary),
        ),
      );
    }
    return Icon(
      _getIcon(),
      color: _getIconColor(),
      size: 20,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _offsetAnimation,
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isError
                ? Color(0xFFD32F2F).withValues(alpha: 0.95)
                : Theme.of(context).cardColor.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: widget.isError
                  ? Colors.redAccent.withValues(alpha: 0.5)
                  : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.12),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildIconOrSpinner(),
              SizedBox(width: 10),
              Flexible(
                child: Text(
                  widget.message,
                  style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
