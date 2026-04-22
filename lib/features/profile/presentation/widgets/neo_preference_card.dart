import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:active/core/theme/neo_theme.dart';

/// Neo-brutalist preference card: coloured icon box + title + bottom dropdown.
/// Matches the Health Conditions / Dietary Needs / Safety Sensitivity cards
/// shown in the Figma screenshots.
class NeoPreferenceCard<T> extends StatelessWidget {
  const NeoPreferenceCard({
    super.key,
    required this.iconData,
    required this.iconBgColor,
    required this.title,
    required this.value,
    required this.items,
    required this.labelFor,
    required this.onChanged,
  });

  final IconData iconData;
  final Color iconBgColor;
  final String title;
  final T value;
  final List<T> items;
  final String Function(T) labelFor;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [NeoShadows.hard],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Icon box
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(iconData, size: 18, color: NeoColors.black),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: NeoColors.black,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Dropdown
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: NeoColors.cream,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFDDDDDD)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isExpanded: true,
                icon: const Icon(Icons.keyboard_arrow_down_rounded,
                    color: NeoColors.black),
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: NeoColors.black,
                ),
                onChanged: (v) {
                  if (v != null) onChanged(v);
                },
                items: items
                    .map(
                      (item) => DropdownMenuItem<T>(
                        value: item,
                        child: Text(labelFor(item)),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// String-based variant for fields stored as free text (health, diet).
class NeoPreferenceStringCard extends StatelessWidget {
  const NeoPreferenceStringCard({
    super.key,
    required this.iconData,
    required this.iconBgColor,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final IconData iconData;
  final Color iconBgColor;
  final String title;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    // Normalise: if value is not in options, fall back to first option.
    final effective = options.contains(value) ? value : options.first;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [NeoShadows.hard],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(iconData, size: 18, color: NeoColors.black),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: NeoColors.black,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: NeoColors.cream,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFDDDDDD)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: effective,
                isExpanded: true,
                icon: const Icon(Icons.keyboard_arrow_down_rounded,
                    color: NeoColors.black),
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: NeoColors.black,
                ),
                onChanged: (v) {
                  if (v != null) onChanged(v);
                },
                items: options
                    .map(
                      (o) => DropdownMenuItem<String>(
                        value: o,
                        child: Text(o),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
