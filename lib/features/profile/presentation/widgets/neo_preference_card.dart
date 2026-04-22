import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:active/core/theme/neo_theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Public widgets
// ─────────────────────────────────────────────────────────────────────────────

/// Generic neo-brutalist preference card.
///
/// Tapping the selector row opens a fully styled bottom sheet picker instead
/// of the platform-native DropdownButton overlay.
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
    return _NeoPreferenceShell(
      iconData: iconData,
      iconBgColor: iconBgColor,
      title: title,
      selectedLabel: labelFor(value),
      onTap: () => _openSheet(context),
    );
  }

  void _openSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _NeoPickerSheet<T>(
        title: title,
        items: items,
        selected: value,
        labelFor: labelFor,
        onSelected: (picked) {
          Navigator.of(context).pop();
          onChanged(picked);
        },
      ),
    );
  }
}

/// String-based convenience variant (free-text model fields like health /
/// dietary needs, where values are stored as plain strings).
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
    // Normalise: fall back to first option if stored value is no longer valid.
    final effective = options.contains(value) ? value : options.first;

    return NeoPreferenceCard<String>(
      iconData: iconData,
      iconBgColor: iconBgColor,
      title: title,
      value: effective,
      items: options,
      labelFor: (s) => s,
      onChanged: onChanged,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Private widgets
// ─────────────────────────────────────────────────────────────────────────────

/// The visible card shell — icon box, title, and the tappable selector row.
class _NeoPreferenceShell extends StatelessWidget {
  const _NeoPreferenceShell({
    required this.iconData,
    required this.iconBgColor,
    required this.title,
    required this.selectedLabel,
    required this.onTap,
  });

  final IconData iconData;
  final Color iconBgColor;
  final String title;
  final String selectedLabel;
  final VoidCallback onTap;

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
          // Header row: coloured icon + title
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

          // Selector row — acts as the dropdown trigger
          GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: NeoColors.cream,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFDDDDDD)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      selectedLabel,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: NeoColors.black,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: NeoColors.black,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fully styled bottom sheet picker — no platform chrome, pure Neo-Brutalism.
class _NeoPickerSheet<T> extends StatelessWidget {
  const _NeoPickerSheet({
    required this.title,
    required this.items,
    required this.selected,
    required this.labelFor,
    required this.onSelected,
  });

  final String title;
  final List<T> items;
  final T selected;
  final String Function(T) labelFor;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: NeoColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(
          top:   BorderSide(color: NeoColors.black, width: 2),
          left:  BorderSide(color: NeoColors.black, width: 2),
          right: BorderSide(color: NeoColors.black, width: 2),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle bar
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: NeoColors.black.withAlpha(40),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),

            // Sheet title
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Text(
                'Select $title',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: NeoColors.black,
                ),
              ),
            ),

            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Divider(color: Color(0xFFDDDDDD), thickness: 1),
            ),

            // Option list
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final item = items[i];
                  final isSelected = item == selected;
                  return _PickerOption(
                    label: labelFor(item),
                    selected: isSelected,
                    onTap: () => onSelected(item),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A single row inside the picker sheet.
class _PickerOption extends StatelessWidget {
  const _PickerOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: selected ? NeoColors.limeYellow : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? NeoColors.black : const Color(0xFFDDDDDD),
            width: selected ? 2 : 1,
          ),
          boxShadow: selected ? [NeoShadows.hard] : [],
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 14,
                  fontWeight:
                      selected ? FontWeight.w700 : FontWeight.w500,
                  color: NeoColors.black,
                ),
              ),
            ),
            if (selected)
              Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: NeoColors.black,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_rounded,
                    size: 13, color: NeoColors.limeYellow),
              ),
          ],
        ),
      ),
    );
  }
}
