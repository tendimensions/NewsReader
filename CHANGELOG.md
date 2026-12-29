# Changelog

## 0.5.1

- Posts with no title and a blank description now get their headline from the full content instead of being dropped, for both RSS and Atom feeds.

---

## 0.5.0

- Optional feed sync with an MCP server (Settings, off by default). Feeds added, edited or removed on the server show up in the app, and the other way round.
- Posts published without a title are now shown, using their first words as the headline. They were skipped before.
- Posts in one feed whose links differ only after the `#` are no longer merged as duplicates.
- A removed built-in feed now stays removed. It used to come back at the next launch.

---

## 0.4.1

- Settings now shows the app version and build number at the bottom, so you can tell which build is installed.

---

## 0.4.0

- Fixed the feed going blank with no signal. Fetch failures are swallowed at every layer, so an offline refresh came back as a successful empty list and replaced the stories on screen, even though the offline cache was intact until the next launch. An empty result now leaves the cached stories showing.
- Added an optional daily download at 7am (Settings, Android and iOS). A background task fetches the latest 50 stories and the app merges them into the offline cache at the next launch, so there is something to read in a waiting room. It runs only with a network connection. Android runs it close to 7am; iOS chooses its own time and may run it later or skip a day. It is off by default.

---

## 0.3.0

- Fixed Atom feeds silently returning zero articles whenever an entry had a `<published>` tag (most do). Two bugs compounded: `webfeed` returns `AtomItem.published` as a raw unparsed string (unlike `.updated`, which it does parse), so assigning it to `Article.publishedAt` threw a `TypeError` for every entry; and a `.firstOrNull` call elsewhere in the same parser resolved to a `NoSuchMethodError` at runtime despite analyzing cleanly, because nothing in the file actually imported the extension providing it. Both exceptions were swallowed by a bare `catch { continue; }`, so the feed fetch reported success with zero articles instead of an error - it looked like a healthy feed with no content, not a bug.
- Filtering to a single feed — from Settings, or the new "Filter by feed" option in Group & Sort — now fetches that feed directly instead of searching the already-merged article list. The combined feed only keeps the top 50 most recent articles across every enabled source; an infrequently-updated feed's posts could get sorted out of that window entirely by busier feeds, so filtering down to it returned nothing even though the feed itself was healthy.
- Added a "Load 50 more" control at the bottom of the article list, so articles beyond the initial fetch are reachable instead of a fixed cutoff.
- Added `trigger-build.sh` / `check-build.sh`, bash counterparts to the existing PowerShell CodeMagic scripts, for triggering and polling builds outside Windows.
- `trigger-build` (both the bash and PowerShell versions) now refuses to run unless the working tree is committed and pushed to the target branch, and unless `CHANGELOG.md`'s latest entry matches `pubspec.yaml`'s version with real notes under it. CodeMagic builds whatever commit is already on the remote branch — an unpushed local change was silently building stale code with no indication anything was wrong.

---

## 0.2.2

- First release built for Android. The Android build had never succeeded on CI: Flutter's stable enforces toolchain floors the project sat below, each surfacing only once the previous one cleared - Gradle 8.12 to 8.14.5, Android Gradle Plugin 8.9.1 to 8.13.2, Kotlin 2.1.0 to 2.2.21. `flutter build apk` failed before compiling anything. iOS was unaffected throughout, which is why it went unnoticed.
- Pinned the CI toolchain: Flutter 3.47.2 on all three workflows, Xcode 26.4 on the two iOS ones. They were `stable` and `latest`, which is what let those floors move underneath the project with no change to the app. Upgrades are now deliberate - bump the pin, build, fix what surfaces.
- No app code changed in this release.

---

## 0.2.1

- A toast now confirms when a bookmark reaches the vault. The bookmark icon flipped immediately but the vault save takes several seconds, so there was no way to tell whether it landed. Success, "saved without enrichment", a queued retry, and a missing token each say so. The message shows over whichever screen you are on, since the save usually finishes after you have moved on from the article.

---

## 0.2.0

- Bookmarks now also save to the MCP vault. Bookmarking an article files it via the server's `save_bookmark` tool, which summarises it, extracts key facts, and tags it. Off by default — enable it and set a bearer token under Settings → Vault Sync.
- The article's own body text and feed categories are sent with the save, so the server skips its own page fetch. That works on articles behind paywalls or dead links, which would otherwise fail to enrich.
- Saves are queued, so bookmarking works with no signal. The queue drains automatically when a send succeeds, and Settings shows how many are waiting.
- Removing a bookmark leaves the vault document in place. The bookmark list is a reading queue; the vault copy is long-term memory.
- The vault token is held in the device keystore (iOS Keychain / Android EncryptedSharedPreferences), never in plain storage.
- RSS feed discovery by URL: paste a site address in Settings and the app finds its feeds.
- Clickable topic tags in the article reader: category chips on the article detail screen are now tappable when the category maps to a known topic bucket. Tapping a chip sets a topic filter on the feed, pops back to the feed list, and shows a dismissible filter chip so the user can clear it. Categories with no known bucket mapping render as non-interactive chips.

---

## 0.1.1

- Clickable section headers in grouped views (By Topic / By Source): tapping a header now instantly collapses or expands that section. A chevron icon (right when collapsed, down when expanded) shows the current state. The scroll-collapse behavior from pinned headers is unchanged.

## 0.0.10

- Article grouping & sorting: new Sort/Group button in the feed toolbar lets you switch between three modes:
  - **Chronological** — default newest-first flat list (unchanged)
  - **By Source** — sticky section headers, publications sorted alphabetically
  - **By Topic** — sticky section headers grouped by topic category (AI & ML, Security, Mobile, Hardware, Software & Dev, Policy & Law, Science & Space, Business); topics sorted by article count so the most active appear first
- Topic classification uses a two-layer strategy: RSS feed categories first (normalized), keyword taxonomy fallback for uncategorized articles
- Sort/Group button tints to the primary color when a non-default mode is active
- Search always shows a flat chronological list regardless of active grouping
- `trigger-build.ps1` now reads `ApiKey` and `AppId` from a local `app.info` file when not passed on the command line

---

## 0.0.9

- Fixed: Share button now works on iOS — passes the button's screen position as required by the iOS share sheet

---

## 0.0.8

- Swipe right on an article to bookmark/unbookmark it; swipe left continues to remove it from the feed
- Article state (read/deleted IDs) is now pruned automatically on each fetch, preventing unbounded local database growth

---

## 0.0.7

- Added 10 new built-in feeds: MIT Technology Review, IEEE Spectrum, Engadget, 9to5Mac, Android Authority, Tom's Hardware, Slashdot, The Register, Lobsters, CNET
- New built-in feeds are added automatically for existing users on next launch (no reinstall required)

---

## 0.0.6

- Fixed: iOS launch hang: app no longer silently freezes on a blank screen if initialization fails
- Hive database corruption now auto-recovers on next launch: only the corrupted box is wiped, preserving custom feeds, bookmarks, and settings in unaffected boxes
- Hive adapters guarded against double-registration on unexpected re-init
- Added NSAppTransportSecurity to iOS Info.plist to allow HTTP feed URLs
- Added global error handlers (FlutterError, PlatformDispatcher, runZonedGuarded) so any unhandled exception is logged and shown instead of silently dropped
- Initialization timeout (30 s) prevents infinite hang if Hive boxes stall

---

## 0.0.5

- Fixed: Scroll position now restored when returning from article view to the feed list

---

## 0.0.4

### Added

- RSS/Atom feed aggregation from built-in tech sources (Ars Technica, The Verge, TechCrunch, Hacker News)
- Reverse-chronological article feed with search
- Article reader mode with HTML rendering and selectable/copyable text
- Open articles in external browser
- Bookmark articles for later reading
- Custom RSS feed URLs via settings
- Toggle built-in feeds on/off
- Dark mode with system-aware default and manual override in settings
- Offline article cache (up to 200 articles)
- Material 3 design with custom seed color
