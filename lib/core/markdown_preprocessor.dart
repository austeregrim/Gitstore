final _fencedBlockPattern = RegExp(r'(```[\s\S]*?```|~~~[\s\S]*?~~~)');
final _imgTagPattern = RegExp(r'<img\s+([^>]*?)/?>', caseSensitive: false);
final _srcAttrPattern = RegExp(r'''src\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>]+))''', caseSensitive: false);
final _altAttrPattern = RegExp(r'''alt\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))''', caseSensitive: false);
final _brPattern = RegExp(r'<br\s*/?>', caseSensitive: false);
final _emOpenPattern = RegExp(r'<(?:em|i)(?:\s+[^>]*)?>', caseSensitive: false);
final _emClosePattern = RegExp(r'</(?:em|i)>', caseSensitive: false);
final _strongOpenPattern = RegExp(r'<(?:strong|b)(?:\s+[^>]*)?>', caseSensitive: false);
final _strongClosePattern = RegExp(r'</(?:strong|b)>', caseSensitive: false);
final _layoutTagPattern = RegExp(
  r'</?(?:p|div|center|sub|sup|picture|source|details|summary)(?:\s+[^>]*)?>',
  caseSensitive: false,
);
final _excessBlankLines = RegExp(r'\n{3,}');

/// Preprocesses README / release-note Markdown outside fenced code blocks so
/// raw HTML `<img>` tags, inline emphasis, and layout wrappers render cleanly.
String preprocessMarkdown(String input) {
  if (input.isEmpty) return input;
  final out = StringBuffer();
  var cursor = 0;

  for (final match in _fencedBlockPattern.allMatches(input)) {
    if (match.start > cursor) {
      out.write(_transformSegment(input.substring(cursor, match.start)));
    }
    out.write(match.group(0));
    cursor = match.end;
  }
  if (cursor < input.length) {
    out.write(_transformSegment(input.substring(cursor)));
  }

  return out.toString().replaceAll(_excessBlankLines, '\n\n').trim();
}

String _transformSegment(String segment) {
  var s = segment.replaceAllMapped(_imgTagPattern, (m) {
    final attrs = m.group(1) ?? '';
    final srcMatch = _srcAttrPattern.firstMatch(attrs);
    final src = (srcMatch?.group(1) ?? srcMatch?.group(2) ?? srcMatch?.group(3) ?? '').trim();
    if (src.isEmpty) return '';
    final altMatch = _altAttrPattern.firstMatch(attrs);
    final alt = _decodeEntities(
      (altMatch?.group(1) ?? altMatch?.group(2) ?? altMatch?.group(3) ?? '').trim(),
    );
    return '\n\n![$alt]($src)\n\n';
  });

  s = s
      .replaceAll(_brPattern, '\n\n')
      .replaceAll(_strongOpenPattern, '**')
      .replaceAll(_strongClosePattern, '**')
      .replaceAll(_emOpenPattern, '*')
      .replaceAll(_emClosePattern, '*')
      .replaceAll(_layoutTagPattern, '\n');

  return _decodeEntities(s);
}

String _decodeEntities(String input) {
  return input
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&nbsp;', ' ');
}
