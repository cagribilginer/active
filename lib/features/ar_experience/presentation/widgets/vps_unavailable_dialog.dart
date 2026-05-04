// lib/features/ar_experience/presentation/widgets/vps_unavailable_dialog.dart
//
// Non-dismissible dialog shown when VPS is unavailable at the user's location.
// Matches the ARCore-style dark dialog from the design reference.

import 'package:flutter/material.dart';
import 'package:active/core/navigation/app_navigator.dart';
import 'package:active/core/theme/neo_theme.dart';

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
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
              decoration: BoxDecoration(
                color: NeoColors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: NeoColors.black, width: 2),
                boxShadow: [NeoShadows.hard],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.gps_off_rounded,
                        size: 20,
                        color: NeoColors.black,
                      ),
                      SizedBox(width: 8),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'VPS not available',
                    style: NeoTextStyles.titleMd.copyWith(
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'The Google Visual Positioning Service (VPS) is not '
                    'available at your current location. High-precision '
                    'positioning may be degraded, but you can continue using '
                    'AR with GPS-based accuracy.',
                    style: NeoTextStyles.bodyMd.copyWith(
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: TextButton(
                          onPressed: () => Navigator.of(
                            context,
                          ).pop(VpsUnavailableDialogResult.continueAnyway),
                          style: TextButton.styleFrom(
                            backgroundColor: NeoColors.limeYellow,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: const BorderSide(
                                color: NeoColors.black,
                                width: 2,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            foregroundColor: NeoColors.black,
                          ),
                          child: Text('Continue', style: NeoTextStyles.labelLg),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: TextButton(
                          onPressed: () => Navigator.of(
                            context,
                          ).pop(VpsUnavailableDialogResult.exitAr),
                          style: TextButton.styleFrom(
                            backgroundColor: NeoColors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: const BorderSide(
                                color: NeoColors.black,
                                width: 2,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            foregroundColor: NeoColors.black,
                          ),
                          child: Text('Exit AR', style: NeoTextStyles.labelLg),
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
