import 'package:flutter/material.dart';

class ChipSelector<T> extends StatelessWidget {
  const ChipSelector({
    super.key,
    required this.options,
    required this.selectedValues,
    required this.labelFor,
    required this.onChanged,
  });

  final List<T> options;
  final List<T> selectedValues;
  final String Function(T value) labelFor;
  final ValueChanged<List<T>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((option) {
        final isSelected = selectedValues.contains(option);
        return FilterChip(
          label: Text(labelFor(option)),
          selected: isSelected,
          onSelected: (selected) {
            final next = List<T>.from(selectedValues);
            if (selected) {
              next.add(option);
            } else {
              next.remove(option);
            }
            onChanged(next);
          },
        );
      }).toList(growable: false),
    );
  }
}
