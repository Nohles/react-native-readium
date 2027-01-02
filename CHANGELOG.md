# 5.0.0-rc.52

### Features

- iOS: `hidesSelectionMenu` leaves out the system's text selection menu, so an
  app can draw its own. `onSelectionChange` now includes `rect`, where the
  selection sits in the view, and `clearSelection()` lets go of the selected
  text. Android keeps its own selection toolbar and reports no `rect`.

# 5.0.0-rc.51

### Fixes

- iOS: a book or comic stays visible while its screen animates away. The reader
  was torn down before iOS drew the closing screen, so the page often went
  blank first.

# 5.0.0-rc.50

### Fixes

- iOS: closing a reader no longer opens the same book again behind the next
  screen, which could end in an error alert there. An unchanged `file` sent
  while the book is open is ignored, and an open that finishes after the reader
  closed is dropped.
- iOS: error alerts and the VoiceOver page buttons have English text instead of
  raw keys such as `error_title`. A host app can still translate the keys in its
  `Localizable.strings`.

# 5.0.0-rc.49

### Performance

- Audiobook session state sends the publication's metadata only when it
  changes, instead of with every playback report (twice a second). On Android
  the metadata is no longer converted on every report either. `ReadiumAudio`
  fills it back in, so `getState()`, `subscribe()` and `useAudiobookPlayer`
  still always carry the publication, now as the same object between reports,
  until the session goes idle.

# 5.0.0-rc.48

### Fixes

- iOS audiobooks: uses Readium `3.9.1-nohles.3`, where cancelled loading
  requests stop downloading. Superseded byte ranges used to keep streaming,
  which slowed the start of playback on slow connections and could download a
  large file twice.

### Features

- Audiobook playback and session state carry an optional `isBuffering` flag.
  On iOS it is true from the moment playback is requested until the playback
  clock moves, so apps can show a buffering state instead of a Pause button at
  a frozen clock. Android leaves it unset.

# 5.0.0-rc.47

### Features

- Locators: `locations.cssSelector` on locators sent to the reader
  (decorations and `goTo`) now reaches the Swift and Kotlin toolkits, which
  search for the locator's text inside that element. A passage that appears
  more than once resolves to the intended copy. Locators the reader reports
  are unchanged.

# 5.0.0-rc.46

### Fixes

- Audiobooks (iOS): `ReadiumAudio.open` no longer reports the session as
  `paused` at 0:00 before the saved place is applied. The session stays
  `loading` until the opening seek finishes, and the first settled state
  carries the restored position.
- Audiobooks (iOS): an initial location whose href is not in the reading
  order falls back to its `totalProgression` instead of the beginning.
- Audiobooks (iOS): a publication that fails to open emits `error` instead
  of leaving `open` to time out.

# 5.0.0-rc.45

### Features

- Comics: double page pairs pages once for the whole publication, on iOS
  and Android. Wide pages (or `page: center`) show alone, the first page
  shows alone by default (`comicSpreadCoverAlone`), and `comicSpreadShift`
  flips that choice. Pages marked `readerSpread: "alone" | "pair"` follow
  those marks instead.
- Comics: pinch to zoom up to 4x in every mode. Taps still reach the host
  while zoomed; turning the page resets zoom.

### Fixes

- Comics: in double page, the locator names the last page of the visible
  spread, so finishing the final spread reaches 100%. Opening that locator
  shows the whole spread.
- Comics (Android): after a pinch, the finger left down keeps panning.
- Android: the library compiles again with Nitro 0.37.1 (`evaluateJavaScript`).

# 5.0.0-rc.44

### Fixes

- EPUB (iOS): page taps (`onTap`) keep working after a touch loses its end
  event. Previously one such touch stopped every later tap from being
  recognized until the reader was reopened.

# 5.0.0-rc.43

### Features

- `evaluateJavaScript(script)` runs a script in the EPUB page on screen and
  returns its result as a string (iOS and Android; web returns an empty
  string).

# 5.0.0-rc.42

### Fixes

- Comics (iOS): pages decoded before the first layout, or in paginated mode
  and then shown larger in a scroll mode, are re-decoded at their new display
  size instead of staying blurry.
- `comicBoundaryPages` can go from set to `undefined` (e.g. switching from a
  scroll mode to paged). React cleared the prop with `null`, which the Nitro
  view rejected with "Value is null, expected an Object".

# 5.0.0-rc.41

### Features

- Comics (iOS and Android): chapter boundary pages in scroll modes. Pass
  `comicBoundaryPages` to show a full-screen page before the first and after
  the last page, laid out like the web reader's: an optional "Finished"
  section, the adjacent chapter or an end-of-series message, and buttons.
  `onComicBoundaryChange` reports which boundary page fills the screen and
  `onComicBoundaryAction` reports button presses. Paged modes ignore them.
- Comics: moving past the last or first page with `goForward`/`goBackward`
  scrolls to the boundary page; jumping to a page keeps boundary pages out of
  view.
- Android: comic preferences pass `textColor` through to the reader.

# 5.0.0-rc.40

### Fixes

- Comics (iOS and Android): load streamed pages in reading order. The current
  page and the next three download first, four at a time, then the rest of the
  publication in order, two at a time, plus up to ten pages behind.
- Comics: cache streamed pages on disk in the app's cache directory (512 MB,
  oldest removed first), so scrolling back or reopening a chapter reads from
  disk. Downloaded and local publications read straight from the publication.
- Comics: size placeholders from each image's header as it downloads, so pages
  no longer jump when images appear. Only the changed page is re-laid out, and
  the current page stays in place.
- Comics: keep only pages near the current one decoded (two behind and four
  ahead in scroll mode, two either side when paging).
- iOS: decode comic pages off the main thread at display size instead of on
  the main thread at first draw, which removes scroll stutter.
- Comics: track the current page from its neighbours instead of measuring
  every page on each scroll event.

### Deprecations

- `imagePreloadAmount` is deprecated and ignored. The field stays in the API
  and the generated bindings so existing apps keep compiling.

# 5.0.0-rc.39

### Fixes

- iOS: keep EPUB and PDF content inside the horizontal safe area. Readium only
  applies the vertical safe area to reflowable text, so text ran under side
  insets such as the iPhone Duo status rail and the landscape notch. The strips
  beside the publication take the navigator's page color and follow theme
  changes. Comics stay full-bleed.

# 5.0.0-rc.38

Upgrade the examples to stable React Native 0.88.0, Expo SDK 58.0.14, and React
19.3.0. The public reader API is unchanged.

### Requirements

- Requires `react-native-nitro-modules` `^0.37.1`. The checked-in bindings are
  generated with nitrogen 0.37.1; update the runtime alongside this package.
- Development uses pnpm 10.34.7 and TypeScript 6.0.3, with one workspace lockfile.
- The Android examples use Kotlin 2.2.10, Gradle 9.4.1, AGP 9.2.1, SDK 37,
  NDK 27.1.12297006, and CMake 4.1.2. Kotlin stays aligned with Expo Modules V2;
  the library opts in to experimental time APIs for Kotlin 2.2 compatibility.

### Fixes

- Link every example to the workspace library and fix hoisted Metro, autolinking,
  and Hermes V1 compiler paths.
- Align the library NDK with the host app to prevent C++ runtime symbol failures.
- Preserve JNI-created implementations in optimized Android builds and construct
  reader ViewModels directly.
- Keep streamed Android resources uncompressed so image lengths and byte ranges
  stay reliable.
- Fix Windows native builds, generated font task dependencies, and duplicate
  Worklets packaging.
- Adopt scene-based iOS startup and expose reader controls to accessibility.
- Keep native Nitro audio imports out of web bundles and update web navigator
  listeners for the resolved Readium version.
- Handle both Expo Kotlin templates, refresh managed desugaring dependencies,
  and configure sample HTTP access through supported plugin options.
- Rebuild JavaScript and declarations before publishing. Remove CircleCI and
  obsolete Yarn/bootstrap files; update the Git hooks and documentation to pnpm.
- Keep the unsupported Android `linkColor` warning independent of toolkit versions.

# 5.0.0-rc.37

### Bug Fixes

* Rebuild the published JavaScript and declaration files before release. The rc.36 tarball included `setNowPlayingMetadata` in source and native code but omitted it from the generated JavaScript and types.

# 5.0.0-rc.36

### Bug Fixes

* iOS decoration groups now reconcile their full visible state in order. Removing automatic highlights or changing their frequency clears stale paint without reopening the reader.

# 5.0.0-rc.35

Android/iOS parity pass, plus the audiobook-open fix. Consumes the byte-range fix
in [Nohles/kotlin-toolkit#1](https://github.com/Nohles/kotlin-toolkit/pull/1),
which the Android EPUB navigator depends on for ranged resources.

### Bug Fixes

**Android — the interaction and audiobook surface that was declared but never
implemented**

* `onTap` now fires. It was declared on the spec with zero call sites, so comic tap
  zones and tap-to-toggle-chrome were dead on Android while working on iOS. A JS
  gesture layer cannot substitute: the native reader consumes the touch before it
  reaches React Native.
* `search` / `searchNext` run off the main looper. Both do file and network I/O
  and were dispatched on the UI thread.
* `audiobookBookmarks` and `onAudiobookBookmarkChange` are wired; the session owns
  the list and publishes `add`/`update`/`remove`.
* `ReadiumAudio.goForward`/`goBackward` are chapter-aware, matching
  `AudiobookViewController.seekToNext/PreviousChapter` including its
  "restart the current chapter" rule. They were reading-order item skips, so the
  player's Previous/Next behaved differently per platform.
* `setNowPlayingInfoEnabled` and `setNowPlayingMetadataEnabled` are no longer
  `= Unit`. The info flag controls whether `AudiobookMediaService` runs; the
  metadata flag selects a `MediaMetadataProvider`. Both differences from iOS are
  documented in the source.
* `reopenActiveAudiobook` is honoured.
* Unsupported formats now fail with an accurate reason instead of opening into an
  empty reader (EPUB `allAreHTML` gate), and an unsupported URL scheme is reported
  as such instead of "File does not exist".
* Comic page turns no longer destroy and recreate the scroll container, and page
  decoding is downsampled to the target size. A 2000x2800 page previously decoded
  at full resolution while several stayed alive in the preload window, which
  reliably hit `OutOfMemoryError` on a mid-range device.
* The 500ms selection poll no longer runs on fragments whose navigator cannot hold
  a selection.
* Metadata conversion matches iOS: contributors populate the same three fields,
  dates are ISO-8601 on both, and an opaque decoration tint is `#RRGGBB` rather
  than always `#AARRGGBB`.
* `ensureService` no longer fails silently when the host context is not a
  `ThemedReactContext`; the reader used to render an empty view with no diagnostic.

**Audiobook open — two real bugs, both only visible on a real publication**

* `DefaultHttpClient` left `connectTimeout` and `readTimeout` null, and null means
  `HttpURLConnection`'s default — for `readTimeout` that is 0, i.e. infinite. A
  connection that stalled mid-read never returned *and never errored*, so the
  session sat in `loading` forever and the host's deadline expired with nothing to
  report. Bounded at 30s connect / 60s read. `readTimeout` is the gap *between*
  reads rather than a cap on total transfer, so a generous value is safe for a
  multi-gigabyte publication.
* The open was reported as a timeout because `ready` is conflated away. The native
  session is a `StateFlow`, which guarantees the *latest* value, not every value.
  `ready` is emitted and then superseded almost immediately by `paused`, so a
  collector never observes it — while `ReadiumAudio.open` waited for exactly
  `ready`. Every audiobook open ended in "Timed out waiting for audiobook session"
  even though the publication opened in well under a second. It now waits for the
  session to be *settled*: anything that is not `idle` or `loading`.

**iOS**

* Changing `file` on a mounted `ReadiumView` replaces the reader. It was ignored,
  so a host reusing one view for a second publication kept showing the first.
* `onSelectionChange` is emitted. It was declared and documented as working but
  never fired anywhere.
* The comic reader emits taps. It is a bare `UIViewController` over a
  `UIScrollView`, so it never received the shared `.tap` observer.

### Features

* `ReadiumAudio` gains `setBookmarks`, `addBookmark`, `updateBookmark`,
  `removeBookmark` and `subscribeBookmarks`, implemented on both platforms. iOS
  could only emit bookmark changes from its own native UI, so a host-rendered
  player had no way to drive bookmarks on Android at all.
* `ReadiumAudio.setNowPlayingMetadata` supplies the descriptive now-playing fields
  (title, artist, album, artwork) on both platforms, so a host no longer needs to
  reach for `MPNowPlayingInfoCenter` directly on one platform only.

### Chores

* Removed the Readium 2 era `fragment_fxllayout_*` / `viewpager_fragment_epub`
  layouts, which reference classes that no longer exist.
* Removed `ContentResolverUtil` and `FragmentFactory` (referenced by nothing), the
  permanently-hidden `PositionLabelManager` subsystem, `ReaderService.Event`, and
  `BaseReaderFragment.getCurrentSelection`.
* Dropped unused Gradle dependencies inherited from a Readium 2 example app —
  Room, jsoup, Picasso, joda-time, Timber, and the navigation / paging /
  recyclerview / viewpager2 / webkit / material / cardview / browser stack —
  which were shipping into every consumer's APK.
* Removed the unreachable `AudioModule` / `AudioViewController` and
  `ios/Readium.xcodeproj`, which referenced three files that do not exist.
* `publish-kotlin-toolkit-maven-local.sh` now publishes every
  `org.readium.kotlin-toolkit` coordinate `android/build.gradle` declares and fails
  if any is missing. The two pdfium adapters were absent, so Gradle silently
  resolved them from Maven Central while everything else came from the fork — PDF
  was the only format linked against a different toolkit.

# Unreleased (after 5.0.0-rc.33)

This release closes the Android/iOS parity gaps. Nothing here changes the JS
API surface except where noted as a feature.

### Bug Fixes

**Android — declared but never implemented**

* **android:** `onTap` now fires. It was declared on the spec with zero call
  sites, so comic tap zones and tap-to-toggle-chrome were dead on Android while
  working on iOS. Registering a `VisualNavigator` InputListener is the fix; a JS
  gesture layer cannot substitute because the native reader consumes the touch
  before it reaches React Native.
* **android:** `search` and `searchNext` run off the main looper. Both do file
  and network I/O, and both were dispatched on the UI thread.
* **android:** `audiobookBookmarks` and `onAudiobookBookmarkChange` are wired.
  The session owns the list and publishes `add`/`update`/`remove`.
* **android:** `ReadiumAudio.goForward`/`goBackward` are chapter-aware, matching
  iOS including its "restart the current chapter" rule. They were reading-order
  item skips, so the player's Previous/Next behaved differently per platform.
* **android:** `setNowPlayingInfoEnabled` and `setNowPlayingMetadataEnabled` are
  no longer `= Unit`. The info flag controls whether `AudiobookMediaService`
  runs; the metadata flag gates descriptive metadata. Both differences from iOS
  are documented in the source.
* **android:** `reopenActiveAudiobook` is honoured.
* **android:** unsupported publication formats now fail with an accurate reason
  instead of opening into an empty reader (EPUB `allAreHTML` gate), and an
  unsupported URL scheme is reported as such instead of "File does not exist".
* **android:** comic page turns no longer destroy and recreate the scroll
  container, and page decoding is downsampled to the target size. A 2000x2800
  page previously decoded at full resolution while several stayed alive in the
  preload window, which reliably hit `OutOfMemoryError` on a mid-range device.
* **android:** the 500ms selection poll no longer runs on fragments whose
  navigator cannot hold a selection.
* **android:** metadata conversion matches iOS — contributors populate the same
  three fields, dates are ISO-8601 on both, and an opaque decoration tint is
  `#RRGGBB` rather than always `#AARRGGBB`.
* **android:** `ensureService` no longer fails silently when the host context is
  not a `ThemedReactContext`; the reader used to render an empty view with no
  diagnostic.

**iOS**

* **ios:** changing `file` on a mounted `ReadiumView` replaces the reader. It was
  ignored, so a host reusing one view for a second publication kept showing the
  first and had to remount by hand.
* **ios:** `onSelectionChange` is emitted. It was declared and documented as
  working but never fired anywhere, so the dictionary controller had no
  selection on iOS.
* **ios:** the comic reader emits taps. It is a bare `UIViewController` over a
  `UIScrollView`, so it never received the shared `.tap` observer that
  `ReaderViewController` installs.
* **ios:** selection-action update now says what a caller should do rather than
  only printing that it did nothing.

### Features

* `ReadiumAudio` gains `setBookmarks`, `addBookmark`, `updateBookmark`,
  `removeBookmark` and `subscribeBookmarks`, implemented on both platforms.
  iOS could only emit bookmark changes from its own native UI, so a host-rendered
  player had no way to drive bookmarks on Android at all.
* `ReadiumAudio.setNowPlayingMetadata` supplies the descriptive now-playing
  fields (title, artist, album, artwork) on both platforms, so a host no longer
  needs to reach for `MPNowPlayingInfoCenter` directly on one platform only.

### Chores

* Removed the Readium 2 era `fragment_fxllayout_*` / `viewpager_fragment_epub`
  layouts, which reference classes that no longer exist and only generated unused
  ViewBinding classes.
* Removed `ContentResolverUtil` and `FragmentFactory` (referenced by nothing),
  the permanently-hidden `PositionLabelManager` subsystem and its colour
  plumbing, `ReaderService.Event`, and `BaseReaderFragment.getCurrentSelection`.
* Dropped unused Gradle dependencies inherited from a Readium 2 example app —
  Room, jsoup, Picasso, joda-time, Timber, and the navigation / paging /
  recyclerview / viewpager2 / webkit / material / cardview / browser stack — which
  were shipping into every consumer's APK.
* Removed the unreachable `AudioModule` / `AudioViewController` (235 lines) and
  `ios/Readium.xcodeproj`, which referenced three files that do not exist.
* `scripts/publish-kotlin-toolkit-maven-local.sh` publishes every
  `org.readium.kotlin-toolkit` coordinate `android/build.gradle` declares, and
  fails if any is missing. The two pdfium adapters were absent, so Gradle
  silently resolved them from Maven Central while everything else came from the
  fork — PDF was the only format linked against a different toolkit. The script
  also resolves the JetBrains Runtime 21 the toolkit requires and the Android SDK
  itself, and reports where it looked when it cannot.

# 5.0.0-rc.29 (2026-07-28)

### Bug Fixes

* **ios:** allow apps to own Now Playing metadata without competing updates



# [5.0.0-rc.27](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.19...v5.0.0-rc.27) (2026-06-20)



# [5.0.0-rc.19](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.18...v5.0.0-rc.19) (2026-05-28)



# [5.0.0-rc.18](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.17...v5.0.0-rc.18) (2026-05-26)



# [5.0.0-rc.17](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.16...v5.0.0-rc.17) (2026-03-05)


### Features

* **android:** upgrade nitrogen to fix android issues ([3354e7e](https://github.com/nohles/react-native-readium/commit/3354e7eb49b0594113a62c914719b2fd14e393a6))



# [5.0.0-rc.16](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.15...v5.0.0-rc.16) (2026-02-26)


### Bug Fixes

* **web:** sanitize initialLocation for back compat with old locators lacking position ([cbcf45f](https://github.com/nohles/react-native-readium/commit/cbcf45f7a448540d80830cbc458652d8b02c7cbb))



# [5.0.0-rc.15](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.14...v5.0.0-rc.15) (2026-02-25)


### Bug Fixes

* **web:** fix an issue with the web build due to newer [@readium](https://github.com/readium) versions ([c1e9026](https://github.com/nohles/react-native-readium/commit/c1e90269f2e9762aa30275e3b6569db508b5fea9))
* **web:** fix various issues with readium web by upgrading the readium packages ([52dc0c4](https://github.com/nohles/react-native-readium/commit/52dc0c443db251819f18675b8e982dad45c29396))



# [5.0.0-rc.14](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.13...v5.0.0-rc.14) (2026-02-25)


### Bug Fixes

* **android, ios:** unify sepia theme colors across platforms ([1e92b3a](https://github.com/nohles/react-native-readium/commit/1e92b3a1a957f558da55ded6839efc62ff6ca076))



# [5.0.0-rc.13](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.12...v5.0.0-rc.13) (2026-02-25)


### Bug Fixes

* **web:** fix an issue with improper navigator teardown on web ([76fe730](https://github.com/nohles/react-native-readium/commit/76fe7308b563f9b3ecc93615613015261f3eabcd))



# [5.0.0-rc.12](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.11...v5.0.0-rc.12) (2026-02-25)


### Features

* **android, ios, web:** replace location prop with imperative goTo() ref method ([0ce0635](https://github.com/nohles/react-native-readium/commit/0ce06355060c69736afb8d81cfb7dfe2a18be9b5))


### BREAKING CHANGES

* **android, ios, web:** Navigation is now imperative only via ref.current.goTo(locator), matching the
existing goForward()/goBackward() pattern. The useLocationObserver hook (web) is removed. Initial
position on mount is still handled via File.initialLocation.



# [5.0.0-rc.11](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.10...v5.0.0-rc.11) (2026-02-25)


### Bug Fixes

* **web:** do not ignore location changes within hrefs and containing totalProgression (as bookmarks might) ([c5272f7](https://github.com/nohles/react-native-readium/commit/c5272f7f87182a6900ee95e1ad967d5bf12c91bb))
* **web:** if the manifests links to positions, use those for the positionArray ([48b9503](https://github.com/nohles/react-native-readium/commit/48b9503251c68ad47246a43796e0dbd1183e8a41))



# [5.0.0-rc.10](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.9...v5.0.0-rc.10) (2026-02-24)


### Features

* **android, ios, web:** reimplement nested sub-navigation for ToC in nitro ([79c3329](https://github.com/nohles/react-native-readium/commit/79c33297e28c47a024c3f2d07d2ba961781bff2d))


### BREAKING CHANGES

* **android, ios, web:** Several fields dropped from Link (templated, type, height, width, bitrate,
duration, alternates). `rel`s changed from `Set<string>` to `string[]`



# [5.0.0-rc.9](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.8...v5.0.0-rc.9) (2026-02-19)


### Bug Fixes

* **android:** fix an issue with 16kb page sizes on android ([630e3b7](https://github.com/nohles/react-native-readium/commit/630e3b73441ac4fcb6226303672fd7a97acd2d17))



# [5.0.0-rc.8](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.7...v5.0.0-rc.8) (2026-02-17)


### Bug Fixes

* **android:** fix runtime exception due to incorrect thread access ([f82c3f7](https://github.com/nohles/react-native-readium/commit/f82c3f7afc3e6dbe52136e7a0a07b7730817d29b))



# [5.0.0-rc.7](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.6...v5.0.0-rc.7) (2026-02-17)


### Bug Fixes

* **android, ios:** cleanup reader views when unmounted ([e5e72a6](https://github.com/nohles/react-native-readium/commit/e5e72a65d9b4a84dc6b87cd9d7d2bedeb55e3736))



# [5.0.0-rc.6](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.5...v5.0.0-rc.6) (2026-02-12)


### Bug Fixes

* **android:** fix an issue with android where switching between epubs wasn't working ([f3062a5](https://github.com/nohles/react-native-readium/commit/f3062a5c3390c878772f460571e980fa4d8bb292))



# [5.0.0-rc.5](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.4...v5.0.0-rc.5) (2026-02-12)


### Bug Fixes

* **android, ios:** fix an issue with fragment parsing and remove dead code ([5fe514d](https://github.com/nohles/react-native-readium/commit/5fe514d6856f945781c06e6f65ffe33399be461e))



# [5.0.0-rc.4](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.3...v5.0.0-rc.4) (2026-02-12)


### Bug Fixes

* **android, ios:** fix an selectionAction props causing rendering issues ([1d1ff03](https://github.com/nohles/react-native-readium/commit/1d1ff039fe06150e14806244c4193a77c8df4acf))



# [5.0.0-rc.3](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.2...v5.0.0-rc.3) (2026-02-12)


### Bug Fixes

* **ios:** fix an install issue due to missing scripts in the npm distribution ([04388a3](https://github.com/nohles/react-native-readium/commit/04388a33352a6fe3fe8f8933644f89b04f98807b))



# [5.0.0-rc.2](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.1...v5.0.0-rc.2) (2026-02-12)


### Features

* **ios, android:** fix some runtime errors, add install helper scripts, update docs ([7e8bbad](https://github.com/nohles/react-native-readium/commit/7e8bbad39c20c3f46ffb419140df81dbfe18254a))


### BREAKING CHANGES

* **ios, android:** update your Podfile and use the `readium_pods` and `readium_post_install` helpers



# [5.0.0-rc.1](https://github.com/nohles/react-native-readium/compare/v5.0.0-rc.0...v5.0.0-rc.1) (2026-02-11)


### Features

* **android, ios:** add the ability to manage decorators ([8cdfa74](https://github.com/nohles/react-native-readium/commit/8cdfa745a685937ebc256439ac2e9f13e1480ee6))
* **android, ios:** update implementation to use nitro ([53c5e4c](https://github.com/nohles/react-native-readium/commit/53c5e4cb2d3ecc42ea41b936d04aa846d86cb68e))


### BREAKING CHANGES

* **android, ios:** you'll need to add `react-native-nitro-modules` which is now a
react-native-nitro-modules of this library



# [5.0.0-rc.0](https://github.com/nohles/react-native-readium/compare/v4.0.1...v5.0.0-rc.0) (2026-01-20)


### Bug Fixes

* **web:** fix typescript errors in web ([f8c1137](https://github.com/nohles/react-native-readium/commit/f8c1137af8a0cc7a76e94aca21ca2b8adbce49e6))
* **web:** update stylesheet urls to avoid redirect issue ([#98](https://github.com/nohles/react-native-readium/issues/98)) ([005274d](https://github.com/nohles/react-native-readium/commit/005274d59fd6260f4ac7579cfa1220cff72fb105))


### Features

* **android, example, src:** upgrade library to be compatible with react-native 0.83.x ([13df342](https://github.com/nohles/react-native-readium/commit/13df342d29e6a461743d052c43286950790c8b3a))
* **android, ios, web:** emit all book metadata via onPublicationReady callback ([d99a813](https://github.com/nohles/react-native-readium/commit/d99a8134d03979c637e935be506ecb0e808589e8)), closes [#67](https://github.com/nohles/react-native-readium/issues/67)
* **android, web:** add page numbers on android and web for parity with ios ([3931e6e](https://github.com/nohles/react-native-readium/commit/3931e6ebf36b087ce2738384fb99a2b06934ef57)), closes [#25](https://github.com/nohles/react-native-readium/issues/25)
* **android:** upgrade kotlin-toolkit to v3.1 ([#103](https://github.com/nohles/react-native-readium/issues/103)) ([4dba322](https://github.com/nohles/react-native-readium/commit/4dba32209bf23740242205baaf7f3f0841522cc1))
* **apps:** split the web and native examples into separate apps for clarity ([cd80ec1](https://github.com/nohles/react-native-readium/commit/cd80ec1cbfcc7f35c2fdfc865a4d1567c1a44b1f))
* **ios:** upgrade ios implementation to use v3 of readiums swift-toolkit ([#96](https://github.com/nohles/react-native-readium/issues/96)) ([db56fba](https://github.com/nohles/react-native-readium/commit/db56fba6d801d42f288b69a5b4d3e507a08c463d))
* **web:** migrate from @d-i-t-a/reader to readium's ts-toolkit ([cac915d](https://github.com/nohles/react-native-readium/commit/cac915deb74d243d25f4f6298f4eb52d9029ca57))


### BREAKING CHANGES

* **android, ios, web:** onTableOfContents has been removed and replaced with onPublicationReady
* **web:** while the migration from @d-i-t-a/reader to ts-toolkit should be mostly
transparent, you should verify that everything in your app is working properly.
* **ios:** Old v2.6 pods are not compatible anymore with this version. You should update Podfile and use v3.5 pods
* **ios:** [Migration of HREFs and Locators (bookmarks, annotations, etc.)](https://github.com/readium/swift-toolkit/blob/develop/docs/Migration%20Guide.md#migration-of-hrefs-and-locators-bookmarks-annotations-etc)

Co-authored-by: tyukesz <nagy.szabolcs@sonrisa.hu>



## [4.0.1](https://github.com/nohles/react-native-readium/compare/v4.0.0...v4.0.1) (2025-09-12)


### Bug Fixes

* **android:** ensure we don't reset preferences on updates ([#91](https://github.com/nohles/react-native-readium/issues/91)) ([ce96f13](https://github.com/nohles/react-native-readium/commit/ce96f1388987ceda90e7ef9251705d6787b51b3b))



# [4.0.0](https://github.com/nohles/react-native-readium/compare/v3.0.2...v4.0.0) (2025-09-08)


### Bug Fixes

* **android, ios:** Improve detection of Links when changing navigator location ([#82](https://github.com/nohles/react-native-readium/issues/82)) ([9bc2e4a](https://github.com/nohles/react-native-readium/commit/9bc2e4acc59af0c915fbddaad3375daa3f0b017d))
* **ios:** add guards to superview and viewControllers to avoid crash ([#90](https://github.com/nohles/react-native-readium/issues/90)) ([a85a065](https://github.com/nohles/react-native-readium/commit/a85a065dc8956c5a03f59f2be379e6ee7f1e02ae))


### Features

* **ios, android, web:** Move from deprecated UserSettings API to the new Preferences API ([#80](https://github.com/nohles/react-native-readium/issues/80)) ([784f7fe](https://github.com/nohles/react-native-readium/commit/784f7fe072f12bfdc8ff8e8c2ea1109e007619a0)), closes [#79](https://github.com/nohles/react-native-readium/issues/79)


### BREAKING CHANGES

* **ios, android, web:** This update moves the library to the newer Preferences API for managing the reader font size, theme, etc.



## [3.0.2](https://github.com/nohles/react-native-readium/compare/v3.0.1...v3.0.2) (2025-05-20)



## [3.0.1](https://github.com/nohles/react-native-readium/compare/v3.0.0...v3.0.1) (2025-03-05)


### Bug Fixes

* **android:** fix android build errors in newer versions of react-native ([487febb](https://github.com/nohles/react-native-readium/commit/487febbb7ef7e16fc39db3594bbef10a61f28b07))



# [3.0.0](https://github.com/nohles/react-native-readium/compare/v2.0.2...v3.0.0) (2025-02-11)


### Bug Fixes

* **android:** remove tap toggles ui visibility ([81ca01a](https://github.com/nohles/react-native-readium/commit/81ca01a4f38e2fb451023ce4aae31985f3613eb1))


### BREAKING CHANGES

* **android:** Tapping will no longer toggle the system ui visibility.



## [2.0.2](https://github.com/nohles/react-native-readium/compare/v2.0.1...v2.0.2) (2024-10-08)


### Bug Fixes

* **web:** Handle location not defined in reading order ([080b4a9](https://github.com/nohles/react-native-readium/commit/080b4a911bea77ae174face2cf24b90ae0d58b32))



## [2.0.1](https://github.com/nohles/react-native-readium/compare/v2.0.0...v2.0.1) (2024-10-03)


### Bug Fixes

* **web:** estimate the totalProgression if it is not provided ([3d849dc](https://github.com/nohles/react-native-readium/commit/3d849dc01cb23298acdfbfecead84c084bd4b1b2))



# [2.0.0](https://github.com/nohles/react-native-readium/compare/v2.0.0-rc.2...v2.0.0) (2024-09-10)


### Bug Fixes

* **web:** update reader when file url changes ([21eda29](https://github.com/nohles/react-native-readium/commit/21eda2950ba01469220549387bbfc9f74b2e9047))



# [2.0.0-rc.2](https://github.com/nohles/react-native-readium/compare/v2.0.0-rc.1...v2.0.0-rc.2) (2024-07-29)


### Bug Fixes

* **android:** don't set the brightness of the activity. instead rely on device/app settings ([8af916b](https://github.com/nohles/react-native-readium/commit/8af916b86a3c42a9abc02a63aa239fa6e8c4e8a5))
* **readiumview:** fix an issue when no forwardRef is passed on Android ([bbc1967](https://github.com/nohles/react-native-readium/commit/bbc1967d0278db6ba1af4948f5afd67d2a4d12b5))
* **ReadiumView:** fix react warning regarding forwardRefs ([45792e6](https://github.com/nohles/react-native-readium/commit/45792e6f92e9526282c1fc2e6d5f8f57e199ecd7))



# [2.0.0-rc.0](https://github.com/nohles/react-native-readium/compare/v1.2.1...v2.0.0-rc.0) (2024-07-26)


### Features

* **android, example:** upgrade react-native support to 0.74.3 and android to kotlin-toolkit@2.4.1 ([1479382](https://github.com/nohles/react-native-readium/commit/1479382214d1acd59d7f76690d933459c745c5c7))



## [1.2.1](https://github.com/nohles/react-native-readium/compare/v1.2.0...v1.2.1) (2023-05-10)


### Bug Fixes

* **web:** restructure reader imports in order to fix SSR ([37a2e6a](https://github.com/nohles/react-native-readium/commit/37a2e6ae8380b902f8e2b38b46e027b1965bfde6))



# [1.2.0](https://github.com/nohles/react-native-readium/compare/v1.1.0...v1.2.0) (2022-12-14)


### Features

* **web:** remove next and previous buttons in favor of a ref api ([0e03366](https://github.com/nohles/react-native-readium/commit/0e033667eef2abf06dfb949ef831b68f9dc51d2c))



# [1.1.0](https://github.com/nohles/react-native-readium/compare/v1.0.4...v1.1.0) (2022-12-10)


### Features

* **web:** add basic web implementation and example ([d55a457](https://github.com/nohles/react-native-readium/commit/d55a457b71213de4536294709788b50b74076622))



## [1.0.4](https://github.com/nohles/react-native-readium/compare/v1.0.3...v1.0.4) (2022-12-06)


### Bug Fixes

* **android:** fix an issue resulting in initial android settings not being applied correctly ([9f48874](https://github.com/nohles/react-native-readium/commit/9f488746759f51effdbf62b3da1ffe036369bffd))



## [1.0.3](https://github.com/nohles/react-native-readium/compare/v1.0.2...v1.0.3) (2022-12-05)


### Bug Fixes

* **android, ios:** allow location and initialLocation to be either Link or Locator objects ([ebc1030](https://github.com/nohles/react-native-readium/commit/ebc103075d305bcdf8db263d7455d5b07536288b))



## [1.0.2](https://github.com/nohles/react-native-readium/compare/v1.0.1...v1.0.2) (2022-12-01)


### Bug Fixes

* **android:** fix android release builds by adding networking security config ([f9b0ff8](https://github.com/nohles/react-native-readium/commit/f9b0ff80676f9e673352546857faab2163e8a1bb))



## [1.0.1](https://github.com/nohles/react-native-readium/compare/v1.0.0...v1.0.1) (2022-12-01)


### Bug Fixes

* **android:** update readium dependencies to deal with removed nanohttpd dependency ([764f6eb](https://github.com/nohles/react-native-readium/commit/764f6ebc1de0ddd509b7ca89dd736eace4348d3d))



# [1.0.0](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.10...v1.0.0) (2022-08-22)



# [1.0.0-alpha.10](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.9...v1.0.0-alpha.10) (2022-04-05)


### Bug Fixes

* **android, ios:** fix an issue with background color not staying in sync with appearance setting ([fca2f8e](https://github.com/nohles/react-native-readium/commit/fca2f8e20e3ed0b5558caf1b3f2abd5f4f8bb3d5))



# [1.0.0-alpha.9](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.8...v1.0.0-alpha.9) (2022-04-01)


### Bug Fixes

* **locator:** update the Locator interface to represent the minimum data required ([61c8be1](https://github.com/nohles/react-native-readium/commit/61c8be1073e92a9c408ecde995e764502f2a5538))


### Features

* **android, ios, example:** add the ability to register to receive the table of contents ([94ef6ae](https://github.com/nohles/react-native-readium/commit/94ef6ae790efe53cce8b3b945bfc4f0bd712e178))



# [1.0.0-alpha.8](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.7...v1.0.0-alpha.8) (2022-03-31)


### Bug Fixes

* **android:** fix an issue with android crashing due to a "no view found for id" exception ([5440662](https://github.com/nohles/react-native-readium/commit/54406625dfbca5c1dcfa23030df8325d53d2ddbb))



# [1.0.0-alpha.7](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.6...v1.0.0-alpha.7) (2022-03-31)


### Bug Fixes

* **android:** fix a race-condition with the settings prop causing crashes ([11ebde3](https://github.com/nohles/react-native-readium/commit/11ebde35184622ff045a41e8f971b46a389c0dc0))



# [1.0.0-alpha.6](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.5...v1.0.0-alpha.6) (2022-03-29)


### Features

* **android:** strip the 'file://' prefix from the path if it's passed ([1171f1e](https://github.com/nohles/react-native-readium/commit/1171f1e2ec553f51c7be1aa1b3973433f3bd6939))



# [1.0.0-alpha.5](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.4...v1.0.0-alpha.5) (2022-03-28)


### Bug Fixes

* **android:** remove unused exoplayer deps to prevent conflicts with other projects ([96086b4](https://github.com/nohles/react-native-readium/commit/96086b4cf0305b9799b6c632c4c6e57422375479))



# [1.0.0-alpha.4](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.3...v1.0.0-alpha.4) (2022-03-24)


### Bug Fixes

* **ios:** fix an issue causing crash when used in conjunction with react-native-screens ([d250bf8](https://github.com/nohles/react-native-readium/commit/d250bf8294e133a7fd29d3eb92e68f9682f46f63))



# [1.0.0-alpha.3](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.2...v1.0.0-alpha.3) (2022-03-24)


### Bug Fixes

* **ios:** add ios.deployment_target of 13.0 ([ca1b199](https://github.com/nohles/react-native-readium/commit/ca1b199bae3dea3347aed26135f1e1de61c61fff))



# [1.0.0-alpha.2](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.1...v1.0.0-alpha.2) (2022-03-24)


### Bug Fixes

* **podspec:** specify swift version in podspec ([cc7d7cd](https://github.com/nohles/react-native-readium/commit/cc7d7cd8ae7fc65623b06825f0431b7b79612ec1))


### Features

* **ios, android:** remove unused dependencies and code ([1d35cdd](https://github.com/nohles/react-native-readium/commit/1d35cdd6ba9bfda33f72381bb880cb4a401e4154))



# [1.0.0-alpha.1](https://github.com/nohles/react-native-readium/compare/v1.0.0-alpha.0...v1.0.0-alpha.1) (2022-03-23)


### Bug Fixes

* **ios:** fix view sizing on iOS ([5e6e451](https://github.com/nohles/react-native-readium/commit/5e6e451e6c4c75dcf35a11a1b348f8911660247f))


### Features

* **android:** implement a basic ebook reader view for android ([63e3d70](https://github.com/nohles/react-native-readium/commit/63e3d70016675bbf3b2d2dea1acb47c32824dc7c))
* **example:** react-native upgrade ([74997a2](https://github.com/nohles/react-native-readium/commit/74997a20d0821dbd80493d5051a45e1ba9cec9b1))



# [1.0.0-alpha.0](https://github.com/nohles/react-native-readium/compare/47d18e28b8ee9a7e6cb83eb93837fbe6169d9180...v1.0.0-alpha.0) (2022-03-11)


### Features

* **src, ios:** Basic functional implementation of epub reader for iOS ([47d18e2](https://github.com/nohles/react-native-readium/commit/47d18e28b8ee9a7e6cb83eb93837fbe6169d9180))

