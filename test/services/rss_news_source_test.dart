import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:news_reader/services/news_sources/rss_news_source.dart';

Future<List<String>> _titles(String xml) => http.runWithClient(
      () async {
        final source = RssNewsSource(feedUrls: ['https://example.com/feed']);
        final articles = await source.fetchArticles();
        return articles.map((a) => a.title).toList();
      },
      () => MockClient((_) async => http.Response(xml, 200)),
    );

String _rss(String description) => '''
<rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/">
<channel><title>T</title><item>
<link>https://example.com/1</link>
<description><![CDATA[$description]]></description>
<content:encoded><![CDATA[<p>Full body</p>]]></content:encoded>
</item></channel></rss>''';

String _atom(String summary) => '''
<feed xmlns="http://www.w3.org/2005/Atom"><title>T</title><entry>
<link href="https://example.com/1"/>
<summary type="html"><![CDATA[$summary]]></summary>
<content type="html"><![CDATA[<p>Full body</p>]]></content>
</entry></feed>''';

void main() {
  // Guards against untitled posts being dropped when the description or
  // summary has no visible text but the content body does.
  for (final blank in ['   ', '<p></p>', '<br/>', '&nbsp;']) {
    test('RSS headline falls back to content for "$blank"', () async {
      expect(await _titles(_rss(blank)), ['Full body']);
    });

    test('Atom headline falls back to content for "$blank"', () async {
      expect(await _titles(_atom(blank)), ['Full body']);
    });
  }
}
