# NewsReader

A cross-platform news reader built with Flutter. Aggregates articles from multiple RSS/Atom feeds with deduplication, offline caching, bookmarking, and a clean Material 3 UI.

**Package**: `com.tendimensions.newsreader`
**Platforms**: Android, iOS, Linux, Windows

## Features

- Reverse-chronological feed with search
- Article grouping & sorting — switch between chronological, by source, or by topic category
- Built-in tech feeds (Ars Technica, The Verge, TechCrunch, Hacker News, and more)
- Add/remove custom RSS feed URLs; toggle built-in feeds on/off
- Article reader mode with HTML rendering, selectable text, open-in-browser, and bookmarking
- Offline cache (up to 200 articles)
- Material 3 design with system-aware dark mode and manual override
- Deduplication via URL + title-similarity matching

## Feed sync with an MCP server

Off by default. Under Settings, turn on "Sync feeds with MCP server" and set the server URL (Streamable HTTP) and a bearer token. The server needs three tools. Each answers with the whole list as JSON text:

```json
{"feeds": [{"url": "https://example.com/feed.xml", "name": "Example", "enabled": true, "limit": 5, "removed": false}]}
```

| Tool | Arguments | Behaviour |
|---|---|---|
| `feeds_list` | none | Returns the list |
| `feeds_add` | `{"feeds": [{"url", "name", "enabled", "limit"}]}` | Adds or updates by URL; restores a removed feed |
| `feeds_remove` | `{"urls": ["..."]}` | Marks feeds `removed`; the entries are kept |

The first device to sync with an empty server uploads its list. A device joining later takes the server's list and adds only its own custom feeds. Edits made offline are sent at the next sync.

## Tech Stack

| Concern | Library |
|---------|---------|
| UI framework | Flutter / Dart |
| State management | Riverpod |
| Local storage | Hive |
| RSS parsing | webfeed |
| HTML rendering | flutter_html |
| HTTP | http |
| URL launch | url_launcher |
| CI/CD | CodeMagic |
| Distribution | Firebase App Distribution |

## Getting Started

```bash
# Install dependencies
flutter pub get

# Run in debug mode
flutter run

# Run tests
flutter test

# Static analysis
flutter analyze
```

## Building

```bash
flutter build apk        # Android
flutter build ios        # iOS
flutter build linux      # Linux
flutter build windows    # Windows
```

## Project Structure

```
lib/
├── main.dart            # Entry point (Hive init, ProviderScope, theme)
├── models/              # Hive-annotated data models + generated adapters
├── providers/           # Riverpod providers
├── repositories/        # Hive-backed storage layer
├── screens/             # Feed, Article reader, Settings
├── services/            # NewsAggregatorService, RSS source, TopicClassifier
└── widgets/             # Shared UI components (ArticleCard)
```

## Documentation

| Document | Purpose |
|----------|---------|
| [.claude/CLAUDE.md](.claude/CLAUDE.md) | Full project guidance for Claude Code |
| [.claude/skills/GIT.md](.claude/skills/GIT.md) | Git workflow, branching, session wrap-up |
| [.claude/skills/FLUTTER.md](.claude/skills/FLUTTER.md) | Flutter commands, CI/CD, state patterns |
| [.claude/skills/HIVE.md](.claude/skills/HIVE.md) | Hive models, adapters, migrations |
| [AGENTS.md](AGENTS.md) | Agent workflow instructions |
| [CHANGELOG.md](CHANGELOG.md) | Release history |
| [CODEMAGIC_SETUP.md](CODEMAGIC_SETUP.md) | CI/CD setup guide |
| [SUGGESTED_FEEDS.md](SUGGESTED_FEEDS.md) | Curated RSS feed list |

## CI/CD

Builds run on CodeMagic. Three workflows are configured in [`codemagic.yaml`](codemagic.yaml):

- **`ios-workflow`** / **`android-workflow`** — triggered on push to `main`/`develop`
- **`dev-workflow`** — triggered on push/PR to any branch

Each workflow generates Hive adapters, runs analysis and tests, then builds and distributes via Firebase App Distribution.

To trigger a build manually, run [`trigger-build.ps1`](trigger-build.ps1) from PowerShell. It reads `ApiKey` and `AppId` from a local `app.info` file (gitignored) if not passed on the command line:

```powershell
.\trigger-build.ps1 -Branch main
.\trigger-build.ps1 -Branch main -Workflow ios-workflow
```

## Contributing

1. Branch from `main` using `git checkout -b your-branch`
2. Follow the git workflow in [`.claude/skills/GIT.md`](.claude/skills/GIT.md)
3. Run `flutter analyze` and `flutter test` before pushing

## License

To be determined.
