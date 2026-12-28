import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/feed_config_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/vault_token_store.dart';
import '../services/feed_sync.dart';
import '../services/vault_client.dart';
import 'feed_provider.dart';
import 'repositories_provider.dart';
import 'vault_provider.dart';

class FeedSyncState {
  final bool isSyncing;
  final String? lastError;

  const FeedSyncState({this.isSyncing = false, this.lastError});
}

final StateNotifierProvider<FeedSyncNotifier, FeedSyncState> feedSyncProvider =
    StateNotifierProvider<FeedSyncNotifier, FeedSyncState>((ref) {
  return FeedSyncNotifier(
    repository: ref.watch(feedConfigRepositoryProvider),
    settings: ref.watch(settingsRepositoryProvider),
    tokenStore: ref.watch(vaultTokenStoreProvider),
    onSynced: () => ref.read(feedConfigsProvider.notifier).reload(),
  );
});

class FeedSyncNotifier extends StateNotifier<FeedSyncState> {
  /// Short, because pull-to-refresh waits for the sync.
  static const Duration timeout = Duration(seconds: 15);

  final FeedConfigRepository _repository;
  final SettingsRepository _settings;
  final VaultTokenStore _tokenStore;
  final void Function() _onSynced;
  final VaultClient Function({required String serverUrl, required String token})?
      _clientFactory;

  Future<void>? _running;
  bool _again = false;

  FeedSyncNotifier({
    required FeedConfigRepository repository,
    required SettingsRepository settings,
    required VaultTokenStore tokenStore,
    required void Function() onSynced,
    VaultClient Function({required String serverUrl, required String token})?
        clientFactory,
  })  : _repository = repository,
        _settings = settings,
        _tokenStore = tokenStore,
        _onSynced = onSynced,
        _clientFactory = clientFactory,
        super(const FeedSyncState());

  /// Does nothing when feed sync is off. A call made while a sync is running
  /// causes one more run after it, so the newest edits are sent.
  Future<void> sync() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _once();
    } while (_again && mounted && state.lastError == null);
  }

  Future<void> _once() async {
    if (!_settings.settings.feedSyncEnabled) return;

    final token = await _tokenStore.read();
    if (!mounted) return;
    if (token == null) {
      state = const FeedSyncState(lastError: 'No token set');
      return;
    }

    state = const FeedSyncState(isSyncing: true);
    final url = _settings.settings.vaultServerUrl;
    final client = _clientFactory != null
        ? _clientFactory(serverUrl: url, token: token)
        : VaultClient(serverUrl: url, token: token, timeout: timeout);

    String? error;
    try {
      await FeedSync(repository: _repository, client: client)
          .run(firstSync: _settings.settings.feedSyncedServer != url);
      await _settings.setFeedSynced(url, DateTime.now());
      if (mounted) _onSynced();
    } catch (e) {
      debugPrint('[feed sync] $e');
      error = e is VaultException ? e.message : '$e';
    } finally {
      client.close();
    }
    if (mounted) state = FeedSyncState(lastError: error);
  }
}
