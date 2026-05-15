import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Neo-Brutalist design tokens for the Auth screens.
///
/// Palette: warm cream background, lime-yellow accent, solid black borders
/// and hard-drop shadows — zero blur radius throughout.
class NeoColors {
  static const Color cream      = Color(0xFFFFFBEA);
  static const Color limeYellow = Color(0xFFE8FF57);
  static const Color black      = Color(0xFF0D0D0D);
  static const Color white      = Color(0xFFFFFFFF);
  static const Color cardBg     = Color(0xFFFFFFFF);
  static const Color textPrimary   = Color(0xFF0D0D0D);
  static const Color textSecondary = Color(0xFF555555);
  static const Color textHint      = Color(0xFF999999);
  static const Color error  = Color(0xFFFF3B30);
  static const Color success = Color(0xFF34C759);

  /// Pastel mint-green extracted from the "Nightlife" interest chip.
  /// Used for AR-related buttons and the AR nav tab active state.
  static const Color pastelmint = Color(0xFFB5EFD8);

  /// Vibrant coral red — active state for the Speak/mic nav button.
  static const Color coral = Color(0xFFFF6B6B);

  /// Warm off-white cream used for the chat page background.
  static const Color chatBackground = Color(0xFFF5F1E8);
}

class NeoDimensions {
  static const double borderWidth   = 2.0;
  static const double shadowOffset  = 4.0;
  static const double pressedOffset = 1.5;

  // ── Companion AR state cards (camera off, power saver) ───────────────────

  /// Horizontal inset **outside** the cream cards.
  static const double arStateCardOuterHorizontalPadding = 22.0;

  /// Inner padding of the cream card.
  static const double arStateCardInnerHorizontalPadding = 18.0;
  static const double arStateCardInnerVerticalPadding = 20.0;

  static const double arStateCardBorderRadius = 14.0;
  static const Offset arStateCardBoxShadowOffset = Offset(3, 3);

  static const double arStateCardIconCellSize = 56.0;
  static const double arStateCardIconCellRadius = 12.0;
  static const double arStateCardIconGlyphSize = 28.0;

  static const double arStateCardGapAfterIcon = 14.0;
  static const double arStateCardGapTitleBody = 6.0;

  static const double arStateCardTitleFontSize = 17.0;
  static const double arStateCardBodyFontSize = 12.0;

  /// Width of the cream neo card so **camera off** and **power saver** match.
  static double arStateCardWidth(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return (w - arStateCardOuterHorizontalPadding * 2).clamp(228.0, 296.0);
  }
}

class NeoShadows {
  static BoxShadow get hard => const BoxShadow(
    color: NeoColors.black,
    offset: Offset(NeoDimensions.shadowOffset, NeoDimensions.shadowOffset),
    blurRadius: 0,
  );

  static BoxShadow get pressed => const BoxShadow(
    color: NeoColors.black,
    offset: Offset(NeoDimensions.pressedOffset, NeoDimensions.pressedOffset),
    blurRadius: 0,
  );
}

class NeoTextStyles {
  static TextStyle get displayLg => GoogleFonts.spaceGrotesk(
    fontSize: 36,
    fontWeight: FontWeight.w800,
    color: NeoColors.textPrimary,
    letterSpacing: -1.0,
    height: 1.1,
  );

  static TextStyle get titleMd => GoogleFonts.spaceGrotesk(
    fontSize: 22,
    fontWeight: FontWeight.w700,
    color: NeoColors.textPrimary,
    letterSpacing: -0.5,
  );

  static TextStyle get labelLg => GoogleFonts.spaceGrotesk(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: NeoColors.textPrimary,
    letterSpacing: 0.2,
  );

  static TextStyle get bodyMd => GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: NeoColors.textSecondary,
    height: 1.5,
  );

  static TextStyle get bodySm => GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: NeoColors.textHint,
  );

  static TextStyle get hintSm => GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: NeoColors.textHint,
  );

  static TextStyle get tabLabel => GoogleFonts.spaceGrotesk(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.1,
  );
}
