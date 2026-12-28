import '../models/feed_config.dart';
import '../repositories/feed_config_repository.dart';
import 'vault_client.dart';

/// One run of keeping the local feed list and an MCP server's list in step.
///
/// Local edits are sent first, then the server's answer is applied. Nothing
/// local changes unless every call succeeds.
class FeedSync {
  final FeedConfigRepository repository;
  final VaultClient client;

  FeedSync({required this.repository, required this.client});

  /// [firstSync] is true when this device has not synced with this server
  /// before. An empty server is then seeded with the whole local list;
  /// otherwise the server wins and only custom feeds it lacks are added.
  Future<void> run({required bool firstSync}) async {
    final local = repository.allStored();
    // Taken before any network call, so an edit made while syncing is not
    // overwritten by the server's older answer.
    final before = {for (final f in local) f.url: f.signature};

    List<RemoteFeed>? remote;
    final List<FeedConfig> adds;
    final List<FeedConfig> removes;

    if (firstSync) {
      remote = await client.listFeeds();
      final known = {for (final f in remote) f.url};
      final seeding = remote.isEmpty;
      adds = local
          .where((f) =>
              !f.removed &&
              (seeding || (!f.isBuiltIn && !known.contains(f.url))))
          .toList();
      removes = seeding ? local.where((f) => f.removed).toList() : [];
    } else {
      final pending = local.where((f) => f.pending);
      adds = pending.where((f) => !f.removed).toList();
      removes = pending.where((f) => f.removed).toList();
    }

    // The server rejects a whole batch over one bad address, which would stop
    // every later sync. Such feeds stay local.
    final sendableAdds = adds.where((f) => _isWebUrl(f.url)).toList();
    final sendableRemoves = removes.where((f) => _isWebUrl(f.url)).toList();

    if (sendableAdds.isNotEmpty) {
      remote = await client.addFeeds([
        for (final f in sendableAdds)
          RemoteFeed(
            url: f.url,
            name: f.name,
            enabled: f.enabled,
            limit: f.articleLimit,
          ),
      ]);
    }
    if (sendableRemoves.isNotEmpty) {
      remote = await client.removeFeeds([for (final f in sendableRemoves) f.url]);
    }
    remote ??= await client.listFeeds();

    await _apply(remote, before);
  }

  Future<void> _apply(
      List<RemoteFeed> remote, Map<String, String> before) async {
    bool editedMeanwhile(FeedConfig f) =>
        f.pending && before[f.url] != f.signature;

    final answered = <String>{};
    for (final r in remote) {
      answered.add(r.url);
      final current = repository.get(r.url);
      if (current != null && editedMeanwhile(current)) continue;
      await repository.store(FeedConfig(
        url: r.url,
        name: r.name,
        enabled: r.enabled && !r.removed,
        isBuiltIn: current?.isBuiltIn ?? false,
        articleLimit: r.limit,
        removed: r.removed,
      ));
    }

    for (final f in repository.allStored()) {
      if (f.pending && !answered.contains(f.url) && !editedMeanwhile(f)) {
        await repository.store(f.copyWith(pending: false));
      }
    }
  }

  static bool _isWebUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }
}
