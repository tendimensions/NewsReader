import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:news_reader/models/feed_config.dart';
import 'package:news_reader/repositories/feed_config_repository.dart';
import 'package:news_reader/services/feed_sync.dart';
import 'package:news_reader/services/vault_client.dart';
import 'package:news_reader/utils/html_utils.dart';

/// Behaves like a server that implements the three feed tools.
class _FakeServer implements VaultClient {
  final Map<String, RemoteFeed> feeds = {};
  bool failRemove = false;
  void Function()? duringCall;

  List<RemoteFeed> _all() {
    duringCall?.call();
    return feeds.values.toList();
  }

  @override
  Future<List<RemoteFeed>> listFeeds() async => _all();

  @override
  Future<List<RemoteFeed>> addFeeds(List<RemoteFeed> added) async {
    for (final f in added) {
      feeds[f.url] = f;
    }
    return _all();
  }

  @override
  Future<List<RemoteFeed>> removeFeeds(List<String> urls) async {
    if (failRemove) throw VaultException('offline');
    for (final url in urls) {
      feeds[url] =
          RemoteFeed(url: url, name: url, enabled: false, removed: true);
    }
    return _all();
  }

  @override
  void close() {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _custom = 'https://example.com/custom.xml';
const _other = 'https://example.com/other.xml';

void main() {
  late Directory dir;
  late FeedConfigRepository repo;
  late _FakeServer server;

  setUpAll(() {
    if (!Hive.isAdapterRegistered(1)) Hive.registerAdapter(FeedConfigAdapter());
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('feed_sync');
    Hive.init(dir.path);
    repo = FeedConfigRepository();
    await repo.init();
    server = _FakeServer();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> sync({bool first = false}) =>
      FeedSync(repository: repo, client: server).run(firstSync: first);

  Future<void> add(String url) =>
      repo.addFeed(FeedConfig(url: url, name: 'Mine'));

  test('first device seeds an empty server, removals included', () async {
    final builtIn = FeedConfig.defaultFeeds.first.url;
    await add(_custom);
    await repo.removeFeed(builtIn);

    await sync(first: true);

    expect(server.feeds[_custom]!.removed, isFalse);
    expect(server.feeds[builtIn]!.removed, isTrue);
    expect(server.feeds.length, FeedConfig.defaultFeeds.length + 1);
    expect(repo.allStored().where((f) => f.pending), isEmpty);
  });

  test('a later device takes the server list and adds only new custom feeds',
      () async {
    final builtIn = FeedConfig.defaultFeeds.first.url;
    server.feeds[builtIn] =
        RemoteFeed(url: builtIn, name: 'Renamed', enabled: false);
    server.feeds[_other] = const RemoteFeed(url: _other, name: 'Other');
    await add(_custom);

    await sync(first: true);

    expect(server.feeds.keys, unorderedEquals([builtIn, _other, _custom]));
    expect(repo.get(builtIn)!.name, 'Renamed');
    expect(repo.get(builtIn)!.enabled, isFalse);
    expect(repo.get(builtIn)!.isBuiltIn, isTrue);
    expect(repo.get(_other)!.name, 'Other');
  });

  test('a custom feed removed on the server is not uploaded again', () async {
    server.feeds[_custom] =
        const RemoteFeed(url: _custom, name: 'x', removed: true);
    await add(_custom);

    await sync(first: true);

    expect(server.feeds[_custom]!.removed, isTrue);
    expect(repo.getAll().map((f) => f.url), isNot(contains(_custom)));
  });

  test('a removed built-in stays removed after a restart', () async {
    final builtIn = FeedConfig.defaultFeeds.first.url;
    await repo.removeFeed(builtIn);
    await repo.init();
    expect(repo.getAll().map((f) => f.url), isNot(contains(builtIn)));
  });

  test('a failed sync changes nothing and the edit is sent next time',
      () async {
    server.feeds[_other] = const RemoteFeed(url: _other, name: 'Other');
    await add(_custom);
    await repo.removeFeed(_custom);
    server.failRemove = true;

    await expectLater(sync(), throwsA(isA<VaultException>()));
    expect(repo.get(_other), isNull);
    expect(repo.get(_custom)!.pending, isTrue);

    server.failRemove = false;
    await sync();
    expect(server.feeds[_custom]!.removed, isTrue);
    expect(repo.get(_custom)!.pending, isFalse);
  });

  test('a changed URL removes the old one and adds the new one', () async {
    await add(_custom);
    await sync();
    await repo.updateFeed(_custom, _other, 'Moved', 7);

    await sync();

    expect(server.feeds[_custom]!.removed, isTrue);
    expect(server.feeds[_other]!.limit, 7);
    expect(repo.getAll().map((f) => f.url), isNot(contains(_custom)));
  });

  test('an edit made while syncing is kept', () async {
    await add(_custom);
    await sync();
    server.duringCall = () {
      server.duringCall = null;
      repo.toggleFeed(_custom, false);
    };

    await sync();

    expect(repo.get(_custom)!.enabled, isFalse);
    expect(repo.get(_custom)!.pending, isTrue);
  });

  test('a local address that is not a web URL is never sent', () async {
    await add('not a url');
    await sync();
    expect(server.feeds, isEmpty);
    expect(repo.get('not a url'), isNotNull);
  });

  test('titleFromText takes the first words and strips markup', () {
    expect(titleFromText('<p>Hello <b>there</b></p>'), 'Hello there');
    expect(titleFromText('word ' * 40)!.length, lessThanOrEqualTo(81));
    expect(titleFromText('word ' * 40), endsWith('word…'));
    expect(titleFromText(' <br/> '), isNull);
    expect(titleFromText(null), isNull);
  });
}
