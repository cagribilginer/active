import 'package:flutter/material.dart';

import 'package:active/core/theme/neo_theme.dart';

class LegalDocScreen extends StatelessWidget {
  const LegalDocScreen({
    super.key,
    required this.title,
    required this.content,
  });

  final String title;
  final String content;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: NeoColors.cream,
      appBar: AppBar(
        backgroundColor: NeoColors.cream,
        foregroundColor: NeoColors.black,
        iconTheme: const IconThemeData(color: NeoColors.black),
        titleTextStyle: textTheme.titleLarge?.copyWith(color: NeoColors.black),
        elevation: 0,
        title: Text(title),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Text(
          content,
          style: textTheme.bodyMedium,
        ),
      ),
    );
  }
}
