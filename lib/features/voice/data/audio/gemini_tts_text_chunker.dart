/// Splits full TTS script into smaller chunks on punctuation boundaries so the
/// first chunk can be synthesized and played while later chunks fetch in parallel.
///
/// Boundaries: `.` `,` `?` `!` — the punctuation stays attached to the chunk
/// that ends there (natural for prosody). Whitespace after a boundary is skipped.
List<String> splitGeminiTtsText(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return [];

  final chunks = <String>[];
  final buf = StringBuffer();

  bool isBoundary(int i) {
    final c = text.codeUnitAt(i);
    return c == 0x2E || c == 0x2C || c == 0x3F || c == 0x21; // . , ? !
  }

  for (var i = 0; i < text.length; i++) {
    buf.writeCharCode(text.codeUnitAt(i));
    if (isBoundary(i)) {
      final piece = buf.toString().trim();
      if (piece.isNotEmpty) chunks.add(piece);
      buf.clear();
      while (i + 1 < text.length &&
          (text[i + 1] == ' ' || text[i + 1] == '\t')) {
        i++;
      }
    }
  }
  final tail = buf.toString().trim();
  if (tail.isNotEmpty) chunks.add(tail);

  if (chunks.isEmpty) return [text];
  return chunks;
}
