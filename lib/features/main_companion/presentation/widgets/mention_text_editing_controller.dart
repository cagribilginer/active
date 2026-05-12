import 'package:flutter/material.dart';

class MentionTextEditingController extends TextEditingController {
  MentionTextEditingController({this.mention, this.placeId});

  String? mention;
  String? placeId;

  void setMention(String mentionText, {required String id}) {
    mention = mentionText;
    placeId = id;
    text = mentionText;
    selection = TextSelection.fromPosition(TextPosition(offset: text.length));
  }

  void clearMention() {
    mention = null;
    placeId = null;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    final m = mention;
    if (m == null || m.isEmpty || !text.startsWith(m)) {
      return TextSpan(text: text, style: base);
    }
    return TextSpan(
      style: base,
      children: [
        TextSpan(text: m, style: base.copyWith(color: Colors.blue)),
        TextSpan(text: text.substring(m.length)),
      ],
    );
  }
}
