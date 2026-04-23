import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/profile/domain/models/user_profile.dart';

/// Three-button travel-pace toggle.
/// Active option: black background + white text.
/// Inactive: cream background + grey text.
class NeoPaceSelector extends StatelessWidget {
  const NeoPaceSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final TravelPace value;
  final ValueChanged<TravelPace> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [NeoShadows.hard],
      ),
      child: Row(
        children: [
          _PaceButton(
            label: 'Slow',
            active: value == TravelPace.slow,
            leftRounded: true,
            rightRounded: false,
            onTap: () => onChanged(TravelPace.slow),
          ),
          Container(width: 2, color: NeoColors.black),
          _PaceButton(
            label: 'Balanced',
            active: value == TravelPace.balanced,
            leftRounded: false,
            rightRounded: false,
            onTap: () => onChanged(TravelPace.balanced),
          ),
          Container(width: 2, color: NeoColors.black),
          _PaceButton(
            label: 'Fast',
            active: value == TravelPace.fast,
            leftRounded: false,
            rightRounded: true,
            onTap: () => onChanged(TravelPace.fast),
          ),
        ],
      ),
    );
  }
}

class _PaceButton extends StatelessWidget {
  const _PaceButton({
    required this.label,
    required this.active,
    required this.leftRounded,
    required this.rightRounded,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool leftRounded;
  final bool rightRounded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const r = Radius.circular(8);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: active ? NeoColors.black : Colors.transparent,
            borderRadius: BorderRadius.only(
              topLeft: leftRounded ? r : Radius.zero,
              bottomLeft: leftRounded ? r : Radius.zero,
              topRight: rightRounded ? r : Radius.zero,
              bottomRight: rightRounded ? r : Radius.zero,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: active ? Colors.white : NeoColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
