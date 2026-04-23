import 'package:flutter/material.dart';
import 'package:active/core/theme/neo_theme.dart';

/// A neo-brutalist button with a physical press animation.
///
/// On press-down the widget translates by [NeoDimensions.shadowOffset] minus
/// [NeoDimensions.pressedOffset] in both axes and the hard drop-shadow shrinks,
/// giving the illusion of the button being pushed into the surface.
class NeoButton extends StatefulWidget {
  const NeoButton({
    super.key,
    required this.label,
    this.onPressed,
    this.backgroundColor = NeoColors.limeYellow,
    this.foregroundColor = NeoColors.black,
    this.isLoading = false,
    this.width = double.infinity,
    this.height = 56.0,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color backgroundColor;
  final Color foregroundColor;
  final bool isLoading;
  final double width;
  final double height;
  final Widget? icon;

  @override
  State<NeoButton> createState() => _NeoButtonState();
}

class _NeoButtonState extends State<NeoButton> {
  bool _pressed = false;

  void _onTapDown(TapDownDetails _) => setState(() => _pressed = true);
  void _onTapUp(TapUpDetails _) {
    setState(() => _pressed = false);
    widget.onPressed?.call();
  }

  void _onTapCancel() => setState(() => _pressed = false);

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null || widget.isLoading;
    const shift = NeoDimensions.shadowOffset - NeoDimensions.pressedOffset;

    return GestureDetector(
      onTapDown: disabled ? null : _onTapDown,
      onTapUp: disabled ? null : _onTapUp,
      onTapCancel: _onTapCancel,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        curve: Curves.easeOut,
        width: widget.width,
        height: widget.height,
        transform: (_pressed && !disabled)
            ? (Matrix4.translationValues(shift, shift, 0))
            : Matrix4.identity(),
        decoration: BoxDecoration(
          color: disabled
              ? widget.backgroundColor.withAlpha(128)
              : widget.backgroundColor,
          border: Border.all(
            color: NeoColors.black,
            width: NeoDimensions.borderWidth,
          ),
          boxShadow: (_pressed || disabled) ? [NeoShadows.pressed] : [NeoShadows.hard],
        ),
        child: Center(
          child: widget.isLoading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: widget.foregroundColor,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      widget.icon!,
                      const SizedBox(width: 8),
                    ],
                    Text(
                      widget.label,
                      style: NeoTextStyles.labelLg.copyWith(
                        color: widget.foregroundColor,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
