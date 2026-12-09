import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:news_reader/models/article.dart';
import 'package:news_reader/repositories/article_cache_repository.dart';
import 'package:news_reader/services/background_prefetch.dart';

Article _article(String id) => Article(
      id: id,
      title: 'Title $id',
      url: 'https://example.com/$id',
      sourceName: 'Source',
      publishedAt: DateTime(2026, 1, 1),
    );

void main() {
  group('delayUntilNext', () {
    test('before 7am schedules for today', () {
      final d = BackgroundPrefetch.delayUntilNext(DateTime(2026, 3, 10, 5, 30));
      expect(d, const Duration(hours: 1, minutes: 30));
    });

    test('after 7am schedules for tomorrow', () {
      final d = BackgroundPrefetch.delayUntilNext(DateTime(2026, 3, 10, 8));
      expect(d, const Duration(hours: 23));
    });

    test('exactly 7am schedules for tomorrow', () {
      final d = BackgroundPrefetch.delayUntilNext(DateTime(2026, 3, 10, 7));
      expect(d, const Duration(hours: 24));
    });
  });

  group('importPrefetched', () {
    late Directory dir;
    late ArticleCacheRepository cache;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('prefetch_test');
      Hive.init(dir.path);
      if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(ArticleAdapter());
      cache = ArticleCacheRepository();
      await cache.init();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('moves inbox articles into the cache and empties the inbox', () async {
      final inbox = await Hive.openBox<Article>(BackgroundPrefetch.inboxBoxName);
      await inbox.put('a', _article('a'));
      await inbox.put('b', _article('b'));
      await inbox.close();

      expect(await BackgroundPrefetch.importPrefetched(cache), 2);
      expect(cache.getAll().map((a) => a.id).toSet(), {'a', 'b'});

      expect(await BackgroundPrefetch.importPrefetched(cache), 0);
    });

    test('keeps existing cached articles', () async {
      await cache.cacheArticles([_article('old')]);
      final inbox = await Hive.openBox<Article>(BackgroundPrefetch.inboxBoxName);
      await inbox.put('new', _article('new'));
      await inbox.close();

      await BackgroundPrefetch.importPrefetched(cache);
      expect(cache.getAll().map((a) => a.id).toSet(), {'old', 'new'});
    });
  });
}
