import 'package:flutter_test/flutter_test.dart';
import 'package:gitstore/core/markdown_preprocessor.dart';

void main() {
  test('converts HTML img tags to Markdown images regardless of attribute order', () {
    const raw = '''
<p align="center">
  <img src="assets/logo.png" alt="OrbPals" width="520" />
</p>
<p align="center">
  <img alt='Banner &amp; Logo' src='docs/screenshots/banner.png'>
</p>
''';
    final out = preprocessMarkdown(raw);
    expect(out, contains('![OrbPals](assets/logo.png)'));
    expect(out, contains('![Banner & Logo](docs/screenshots/banner.png)'));
    expect(out, isNot(contains('<p')));
    expect(out, isNot(contains('<img')));
  });

  test('converts sub/em/strong/br tags and decodes HTML entities', () {
    const raw = '<p><sub><em>Genetic Builder &amp; live DNA</em></sub><br /><strong>Ready</strong></p>';
    final out = preprocessMarkdown(raw);
    expect(out, contains('*Genetic Builder & live DNA*'));
    expect(out, contains('**Ready**'));
  });

  test('preserves fenced code blocks verbatim', () {
    const raw = '''
```html
<img src="literal.png" alt="Keep me" />
```
<img src="real.png" alt="Convert me" />
''';
    final out = preprocessMarkdown(raw);
    expect(out, contains('<img src="literal.png" alt="Keep me" />'));
    expect(out, contains('![Convert me](real.png)'));
  });
}
