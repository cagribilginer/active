import 'package:flutter/material.dart';

class RadioGroupSelector<T> extends StatelessWidget {
  const RadioGroupSelector({
    super.key,
    required this.options,
    required this.value,
    required this.labelFor,
    required this.onChanged,
  });

  final List<T> options;
  final T value;
  final String Function(T value) labelFor;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return RadioGroup<T>(
      groupValue: value,
      onChanged: (next) {
        if (next != null) onChanged(next);
      },
      child: Column(
        children: options.map((option) {
          return RadioListTile<T>(
            value: option,
            title: Text(labelFor(option)),
            contentPadding: EdgeInsets.zero,
          );
        }).toList(growable: false),
      ),
    );
  }
}
