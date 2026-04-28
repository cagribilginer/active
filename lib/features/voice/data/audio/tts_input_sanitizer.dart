/// Clean user/model text before sending to Cloud TTS so markup does not skew
/// synthesis and streaming stays well-formed.
String sanitizeTextForCloudTts(String text) {
  var s = text.trim();
  if (s.isEmpty) return s;

  // Strip GitHub-style ```json / ``` fences and stray extra backticks.
  s = s.replaceAllMapped(
    RegExp(r'```[\w]*\s*\r?\n'),
    (_) => '',
  );
  s = s.replaceAllMapped(
    RegExp(r'```[\w]*\s+'),
    (_) => '',
  );
  s = s.replaceAll(RegExp(r'\r?\n```\s*'), '\n');
  s = s.replaceAll('````', '');
  s = s.replaceAll('```', '');

  // Collapse excessive blank lines after fence removal.
  s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n');

  s = s.trim();

  // Remove trailing fence fragments like `` ` . or `.`` (models often append
  // punctuation after incomplete fences).
  for (;;) {
    final next = s
        .replaceAll(RegExp(r'`{1,4}\s*\.\s*$'), '')
        .replaceAll(RegExp(r'\.\s*`{1,4}\s*$'), '')
        .replaceAll(RegExp(r'`{1,4}\s*$'), '')
        .trimRight();
    if (next == s) break;
    s = next;
  }

  return s.trim();
}
