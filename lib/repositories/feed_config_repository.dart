import 'package:hive/hive.dart';
import '../models/feed_config.dart';

/// Manages RSS feed configurations in Hive storage
class FeedConfigRepository {
  static const String _boxName = 'feed_configs';
  late Box<FeedConfig> _box;

  Future<void> init() async {
    _box = await Hive.openBox<FeedConfig>(_boxName);
    // Insert any built-in feed whose URL is not already in the box.
    // Runs on every init so newly added built-ins appear for existing users.
    // Feeds the user deleted stay gone; brand-new built-ins (new URL key) are
    // added because their key was never present before.
    for (final feed in FeedConfig.defaultFeeds) {
      if (!_box.containsKey(feed.url)) {
        await _box.put(feed.url, feed);
      }
    }
  }

  List<FeedConfig> getAll() => _box.values.where((f) => !f.removed).toList();

  List<FeedConfig> getEnabled() =>
      getAll().where((f) => f.enabled).toList();

  /// Includes removed feeds. For sync.
  List<FeedConfig> allStored() => _box.values.toList();

  FeedConfig? get(String url) => _box.get(url);

  /// Writes [feed] exactly as given. For sync; user edits use the methods below.
  Future<void> store(FeedConfig feed) async {
    await _box.put(feed.url, feed);
  }

  Future<void> addFeed(FeedConfig feed) async {
    await store(feed.copyWith(removed: false, pending: true));
  }

  Future<void> removeFeed(String url) async {
    final feed = _box.get(url);
    if (feed == null) return;
    await store(feed.copyWith(enabled: false, removed: true, pending: true));
  }

  Future<void> updateFeed(
      String oldUrl, String newUrl, String newName, int articleLimit) async {
    final feed = _box.get(oldUrl);
    if (feed == null) return;
    // If the URL changed, the old one is removed and the new one added
    if (oldUrl != newUrl) {
      await removeFeed(oldUrl);
    }
    await store(feed.copyWith(
      url: newUrl,
      name: newName,
      articleLimit: articleLimit,
      removed: false,
      pending: true,
    ));
  }

  Future<void> toggleFeed(String url, bool enabled) async {
    final feed = _box.get(url);
    if (feed != null && !feed.removed) {
      await store(feed.copyWith(enabled: enabled, pending: true));
    }
  }

  Future<void> resetToDefaults() async {
    for (final feed in allStored()) {
      if (!feed.isBuiltIn) {
        // Remove custom feeds
        if (!feed.removed) await removeFeed(feed.url);
      } else if (feed.removed || !feed.enabled) {
        // Restore and re-enable built-in feeds
        await store(
            feed.copyWith(enabled: true, removed: false, pending: true));
      }
    }
  }
}
