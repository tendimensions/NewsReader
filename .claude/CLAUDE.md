# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Cross-platform news reader app built with Flutter (Dart SDK ^3.9.2). Aggregates articles from multiple RSS/Atom feed sources with deduplication. Targets **Android, iOS, Linux, and Windows** platforms.

**Package name**: `com.tendimensions.newsreader`

## Agent Instructions

See [AGENTS.md](../AGENTS.md) for agent workflow instructions.

## Skills

Task-specific guidance for common workflows:

| Skill | File | When to use |
|-------|------|-------------|
| Git workflow | [git/SKILL.md](git/SKILL.md) | Branching, committing, pushing, session wrap-up |
| Flutter development | [flutter/SKILL.md](flutter/SKILL.md) | Commands, builds, analysis, CI/CD |
| Hive storage | [hive/SKILL.md](hive/SKILL.md) | Model changes, adapter regeneration |
| Riverpod | [riverpod/SKILL.md](riverpod/SKILL.md) | Provider patterns, state management, anti-patterns |

## Common Commands

```bash
flutter pub get                          # Install / update dependencies
flutter analyze                          # Static analysis (run before every push)
flutter test                             # Run all tests
flutter test test/services/topic_classifier_test.dart   # Run a single test file
flutter test --plain-name "test name"    # Run a single test by name
dart run build_runner build --delete-conflicting-outputs   # Regenerate Hive adapters after model changes
```

Building (see [flutter/SKILL.md](flutter/SKILL.md) for CI details): `flutter build apk|ios|linux|windows`.

## Requirements

### State Management & Architecture
- **State management**: Riverpod
- **Local storage**: Hive (NoSQL box storage)
- **Architecture**: Provider/repository pattern with Riverpod

### UI/UX
- **Feed layout**: Single vertical scroll, reverse-chronological (newest first)
- **Search**: Search bar at top of feed
- **Article view**: Reader mode with HTML rendering (`flutter_html`), selectable/copyable text, open in browser, and bookmarking
- **Design system**: Material 3 with custom seed color
- **Dark mode**: System-aware by default with manual override toggle in settings
- **Platforms**: Android, iOS, Linux, Windows

### Data & Sources
- **Initial launch**: RSS feeds only (no NewsAPI key required)
- **Built-in feeds** (tech-focused): Ars Technica, The Verge, TechCrunch, Hacker News, Wired, MIT Technology Review, IEEE Spectrum, Engadget, 9to5Mac, Android Authority, Tom's Hardware, Slashdot, The Register, Lobsters, CNET
- **Feed customization**: Users can add/remove custom RSS feed URLs and toggle built-in feeds on/off via settings
- **Deduplication**: Combined strategy (URL + title similarity) via existing `NewsAggregatorService`

### Persistence (Hive)
- **Bookmarks**: Save articles for later reading
- **Offline cache**: Headlines + summaries cached for offline browsing
- **Settings**: Theme preference, feed configuration (enabled/disabled feeds, custom feed URLs), daily prefetch toggle

### Vault Sync

Bookmarking an article also files it in [mcp-vault](https://mcp.tendimensions.com) via the
server's `save_bookmark` tool, which fetches/enriches and writes a tagged document. Off by
default; enable it and set a bearer token under Settings → Vault Sync.

- **The article's own text and feed categories are sent**, so the server skips its fetch —
  better input than scraping, and immune to the paywalls and 404s that otherwise produce
  `fetch_failed` bookmarks.
- **An outbox (`vault_outbox` box) queues saves**, so bookmarking works offline. It drains on
  the next successful send; entries are dropped after 5 failed attempts.
- **Removing a bookmark does not delete the vault document.** The Hive bookmark is a reading
  queue; the vault copy is long-term memory. Different lifetimes, deliberately.
- **The token lives in platform secure storage**, never in Hive. Use a `BOOKMARK_TOKENS`-scoped
  token, which can only call `save_bookmark`.
- The same tool backs the CustomAddBookmark browser extension, so both clients write
  identically shaped documents.

### Not in Initial Release
- Push notifications
- NewsAPI.org integration (code exists in [lib/services/news_sources/news_api_source.dart](../lib/services/news_sources/news_api_source.dart), just not active)
- Full offline article content + image caching

## Tech Stack

- **Framework**: Flutter (uses-material-design)
- **Language**: Dart
- **State management**: Riverpod (`flutter_riverpod`)
- **Local storage**: Hive (`hive`, `hive_flutter`)
- **HTTP**: `http` package
- **RSS parsing**: `webfeed` package
- **HTML rendering**: `flutter_html` for article content with embedded HTML
- **URL launching**: `url_launcher` + WSL fallback for opening articles in browser
- **CI/CD**: CodeMagic ([codemagic.yaml](../codemagic.yaml), setup guide in [CODEMAGIC_SETUP.md](../CODEMAGIC_SETUP.md)). Triggered manually via [trigger-build.ps1](../trigger-build.ps1) / [trigger-build.sh](../trigger-build.sh) (bash counterpart, for non-Windows use), polled via [check-build.ps1](../check-build.ps1) / [check-build.sh](../check-build.sh). Both read `ApiKey`/`AppId` from a local, gitignored `app.info` file if not passed as flags.
- **Distribution**: Firebase App Distribution
- **Linting**: `flutter_lints` via [analysis_options.yaml](../analysis_options.yaml)

## Project Structure

```
lib/
├── main.dart                              # App entry point (Hive init, ProviderScope, theme)
├── models/
│   ├── article.dart                       # Article data model (Hive typeId: 0)
│   ├── article.g.dart                     # Generated Hive adapter
│   ├── feed_config.dart                   # RSS feed config model (Hive typeId: 1)
│   ├── feed_config.g.dart                 # Generated Hive adapter
│   ├── app_settings.dart                  # ThemePreference enum + AppSettings (Hive typeId: 2,3)
│   ├── app_settings.g.dart               # Generated Hive adapter
│   ├── vault_sync_entry.dart              # Outbox entry for vault push (Hive typeId: 4)
│   └── vault_sync_entry.g.dart            # Generated Hive adapter
├── providers/
│   ├── repositories_provider.dart         # Singleton repo providers (overridden in main)
│   ├── theme_provider.dart                # ThemeMode StateNotifier
│   ├── feed_provider.dart                 # Feed configs, aggregator, articles AsyncNotifier
│   ├── bookmarks_provider.dart            # Bookmarks StateNotifier
│   ├── article_state_provider.dart        # Read/unread + deleted article tracking
│   └── vault_provider.dart                # Pushes bookmarks to mcp-vault via an outbox
├── repositories/
│   ├── feed_config_repository.dart        # Hive-backed feed config CRUD + defaults
│   ├── bookmarks_repository.dart          # Hive-backed bookmark storage
│   ├── article_cache_repository.dart      # Hive-backed offline cache (max 200 articles)
│   ├── settings_repository.dart           # Hive-backed app settings
│   ├── article_state_repository.dart      # Hive-backed read/deleted article IDs
│   ├── vault_outbox_repository.dart       # Hive-backed queue of pending vault pushes
│   └── vault_token_store.dart             # Bearer token in platform secure storage
├── screens/
│   ├── feed_screen.dart                   # Main reverse-chron feed + search + bookmarks sheet
│   ├── article_screen.dart                # Reader mode article view (HTML rendering, selectable text)
│   ├── settings_screen.dart               # Theme toggle, feed management, add custom feeds
│   └── feed_discovery_screen.dart         # Paste a site URL, discover its RSS/Atom feed(s)
├── services/
│   ├── news_aggregator_service.dart       # Aggregator with deduplication strategies
│   ├── vault_client.dart                  # Minimal MCP Streamable HTTP client
│   ├── background_prefetch.dart           # Daily 7am background download (workmanager)
│   ├── feed_discovery_service.dart        # Autodiscovers feed URLs from a site's HTML <link> tags
│   ├── topic_classifier.dart              # Buckets an article into a topic (RSS categories, then keyword fallback)
│   └── news_sources/
│       ├── i_news_source.dart             # INewsSource interface
│       ├── news_api_source.dart           # NewsAPI.org implementation (future)
│       └── rss_news_source.dart           # RSS/Atom feed implementation
├── utils/
│   └── html_utils.dart                    # HTML entity decoding for feed content
└── widgets/
    └── article_card.dart                  # Article list item card widget
```

## Architecture

- **News source interface**: `INewsSource` in [lib/services/news_sources/i_news_source.dart](../lib/services/news_sources/i_news_source.dart) — implement this to add new sources
- **Aggregator**: `NewsAggregatorService` fetches from all sources in parallel, deduplicates, and provides filtering (by source count, source name, categories)
- **Deduplication strategies**: `url`, `title`, `titleSimilarity` (Levenshtein, >85% threshold), `combined` (recommended)
- **Topic classification**: `TopicClassifier` buckets each article into one of a fixed set of topics (AI & ML, Security, Mobile, etc.), preferring normalized RSS categories and falling back to keyword matching — powers grouping by topic in `FeedScreen`
- **Feed discovery**: `FeedDiscoveryService` fetches a pasted site URL, parses its HTML for `<link rel="alternate">` feed tags, and returns candidate feeds with sample titles for `FeedDiscoveryScreen`
- **Providers**: Riverpod providers expose aggregator, bookmarks, feed config, theme, and article cache state
- **Repositories**: Hive-backed repositories for bookmarks, feed configuration, cached articles, and settings

### Critical Riverpod Pattern

**Do not use `ref.watch` inside `AsyncNotifier.build()` for providers that change at interaction time** (e.g. `articleStateProvider`). When a watched dependency changes, Riverpod disposes and re-runs `build()` entirely — including any network fetches — and transitions through `AsyncLoading` first. This unmounts `ListView` widgets and loses scroll position.

Current intentional dependencies in `ArticlesNotifier.build()`:

- `ref.watch(newsAggregatorProvider)` — intentional, feed config changes should trigger a re-fetch
- `articleStateProvider` (read/deleted filtering) is **not** watched here; filtering happens in `FeedScreen`'s data callback instead

### Scroll Position Preservation

`FeedScreen` uses a `ScrollController` on the main `ListView`. This works because `FeedScreen`'s state stays mounted on the Navigator stack during article navigation. Any transition to `AsyncLoading` in `articlesProvider` would unmount the `ListView` and reset the controller — see the pattern above.

### Combined Feed Cap, Pagination, and Single-Feed Filtering

`articlesProvider` (`ArticlesNotifier`) merges all enabled feeds into one pool, sorts by date, and keeps only the top N (starts at 50). A feed that posts infrequently can be sorted out of that window entirely by busier feeds and never appear — this isn't a bug in that feed's parsing, it's the merge-then-cap design. Two things follow from this:

- **`loadMore()`** increases the window by 50 and re-fetches, without going through `AsyncLoading` (same discipline as the background-fetch pattern above — replacing state with `AsyncLoading` mid-scroll would unmount the `ListView`). `FeedScreen` shows this as a "Load 50 more" footer, and it returns `false` once a larger window stops yielding more articles. The real ceiling is the sum of each enabled feed's own configured "Articles to fetch" limit — raising the window past that sum has nothing further to fetch.
- **`singleFeedArticlesProvider`** (a `FutureProvider.family<List<Article>, String>` keyed by feed name) fetches one feed directly via its own `RssNewsSource`, bypassing both the combined cap and that feed's configured per-feed limit. `FeedScreen` switches to this provider whenever `feedFilterProvider` is set (via Settings' per-feed tap, or the "Filter by feed" option in the Group & Sort sheet) — filtering the already-capped `articlesProvider` list client-side would silently return nothing for a feed that got squeezed out.

### Offline Behavior and the Article Cache

- **Fetch errors are swallowed at every layer.** `RssNewsSource` catches per-feed failures and returns `[]`, and `NewsAggregatorService` catches per-source failures and returns `[]`. With no connectivity, `fetchArticles()` therefore *succeeds with an empty list* rather than throwing. `ArticlesNotifier`'s `catch` branches (which fall back to cached data) only fire on unexpected exceptions, not on being offline. Any code that assigns `state = AsyncData(articles)` after a fetch must check for an empty result first, or it blanks the feed even though the Hive cache is intact.
- **`ArticleCacheRepository.cacheArticles()` merges, never replaces.** It upserts by article id and trims to the newest 200 by `publishedAt`. A failed or empty fetch leaves the cache untouched; stories only age out when newer ones push them past the cap.
- **`ArticlesNotifier.build()` returns the cache immediately** and fetches in a `Future.microtask`, so cached articles are what the user sees first on every launch.
- **Daily 7am prefetch (Android + iOS only)** lives in [lib/services/background_prefetch.dart](../lib/services/background_prefetch.dart), built on `workmanager`. The task runs in its own isolate, and Hive is not safe to write from two isolates, so the task never writes `article_cache`. It writes to a separate `prefetch_inbox` box, and `main.dart` drains that into the cache at startup (`importPrefetched`) before scheduling. Keep that split if you extend it. The task identifier must match in three places: `BackgroundPrefetch.taskId`, `AppDelegate.swift`, and `BGTaskSchedulerPermittedIdentifiers` in `Info.plist`. iOS decides when the task actually runs, so 7am is a hint there. Desktop has no equivalent; `BackgroundPrefetch.supported` gates it.

## Important Notes

- **Before starting any work**: run `git pull` to ensure you are on the latest version of the current branch
- **Before triggering a CodeMagic build**: commit and push everything you want built. CodeMagic clones the remote branch — it has no visibility into a local working tree or unpushed commits, so "trigger a build" after only local edits silently builds the last pushed commit, not your changes. `trigger-build.sh`/`trigger-build.ps1` now refuse to run unless (a) the working tree is clean and local `HEAD` matches `origin/<Branch>`, and (b) `CHANGELOG.md`'s latest `## x.y.z` entry matches `pubspec.yaml`'s version and has actual notes under it (mirrors the extraction `codemagic.yaml`'s "Create release notes" step uses, so a stale changelog fails the same way it would silently ship). Bypass either check per-run with `-SkipGitCheck` / `-SkipChangelogCheck` (e.g. rebuilding an already-released commit) — don't reach for these by default.
- Firebase config files (`google-services.json`, `GoogleService-Info.plist`) are gitignored
- Tests live in `test/` mirroring `lib/` (models, services, utils) plus `widget_test.dart` — expand as features are built
- After modifying any Hive model, regenerate adapters — see [hive/SKILL.md](hive/SKILL.md)
- **No API keys needed** for initial release — app uses RSS feeds only
