import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/article.dart';
import '../models/feed_config.dart';
import '../repositories/feed_config_repository.dart';
import '../services/news_aggregator_service.dart';
import '../services/news_sources/rss_news_source.dart';
import 'article_state_provider.dart';
import 'feed_sync_provider.dart';
import 'repositories_provider.dart';

/// Provides the list of feed configurations
final feedConfigsProvider =
    StateNotifierProvider<FeedConfigNotifier, List<FeedConfig>>((ref) {
      final repo = ref.watch(feedConfigRepositoryProvider);
      return FeedConfigNotifier(
        repo,
        onEdited: () => ref.read(feedSyncProvider.notifier).sync(),
      );
    });

class FeedConfigNotifier extends StateNotifier<List<FeedConfig>> {
  final FeedConfigRepository _repo;
  final void Function()? _onEdited;
  String _signature;

  FeedConfigNotifier(FeedConfigRepository repo, {void Function()? onEdited})
    : _repo = repo,
      _onEdited = onEdited,
      _signature = _sign(repo.getAll()),
      super(repo.getAll());

  static String _sign(List<FeedConfig> feeds) =>
      feeds.map((f) => f.signature).join('\n');

  /// Picks up changes made to the repository elsewhere. State is replaced only
  /// if something differs, because a new state refetches every article.
  void reload() {
    final feeds = _repo.getAll();
    final signature = _sign(feeds);
    if (signature == _signature) return;
    _signature = signature;
    state = feeds;
  }

  Future<void> _edit(Future<void> Function() change) async {
    await change();
    state = _repo.getAll();
    _signature = _sign(state);
    _onEdited?.call();
  }

  Future<void> addFeed(String url, String name, {int articleLimit = 5}) =>
      _edit(() => _repo.addFeed(
          FeedConfig(url: url, name: name, articleLimit: articleLimit)));

  Future<void> removeFeed(String url) => _edit(() => _repo.removeFeed(url));

  Future<void> updateFeed(
    String oldUrl,
    String newUrl,
    String newName,
    int articleLimit,
  ) => _edit(() => _repo.updateFeed(oldUrl, newUrl, newName, articleLimit));

  Future<void> toggleFeed(String url, bool enabled) =>
      _edit(() => _repo.toggleFeed(url, enabled));

  Future<void> resetToDefaults() => _edit(_repo.resetToDefaults);
}

/// Builds the aggregator from enabled feed configs
final newsAggregatorProvider = Provider<NewsAggregatorService>((ref) {
  final configs = ref.watch(feedConfigsProvider);
  final enabledConfigs = configs.where((c) => c.enabled).toList();
  debugPrint(
    '[FeedProvider] Building aggregator: ${enabledConfigs.length} enabled feeds',
  );

  if (enabledConfigs.isEmpty) {
    debugPrint('[FeedProvider] No enabled feeds!');
    return NewsAggregatorService(
      sources: [],
      deduplicationStrategy: DeduplicationStrategy.combined,
    );
  }

  for (final c in enabledConfigs) {
    debugPrint('[FeedProvider]   Feed: ${c.name} -> ${c.url}');
  }

  final rssSource = RssNewsSource(
    displayName: 'RSS Feeds',
    feedUrls: enabledConfigs.map((c) => c.url).toList(),
    feedNames: {for (final c in enabledConfigs) c.url: c.name},
    feedLimits: enabledConfigs.map((c) => c.articleLimit).toList(),
  );

  return NewsAggregatorService(
    sources: [rssSource],
    deduplicationStrategy: DeduplicationStrategy.combined,
  );
});

/// Active feed filter — when set, FeedScreen shows only articles from this feed name
final feedFilterProvider = StateProvider<String?>((ref) => null);

/// Fetches articles directly from a single named feed, bypassing the combined
/// pool's top-N cutoff in [ArticlesNotifier]. Without this, an infrequently
/// updated feed's articles can be sorted out of the merged top-50 by busier
/// feeds and never appear even when the user filters down to just that feed.
final singleFeedArticlesProvider = FutureProvider.family<List<Article>, String>(
  (ref, feedName) async {
    final configs = ref.watch(feedConfigsProvider);
    FeedConfig? config;
    for (final c in configs) {
      if (c.name == feedName) {
        config = c;
        break;
      }
    }
    if (config == null) return const [];

    final source = RssNewsSource(
      feedUrls: [config.url],
      displayName: config.name,
    );
    // Ignore the feed's configured articleLimit (meant to balance it against
    // other feeds in the combined pool) — here it's the only feed being shown.
    return source.fetchArticles(limit: 50);
  },
);

/// Active topic filter — when set, FeedScreen shows only articles in this canonical topic bucket
final topicFilterProvider = StateProvider<String?>((ref) => null);

enum ArticleGrouping { chronological, bySource, byTopic }

/// Controls how articles are grouped/sorted in FeedScreen. Resets to
/// chronological on app restart (not persisted).
final articleGroupingProvider = StateProvider<ArticleGrouping>(
  (_) => ArticleGrouping.chronological,
);

/// Fetches articles from the aggregator, filters deleted, caches for offline
final articlesProvider = AsyncNotifierProvider<ArticlesNotifier, List<Article>>(
  ArticlesNotifier.new,
);

class ArticlesNotifier extends AsyncNotifier<List<Article>> {
  static const int _pageSize = 50;
  int _limit = _pageSize;

  @override
  Future<List<Article>> build() async {
    _limit = _pageSize;
    final aggregator = ref.watch(newsAggregatorProvider);
    final cacheRepo = ref.read(articleCacheRepositoryProvider);

    // Guard against stale background fetches when the notifier is rebuilt
    var cancelled = false;
    ref.onDispose(() => cancelled = true);

    final cached = cacheRepo.getAll();
    debugPrint(
      '[ArticlesNotifier] build() called, returning ${cached.length} cached articles immediately',
    );

    // Fetch in the background; update state when done without blocking startup
    Future.microtask(() async {
      try {
        debugPrint('[ArticlesNotifier] Background fetch starting...');
        final articles = await aggregator.fetchArticles(limit: _limit);
        if (cancelled) return;
        debugPrint(
          '[ArticlesNotifier] Background fetch complete: ${articles.length} articles',
        );
        // Offline fetches return [] rather than throwing; keep showing the cache.
        if (articles.isEmpty && cached.isNotEmpty) return;
        await cacheRepo.cacheArticles(articles);
        if (cancelled) return;
        final bookmarksRepo = ref.read(bookmarksRepositoryProvider);
        final liveIds = {
          ...cacheRepo.getAll().map((a) => a.id),
          ...bookmarksRepo.getAll().map((a) => a.id),
        };
        await ref.read(articleStateProvider.notifier).pruneOrphans(liveIds);
        if (cancelled) return;
        state = AsyncData(articles);
      } catch (e, stack) {
        if (cancelled) return;
        debugPrint('[ArticlesNotifier] Background fetch ERROR: $e');
        // Only surface the error if we have nothing to show
        final current = state;
        if (current is AsyncData<List<Article>> && current.value.isEmpty) {
          state = AsyncError(e, stack);
        }
      }
    });

    return cached;
  }

  Future<void> refresh() async {
    debugPrint('[ArticlesNotifier] refresh() called');
    _limit = _pageSize;
    final aggregator = ref.read(newsAggregatorProvider);
    final cacheRepo = ref.read(articleCacheRepositoryProvider);
    state = const AsyncLoading();
    try {
      final articles = await aggregator.fetchArticles(limit: _limit);
      // Offline fetches return [] rather than throwing; keep showing the cache.
      final existing = cacheRepo.getAll();
      if (articles.isEmpty && existing.isNotEmpty) {
        state = AsyncData(existing);
        return;
      }
      await cacheRepo.cacheArticles(articles);
      final bookmarksRepo = ref.read(bookmarksRepositoryProvider);
      final liveIds = {
        ...cacheRepo.getAll().map((a) => a.id),
        ...bookmarksRepo.getAll().map((a) => a.id),
      };
      await ref.read(articleStateProvider.notifier).pruneOrphans(liveIds);
      state = AsyncData(articles);
      debugPrint(
        '[ArticlesNotifier] refresh() done: ${articles.length} articles',
      );
    } catch (e, stack) {
      debugPrint('[ArticlesNotifier] refresh() ERROR: $e');
      final cached = cacheRepo.getAll();
      state = cached.isNotEmpty ? AsyncData(cached) : AsyncError(e, stack);
    }
  }

  /// Fetches another page from the combined pool. Returns false (and leaves
  /// state untouched) once a larger limit stops yielding more articles —
  /// the ceiling is the sum of each enabled feed's configured article limit,
  /// so exhaustion is expected once that's reached rather than a bug.
  Future<bool> loadMore() async {
    debugPrint('[ArticlesNotifier] loadMore() called, current limit=$_limit');
    final aggregator = ref.read(newsAggregatorProvider);
    final cacheRepo = ref.read(articleCacheRepositoryProvider);
    final current = state.value ?? const [];
    final nextLimit = _limit + _pageSize;

    try {
      final articles = await aggregator.fetchArticles(limit: nextLimit);
      final gotMore = articles.length > current.length;
      if (gotMore) {
        _limit = nextLimit;
        await cacheRepo.cacheArticles(articles);
        final bookmarksRepo = ref.read(bookmarksRepositoryProvider);
        final liveIds = {
          ...cacheRepo.getAll().map((a) => a.id),
          ...bookmarksRepo.getAll().map((a) => a.id),
        };
        await ref.read(articleStateProvider.notifier).pruneOrphans(liveIds);
        state = AsyncData(articles);
      }
      debugPrint(
        '[ArticlesNotifier] loadMore() done: ${articles.length} articles, gotMore=$gotMore',
      );
      return gotMore;
    } catch (e) {
      debugPrint('[ArticlesNotifier] loadMore() ERROR: $e');
      return false;
    }
  }

  Future<List<Article>> search(String query) async {
    final aggregator = ref.read(newsAggregatorProvider);
    final articleState = ref.read(articleStateProvider);
    final results = await aggregator.searchArticles(query: query, limit: 30);
    return results
        .where((a) => !articleState.deletedIds.contains(a.id))
        .toList();
  }
}
