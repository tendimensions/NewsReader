import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:workmanager/workmanager.dart';

import '../models/article.dart';
import '../models/feed_config.dart';
import '../repositories/article_cache_repository.dart';
import 'news_sources/rss_news_source.dart';

/// Daily 7am download of the latest stories, so there is something to read
/// with no signal.
///
/// The background task runs in its own isolate, and Hive boxes are not safe to
/// write from two isolates. So the task never touches the article cache: it
/// writes into a separate [inboxBoxName] box that only it writes, and the main
/// isolate drains that box into the real cache at startup
/// ([importPrefetched]).
class BackgroundPrefetch {
  BackgroundPrefetch._();

  /// Must match the BGTaskSchedulerPermittedIdentifiers entry in Info.plist and
  /// the identifier registered in AppDelegate.swift.
  static const String taskId = 'com.tendimensions.newsreader.dailyprefetch';
  static const String inboxBoxName = 'prefetch_inbox';
  static const int storyCount = 50;
  static const int targetHour = 7;

  static bool get supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Time from [now] until the next [targetHour]:00 local time.
  static Duration delayUntilNext(DateTime now) {
    var next = DateTime(now.year, now.month, now.day, targetHour);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    return next.difference(now);
  }

  static Future<void> initialize() async {
    if (!supported) return;
    await Workmanager().initialize(callbackDispatcher);
  }

  /// Schedules or cancels the daily task.
  ///
  /// [reset] re-anchors the schedule to the next 7am. Pass false at app start
  /// so launching the app does not push an already-scheduled run back.
  static Future<void> sync({required bool enabled, bool reset = true}) async {
    if (!supported) return;
    try {
      if (!enabled) {
        await Workmanager().cancelByUniqueName(taskId);
        return;
      }
      await Workmanager().registerPeriodicTask(
        taskId,
        taskId,
        frequency: const Duration(hours: 24),
        initialDelay: delayUntilNext(DateTime.now()),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: reset
            ? ExistingPeriodicWorkPolicy.update
            : ExistingPeriodicWorkPolicy.keep,
      );
    } catch (e) {
      debugPrint('[BackgroundPrefetch] sync failed: $e');
    }
  }

  /// Fetches the latest stories into the inbox. Returns true on success.
  /// Runs in the background isolate, so it sets up Hive itself.
  static Future<bool> runInBackground() async {
    try {
      await Hive.initFlutter();
      if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(ArticleAdapter());
      if (!Hive.isAdapterRegistered(1)) {
        Hive.registerAdapter(FeedConfigAdapter());
      }

      // Read-only: FeedConfigRepository.init() writes built-in defaults, which
      // this isolate must not do to a box the app may have open.
      final feedBox = await Hive.openBox<FeedConfig>('feed_configs');
      var feeds = feedBox.values.where((f) => f.enabled).toList();
      await feedBox.close();
      if (feeds.isEmpty) {
        feeds = FeedConfig.defaultFeeds.where((f) => f.enabled).toList();
      }

      final source = RssNewsSource(
        displayName: 'RSS Feeds',
        feedUrls: feeds.map((f) => f.url).toList(),
        feedNames: {for (final f in feeds) f.url: f.name},
        feedLimits: feeds.map((f) => f.articleLimit).toList(),
      );
      final articles = await source.fetchArticles(limit: storyCount);

      // Offline fetches come back empty rather than throwing. Leave the inbox
      // alone and report failure so the OS retries later.
      if (articles.isEmpty) return false;

      final inbox = await Hive.openBox<Article>(inboxBoxName);
      await inbox.clear();
      for (final a in articles) {
        await inbox.put(a.id, a);
      }
      await inbox.close();
      return true;
    } catch (e) {
      debugPrint('[BackgroundPrefetch] background run failed: $e');
      return false;
    }
  }

  /// Moves prefetched stories into the article cache. Call once at startup,
  /// before anything else opens the inbox box.
  static Future<int> importPrefetched(ArticleCacheRepository cache) async {
    final inbox = await Hive.openBox<Article>(inboxBoxName);
    try {
      final articles = inbox.values.toList();
      if (articles.isEmpty) return 0;
      await cache.cacheArticles(articles);
      await inbox.clear();
      return articles.length;
    } finally {
      await inbox.close();
    }
  }
}

/// Entry point the OS invokes for the scheduled task.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    return BackgroundPrefetch.runInBackground();
  });
}
