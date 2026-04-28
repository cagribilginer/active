// lib/features/ar_experience/presentation/widgets/vps_unavailable_dialog.dart
//
// Non-dismissible dialog shown when VPS is unavailable at the user's location.
// Matches the ARCore-style dark dialog from the design reference.

import 'package:flutter/material.dart';
import 'package:active/core/navigation/app_navigator.dart';

enum VpsUnavailableDialogResult { exitAr, continueAnyway }

/// Shows the VPS unavailable dialog as a non-dismissible modal.
///
/// Returns the user's chosen action.
Future<VpsUnavailableDialogResult> showVpsUnavailableDialog([
  BuildContext? context,
]) {
  final dialogContext = context ?? appNavigatorKey.currentContext;
  if (dialogContext == null) {
    debugPrint('[VpsUnavailableDialog] No navigator context available');
    return Future.value(VpsUnavailableDialogResult.continueAnyway);
  }

  return showDialog<VpsUnavailableDialogResult>(
    context: dialogContext,
    useRootNavigator: true,
    barrierDismissible: false,
    barrierColor: Colors.black87,
    builder: (_) => const VpsUnavailableDialog(),
  ).then((value) => value ?? VpsUnavailableDialogResult.continueAnyway);
}

class VpsUnavailableDialog extends StatelessWidget {
  const VpsUnavailableDialog({super.key});

  static const _dialogBg = Color(0xFF1A1A1A);
  static const _bodyText = Color(0xFFB3B3B3);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.fromLTRB(28, 30, 28, 24),
              decoration: BoxDecoration(
                color: _dialogBg,
                borderRadius: BorderRadius.circular(28),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 24,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'VPS not available',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'Roboto',
                      letterSpacing: -0.15,
                      decoration: TextDecoration.none,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'The Google Visual Positioning Service (VPS) is not '
                    'available at your current location. High-precision '
                    'positioning may be degraded, but you can continue using '
                    'AR with GPS-based accuracy.',
                    style: TextStyle(
                      color: _bodyText,
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                      fontFamily: 'Roboto',
                      decoration: TextDecoration.none,
                      letterSpacing: 0.1,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 30),
                  Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: TextButton(
                          onPressed: () => Navigator.of(context).pop(
                            VpsUnavailableDialogResult.continueAnyway,
                          ),
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          child: const Text(
                            'Continue',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Roboto',
                              letterSpacing: 0.2,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: TextButton(
                          onPressed: () => Navigator.of(context).pop(
                            VpsUnavailableDialogResult.exitAr,
                          ),
                          style: TextButton.styleFrom(
                            backgroundColor: const Color(0xFF2C2C2C),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          child: const Text(
                            'Exit AR',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'Roboto',
                              letterSpacing: 0.2,
                              height: 1.2,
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
    );
  }
}
