import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:active/core/theme/neo_theme.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Reusable Neo-Brutalist UI primitives for the Main Companion feature.
//
// Design rules enforced here:
//   • Border : 2 px solid black (NeoColors.black)
//   • Shadow : BoxShadow(color: black, offset: Offset(4,4), blurRadius: 0)
//   • Fonts  : Space Grotesk for titles, Inter for body
// ═══════════════════════════════════════════════════════════════════════════

/// A neo-brutalist card container.
///
/// Wraps [child] in a white (or custom [color]) box with a solid black
/// border and a 4 px hard drop-shadow.  Border-radius, padding, and
/// shadow offset are configurable; defaults match the Figma spec.
class NeoCard extends StatelessWidget {
  const NeoCard({
    super.key,
    required this.child,
    this.color = NeoColors.cardBg,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius = 16.0,
    this.shadowOffset = const Offset(4, 4),
  });

  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Offset shadowOffset;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [
          BoxShadow(
            color: NeoColors.black,
            offset: shadowOffset,
            blurRadius: 0,
          ),
        ],
      ),
      child: child,
    );
  }
}

/// A small square icon button with a white background, black border and
/// hard shadow.  Pass [accent] to override the background colour.
///
/// Matches the camera-toggle and debug buttons on the Main Companion Screen.
class NeoIconButton extends StatefulWidget {
  const NeoIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.accent = Colors.white,
    this.size = 40.0,
    this.iconSize = 20.0,
    this.borderRadius = 10.0,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color accent;
  final double size;
  final double iconSize;
  final double borderRadius;

  @override
  State<NeoIconButton> createState() => _NeoIconButtonState();
}

class _NeoIconButtonState extends State<NeoIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final inner = GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: widget.accent,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: _pressed
              ? const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(1.5, 1.5),
                    blurRadius: 0,
                  ),
                ]
              : const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(3, 3),
                    blurRadius: 0,
                  ),
                ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1.5, 1.5, 0)
            : Matrix4.identity(),
        child: Icon(widget.icon, size: widget.iconSize, color: NeoColors.black),
      ),
    );

    if (widget.tooltip != null) {
      return Tooltip(message: widget.tooltip!, child: inner);
    }
    return inner;
  }
}

/// A full-width or auto-sized neo-brutalist action button.
///
/// Used for the "Enable AR Camera" CTA and similar primary actions.
class NeoActionButton extends StatefulWidget {
  const NeoActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.color = NeoColors.limeYellow,
    this.textColor = NeoColors.black,
    this.fullWidth = false,
    this.fontSize = 15.0,
    this.verticalPadding = 14.0,
    this.horizontalPadding = 24.0,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final Color color;
  final Color textColor;
  final bool fullWidth;
  final double fontSize;
  final double verticalPadding;
  final double horizontalPadding;

  @override
  State<NeoActionButton> createState() => _NeoActionButtonState();
}

class _NeoActionButtonState extends State<NeoActionButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final inner = GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: widget.fullWidth ? double.infinity : null,
        padding: EdgeInsets.symmetric(
          horizontal: widget.horizontalPadding,
          vertical: widget.verticalPadding,
        ),
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: _pressed
              ? const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(1.5, 1.5),
                    blurRadius: 0,
                  ),
                ]
              : const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(4, 4),
                    blurRadius: 0,
                  ),
                ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(2.5, 2.5, 0)
            : Matrix4.identity(),
        child: Row(
          mainAxisSize:
              widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.icon != null) ...[
              Icon(widget.icon, color: widget.textColor, size: 18),
              const SizedBox(width: 8),
            ],
            Text(
              widget.label,
              style: GoogleFonts.spaceGrotesk(
                fontSize: widget.fontSize,
                fontWeight: FontWeight.w700,
                color: widget.textColor,
              ),
            ),
          ],
        ),
      ),
    );

    return inner;
  }
}

/// A neo-brutalist card that renders a single place result — shown inside
/// AI chat bubbles when the backend returns associated map pins.
class PlaceResultCard extends StatelessWidget {
  const PlaceResultCard({
    super.key,
    required this.name,
    this.rating,
    this.categories = const [],
    this.distance,
  });

  final String name;
  final double? rating;
  final List<String> categories;
  final String? distance;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: NeoColors.limeYellow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: NeoColors.black, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: NeoColors.black,
            offset: Offset(3, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header row: name + rating ────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                const Icon(Icons.place_rounded, size: 16, color: NeoColors.black),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    name,
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: NeoColors.black,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (rating != null) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.star_rounded, size: 14, color: NeoColors.black),
                  const SizedBox(width: 2),
                  Text(
                    rating!.toStringAsFixed(1),
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: NeoColors.black,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Footer row: categories + distance ───────────────────────────
          if (categories.isNotEmpty || distance != null)
            Container(
              decoration: const BoxDecoration(
                color: NeoColors.black,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(8),
                  bottomRight: Radius.circular(8),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      categories.join(' · '),
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (distance != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: NeoColors.limeYellow,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        distance!,
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: NeoColors.black,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
