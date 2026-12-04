## 2.10.1

### API list easier to read for testers
- **Errors explained**: failed rows show what the status means (`401 · Not signed in`, `0 · No response`…) and the server's own error message (JSON `message` / `error` / `errors` / `detail`…) in red under the URL. Slow APIs get a **Slow** tag.
- **Long WebView params stay compact**: rows show at most two lines of params, values clipped with `+N chars` (never `…`). Signatures, nonces and timestamps that change on every call (`msToken`, `X-Bogus`, `_signature`, epoch values…) are recognised and moved to the end, and no longer count as "params differ" between calls.
- **Request tab** shows the URL, params as chips (long values collapsed, tap to expand, long-press to copy) or as a table, the comparison of repeated calls and the raw body. The **Response tab** shows only the response. Opening an API always starts on Response.
- APIs of one web page are grouped under a page header instead of repeating the page name on every row.
- More analytics / telemetry hosts and paths are recognised (TikTok SDK, Datadog, New Relic, `analytics-*` / `log-*` / `mon` hosts, `/g/collect`, `/monitor_browser/`, `/slardar/`…), so they no longer appear as APIs.
- Duplicate-request detection only runs for APIs while the monitor is active.
- The performance section of the dashboard is collapsed by default (one line `FPS · RAM`), so the API list starts higher. With the on-screen keyboard open (search), the list scrolls up so results stay visible.

### Device RAM and temperature
- The RAM tile shows how much the app uses and its share of the device's real RAM, with the device's free memory and the app limit (iOS) underneath.
- **Device temperature**: the thermal level the OS uses to throttle the CPU / GPU (iOS `thermalState`, Android `currentThermalStatus`) and the battery temperature (Android). The dashboard shows the current level, the hottest screen and when the device first got hot; the health card flags a hot device. Simulators are labelled as not measurable.

### API
- `DevMonitor.overlayListenable`: notifies when the overlay is shown or hidden (including its own hide button), e.g. to keep it visible across app restarts.

### Fixes
- No more `setState() … widget tree was locked` when the HUD is removed while a finger is still on it (drag cancel during build); same fix for chart scrubbing.

## 2.10.0

### Accurate API time
- **API time is now the network time**: from sending until the last byte of the response. The monitor wraps Dio's `onReceiveProgress` (the app's own callback still runs), so the time no longer includes what happens after the download: JSON decoding on the UI thread (`FusedTransformer.sync()`), interceptors added before the monitor (logging, Sentry…), waiting for the UI thread. That part is shown separately as **App processing**, flagged when it takes a frame (16 ms) or more. Before, a 200 ms request behind a slow logging interceptor showed as ~400 ms.
- The *Timeline* tab splits the time into **Waiting for the server** (until the first byte), **Downloading** and **App processing**. WebView requests get the same split (`fetch` / XHR headers received).
- Responses without a body (204, connection errors) keep the previous measurement.
- WebView: a page opened by a tap (link) keeps counting interactions (same-origin `sessionStorage`), so the data it loads belongs to that tap's **Action** instead of **Ready**.

### WebView requests
- APIs called by web pages inside WebViews (`fetch`, `XMLHttpRequest`) are listed with a **Web** label, with method, status, timing, headers and bodies. Works with `webview_flutter` and `flutter_inappwebview` without app changes: the native side finds WebViews on screen and runs a recording script; only while the HUD or dashboard is visible.
- Requests that started before the script was installed and the page load itself come from the browser's Resource Timing (URL, timing, size).
- Response bodies are kept up to 512 KB. The JSON viewer now also formats a cut-off JSON response (indents by brackets), and handles a BOM, the `)]}'` anti-XSSI prefix and double-encoded JSON.
- **Web screens.** Each request records the page it was sent from, so APIs of different pages inside the same WebView are told apart, including single-page apps that change screens with `history.pushState` or `#/route`. A web screen is named from the page's title, then `og:title`, then the first `<h1>`, and falls back to its path when the page has none. Query strings are dropped and ids in the path become `:id`, so one screen opened with different ids stays one screen. Rows show `Web · <screen>`; the API list gets one filter per web screen; search also matches the web screen.
- **Analytics requests** (Google Analytics, Tag Manager, Google Ads, Facebook Pixel, Microsoft Clarity, Hotjar, TikTok, Mixpanel, Segment, Amplitude, Sentry, Firebase) are labelled `Analytics · <service>` and get their own filter. They are still listed, but no longer open an action cycle or count toward load time: pages send them on a timer, not because of a user action.
- **What is not an API.** Web requests are sorted into API, analytics, static files (translation files such as `i18n/vi.json`, `.js`, `.css`, images, fonts, HTML), connections (WebSocket, EventSource) and page loads. Rows say which; the API list opens on *API only* (*All* and *Not API* show the rest). Only real APIs count toward load time and action cycles.
- **Init / Ready / Action for WebView APIs.** The page records how many times the user has touched, typed or scrolled inside it when each request starts. Requests the page makes on its own count as **Ready** (the screen's load), requests after the n-th interaction as **Action #n** — one cycle per interaction, even when responses arrive out of order. Before, a page that loaded its data a few seconds after the Flutter screen's first frame had all of it counted as Action.
- **The API list no longer jumps** while a WebView keeps loading. When you are reading inside the list, new requests are held back behind a "N new · tap to show" button instead of pushing the rows you are reading; tapping it shows them and scrolls to them. At the top of the list it updates live as before.
- When a response has no body, the Response tab says why: an analytics request, `204` / `304`, or a non-text content type that is not read.
- **Complete from the first request, in every frame.** The recording script is now added at document start in all frames (iOS `WKUserScript`; Android `addDocumentStartJavaScript`, needs an up-to-date Android System WebView). WebViews created while the monitor is on are attached at creation, so the very first request of a page has its method, status and body (before, it only had what Resource Timing gives). Requests inside iframes are recorded too.
- **Pushed instead of polled.** Pages push records every 250 ms and right before the page is left, so a request made just before a navigation is no longer lost. Polling (now every 2 s) only finds new WebViews and handles pages opened before the monitor was turned on, or old Android WebViews.
- Also records `navigator.sendBeacon`, `WebSocket` (connect; the last 50 messages when it closes) and `EventSource`. The page load itself shows method `—` (the browser does not expose it) instead of always `GET`.
- No cost while the HUD and dashboard are hidden: the message handler is removed and the scripts in open pages become plain pass-through. Batches over 32 KB are decoded in a background isolate.
- iOS links WebKit weakly. Android depends on `androidx.webkit` (already present in apps using `webview_flutter` or `flutter_inappwebview`).
- Example: new *Web lab* screen and an integration test (`example/integration_test/webview_api_test.dart`).

### HUD values
- The pill labels every value: `58 FPS · jank 38·3`, `API load 1 · action 0`, `RAM 548M / 6G · ping 26ms`. When nothing is being drawn it shows `FPS idle` instead of an empty dash.
- **Jank is now counted per screen.** It used to be the total since the app started, next to API counts of the current screen. The HUD shows the current screen, the dashboard the selected screen (or the whole session for *All screens*).
- **Ping** is measured in a background isolate (a busy UI thread no longer inflates it) and is the best of 3 handshakes (the first one often includes the radio waking up).
- On simulators the pill no longer shows the Mac's RAM as if it were the app's limit.

### Vietnamese
- With the device in Vietnamese every label is Vietnamese (≈ 60 strings were hard-coded in English or only half translated), including the shared HTML map. A test walks every screen in Vietnamese and fails on any English word other than technical abbreviations (API, FPS, RAM, URL, JSON…).
- Fixed a row that overflowed by 20 px with longer labels, and the HUD no longer shows the internal `/unknown` route.
- Text is never cut with "…": parameter chips, API rows, error messages, the copy sheet and page titles show the full value and wrap. Fixed-size boxes (screen map cards, the HUD) shrink the text to fit instead. Long body previews fade out. The Vietnamese UI test fails on any "…" cut.

### Init / Ready / Action
- Load time is split into **Init** (`onInit`, `initState`, `didChangeDependencies`, while building), **Ready** (`onReady`, `addPostFrameCallback`, after the first frame) and **Action** (after a user action). Tap a cell to filter the API list.
- Detected from the stack Dio records where the app calls `dio.get/post…`, so it works with GetX, Bloc, Provider or plain widgets without changes in the app. When the stack has no lifecycle method, the call time decides (before / after the screen's first frame).
- Also works in obfuscated builds (`--obfuscate --split-debug-info`): the monitor learns the stack frames that mark "building a frame" and "after a frame" at start-up and matches them by address, independent of the interceptor's position in Dio.
- APIs whose stage could only be guessed from the call time are marked **≈**. Async work started while a screen is built (e.g. a Bloc event added in `create`) still counts as Init.
- Verified with GetX-style controllers, `StatefulWidget`, Bloc / Cubit, Provider and Riverpod; frames of these libraries are left out of the call chain.
- The stage is fixed when the request starts: a slow Init API stays in Init.
- Each API shows its stage, and the expanded row / detail page show the full call chain (`onInit → loadProducts → fetch`). Previously the caller came from a stack taken inside the interceptor, which only contained Dio's own frames.

### New look (iOS 26 style)
* Rebuilt every screen with Apple system colors, large titles, inset-grouped cards and "liquid glass" controls: floating HUD (pill, panel, edge handle), dashboard, API rows, API detail page, copy sheet, confirm dialogs and the screen map. Light and dark mode.
* **HUD**: long-press switches between the compact pill and the full panel; a single tap opens the dashboard; Reset asks for confirmation. The pill shows device · OS, FPS + jank, `API open · action` + ping and `RAM used / total` and never truncates (text scales down instead of showing `…`).
* **API rows**: method colour, endpoint, non-blank params only (`null`, `""`, `{}`, `[]` are hidden), status · call index · size, duration. Repeated calls to the same endpoint show which params differ.
* **Charts**: dense FPS/RAM histories are bucketed (average line + min–max band), bad points are marked, and you can drag across the chart to read each point.
* **Grid overlay** based on a 4/8 spacing scale with rulers and page/card margin guides.

### Screen map
* Replaces the old *Map / Flow / Errors* tabs with a single **screen map**. Errors are shown on each screen card and in the screen's sheet.
* Tidy-tree layout (a screen's parent is the screen that first opened it), plus **Grid**, **Stream** (file-tree rails) and **Circular** (hub & spoke) layouts — all keep the same reading order.
* Opens zoomed to fit the whole tree; +/− zoom around the visible centre; the zoom label shows the real scale; redesigned minimap shows the exact visible area; search focuses and highlights a screen; HTML export/share kept.
* New "Screen logs" sheet (tap a screen twice): APIs and errors of that screen with search.

### App health (new)
* **Cold start** — process start → first frame (native `getProcessUptimeMs` on Android & iOS).
* **UI freezes** — main isolate blocked ≥ 700 ms (the ANR kind of problem that jank metrics cannot see).
* **Duplicate API calls** — same method + URL + body within 2 s.
* **RAM leak suspicion** — RAM keeps growing (≥ 15 MB over ≥ 3 visits) each time the same screen is re-opened.
* Shown in a collapsible "App health" card on the dashboard, in the HUD panel, and as a badge on the pill.

### Accuracy
* **FPS** from real vsync timestamps (`FrameTiming`), detecting the actual refresh rate (60/90/120 Hz).
* **RAM**: iOS uses `phys_footprint` (what Xcode shows) and the per-app limit from `os_proc_available_memory`; Android uses `Debug.getMemoryInfo`. Disk usage no longer double-counts cache.
* **The monitor no longer measures itself**: frames drawn while you interact with the HUD/dashboard, freezes caused by the monitor, the interceptor's own work in API durations and the memory held by logs are all excluded.
* **Device names**: Simulator name on iOS simulators; new iPhones resolved online (ipsw.me, only while the monitor is visible) with an offline fallback; Android uses the marketing name from system properties.
* **Screen titles without configuration**: when a screen has no visible title, the label of the button that opened it is used (e.g. a "Sales" FAB on tablets).

### Performance
* HUD without backdrop blur, lazy caller/stack and body encoding, cached param parsing and duplicate analysis, repaint boundaries; FPS notifications only when the displayed value changes.

### Fixes
* Ping no longer leaks repeating timers when monitoring is started several times within 3 s (it happened at launch and when opening / closing the dashboard).
* All texts added by the redesign are localized (English / Vietnamese, following the device language).

### Requirements
* Dart ≥ 3.10 / Flutter ≥ 3.38.1 (required by `share_plus` 13, which the package already depended on).

### Example
* The example app follows the new look and adds an **App health lab** to trigger duplicate APIs, a slow API, a UI freeze and RAM growth on revisit.

### Internal
* Clean-architecture layout: `core/`, `domain/` (pure Dart entities, repositories and services such as `ScreenFlowBuilder`, `ScreenMapLayout`, `AppHealth`), `data/`, `di/`, `integration/` (Dio interceptor, navigator observer) and `presentation/`. Public API unchanged.

## 2.9.1

* **No more UI freeze on route changes**: The navigator observer now prefilters widgets by type before dynamically probing tab indices (`currentIndex` / `selectedIndex` / ...). Probing every widget in the tree threw up to four `NoSuchMethodError`s per element on each route change, freezing the UI for several seconds on low-end POS devices while the overlay was visible.
* **Correct cURL export for form-data**: `FormData` requests now export as `--form 'key=value'` parts (files as `--form 'key=@"filename"'`), keep repeated keys (e.g. `ids[]`, multiple files) in order and drop the stale `multipart/form-data; boundary=...` header. `application/x-www-form-urlencoded` bodies export as `--data-urlencode` fields, and single quotes are shell-escaped. Pasting into Postman now fills form-data instead of a raw body.
* **Lighter logging while hidden**: When neither the overlay nor the dashboard is visible (e.g. production builds), request bodies are encoded lazily, only the 20 most recent requests keep their bodies (older ones keep URL, method, status, timing and headers) and fewer screens/logs are tracked. Opening the overlay or dashboard restores full logging.

## 2.9.0

* **Futuristic Cyber-HUD Floating Overlay & Expanded Telemetry Cockpit**:
  * Redesigned `FpsOverlayPillBadge` (collapsed pill) and `FpsOverlayDetailsPanel` (expanded panel) with a modern Cyber-HUD aesthetic, neon status rail, live dual-sparkline graph with coordinate gridlines, and hardware progress bars (`RAM` / `IMG` / `ROM`).
  * Replaced ambiguous `API X+Y` counter with explicit **`Mở: X`** (screen entry APIs) and **`Thao tác: Y`** (latest interaction cycle APIs) capsules, preventing cumulative pull-to-refresh counters from misleading developers.
  * Fixed Vietnamese diacritic rendering in overlay screen capsules using `MonitorTextStyle.standardFontFallback`.
* **Accurate Screen Entry (`LOAD`) vs User Interaction (`INTERACTION`) API Measurement**:
  * Added gesture-driven interaction detection (`Listener` pointer down/scroll) and active request batch tracking so multi-wave initialization waterfalls remain grouped in `LOAD`, while user-triggered actions accurately start new `INTERACTION #N` cycles.
  * Computed true wall-clock batch duration by merging overlapping parallel request intervals instead of taking a single request's max duration.
* **Smart Screen Title Stabilization & Dynamic Route Remapping**:
  * Stabilized late-resolving `AppBar` titles across tab switches and page transitions (`remapScreenKey`) so API and route logs never split across temporary titles.
  * Prioritized active visible page titles over background tab titles and added route-path disambiguation when different routes share the same display title.
* **Subtle Duplicate API Request Diffing & Enhanced JSON Inspector**:
  * Added inline parameter comparison across multiple calls to the same endpoint on a screen (`Khác N` with per-call values when parameters differ; subtle `Giống #1` tag when parameters are identical) plus a side-by-side diff matrix in the Request tab.
  * Added 1-tap **`⬆ Đầu`** (Jump to Top) and **`⬇ Cuối`** (Jump to Bottom) navigation buttons and quick parameter chips above JSON responses.
* **Tablet Safe-Area Positioning**:
  * Adjusted default floating overlay offset on tablet/large screens to avoid overlapping top-right close/action buttons in dialogs and sheets.

## 2.8.2

* **Fix Post-Reset Stutter Spike (100% Stutter / Jank = 1)**:
  * Automatically ignores the immediate 3 frames generated by the Reset / Clear action itself (tap gesture, HUD widget rebuild, garbage collection).
  * Prevents contaminating the fresh monitoring session with the heavy UI rebuild frame that executed the reset.
  * Reset now cleanly resets Jank to 0, BigJank to 0, Drop to 0, and Stutter Rate to 0.0%.
  * Resets `currentBuildMs` and `currentGpuMs` to 0.0 on `clearAll()`.

## 2.8.1

* **Explicit RAM Consumption & Total Capacity**: Replaced ambiguous `Mem: 444.0MB` with clear consumed / total ratio: `RAM: 444MB / 4.0GB` (and `RAM 444M/4G` in pill badge).
* **Storage Footprint (ROM)**: Added `ROM: App 14.5MB / 64GB (free 32GB)` to track how much disk space the app occupies vs total and free device storage.
* **Widen HUD & Anti-Truncation**: Increased `OverlayLayout.expandedW` from `210.0` to `250.0` and enabled `softWrap: true` on metric values to eliminate `...` ellipsis truncation across all screen sizes.
* **Full Bilingual Support**: Added localized `RAM`, `ROM`, and `free` / `trống` strings.

## 2.8.0

* **PerfDog-Compliant Metrics**:
  * **BigJank Detection ($\ge 100\text{ms}$)**: Accurately identifies severe frame freezes ($\ge 6$ VSync slots at 60Hz) with prominent red badges (`⚡X(!Y)`).
  * **Drop Frames Calculation**: Accurately tracks total missed VSync intervals ($\max(0, \lfloor \text{longestUs} / \text{budgetUs} \rfloor - 1)$) rather than only counting binary jank occurrences.
  * **Real-time Stutter Rate (%)**: Measures percentage of stutter frame render duration over total rendering time to gauge smooth experience scientifically.
* **Pipelined Engine FPS Bottleneck**: Aligned effective FPS with Flutter Engine's concurrent dual-thread architecture using critical path bottleneck $\max(\text{buildUs}, \text{rasterUs})$ instead of simple summation.
* **Smart Idle Heartbeat**: Detects stationary app state after 1200ms without new frames, displaying an `idle` indicator to avoid false FPS drop reports during static screens.
* **Full Bilingual Support (EN / VI)**: Added Vietnamese and English localization across all new metrics (`Jank`, `BigJank`, `Drop`, `Stutter`, `idle`).
* **Clear API Alert Formatting**: Replaced confusing `5e · 3s` scientific-like notation with clear localized text and numbers (e.g. `3 calls (⚠️ 5 lỗi · 3 chậm)` / `3 calls (⚠️ 5 err · 3 slow)`).
* **Comprehensive Test Suite**: Added 6 new unit tests for PerfDog metrics in `test/fps_controller_test.dart` (25/25 tests passing).

## 2.7.0

* **Expanded HTTP Methods Support**: Full support for `PUT` and `DELETE` requests with distinct color badges, dedicated filter chips in dashboard, and interceptor telemetry.
* **Stable Log Identity & Detail Tile Persistence**: Assigned immutable unique `id` to `ApiLogItem` and bound `ValueKey(item.id)` to `ApiLogTile`. Inspecting an open API log will no longer unexpectedly jump or swap to background requests when new logs arrive.
* **Smart API Search Matching**: Added `matchesQuery` to filter APIs by exact HTTP methods (e.g., searching `get` only returns `GET` requests and excludes `POST` even if the endpoint URL contains "get"), compound queries (e.g. `get /orders`), status codes (e.g. `200`, `404`), and endpoint keywords.
* **Flow Map Quick-Open API Badge**: Added interactive 1-tap `[ API ↗ ]` action badge on map node cards to instantly inspect screen API logs without needing to double-tap or deselect path transitions.
* **Font & Theme Isolation (`MonitorThemeScope`)**: Isolated typography and scaling via `TextScaler.noScaling` and `boldText: false`. Host app accessibility or font size customizations (e.g. `AppTextScalingWrapper`) no longer distort DevMonitor overlays and dialogs.
* **Resolved Black Screen Issue**: Fixed theme race condition where asynchronous SharedPreferences loading overwrote dashboard themes; modernized dark mode palette to clean slate gray tones (`#161B22` / `#21262D`).
* **RAM Measurement Fix & Anti-Jank Threading**: Implemented multi-tier memory metrics fallback (PSS -> Debug.getMemoryInfo -> Runtime heap + Native heap) and offloaded hardware sampling to native background thread pool (`backgroundExecutor`) to eliminate UI thread stutter.
* **Redesigned Modern Reset Confirmation Dialog**: Premium glassmorphism design with ambient glow, callout message container, action badge, tactile haptic feedback, and non-destructive styling for map resets.

## 2.6.1

* **Release Mode API Tracking**: Enabled `MonitorInterceptor` to capture requests in Release and Profile modes, allowing DevMonitor overlay to accurately log API calls when activated in production/release builds.
* **Instant Tab Route Resolution**: Added fast synchronous tab resolution (`_syncResolveTabFast`) in `MonitorNavigatorObserver` to immediately capture BottomNavigationBar tab switching without throttling delay.
* **Smart Query Parameter Diffing**: Cleaned up URL endpoint path display on collapsed cards. Parameter rows are hidden by default when calls have identical parameters, and only differing parameters (`diffKeys`) are highlighted with `⚡` when parameters vary between calls.
* **Accurate Phase-based Metrics**: Synchronized `updateView(screen)` in `addLog` and normalized route keys in `isInRefresh` to accurately track Init and Action/Refresh API counts.
* **Cleaned Up Duplicate Badges**: Ensured call count badge (`×N`) appears once prominently beside the HTTP method badge.

## 2.6.0

* **Zero-Overhead Architecture**: Replaced continuous `Ticker` with passive `SchedulerBinding.addTimingsCallback`, achieving 0% CPU consumption when the app is idle.
* **RepaintBoundary Isolation**: Wrapped floating overlay and pill badge in `RepaintBoundary` to isolate GPU rasterization layers and eliminate host app repainting cascades.
* **Flutter DevTools-Compliant Frame Metrics**: Mathematically accurate per-frame effective FPS, UI Thread (Build ms), GPU Thread (Raster ms), and Jank frame detection (`⚡`).
* **Virtualized Full API Data Inspection**: Implemented `ListView.builder` line-by-line virtualization with line numbers, pretty/raw toggles, and instant line search. Inspect 100% full API payloads of any size with O(1) constant memory and rendering cost. Removed `TRUNCATED FOR PERFORMANCE` limits.
* **Removed Legacy 72h Stats & Disk Persistence**: Deleted `DailyStatsStorage` and periodic main-thread JSON disk I/O for pure zero-latency in-memory performance. Streamlined dashboard to 3 core tabs (FLOW MAP, FLOW LOGS, ERRORS).
* **Release Mode Optimization**: Added `kDebugMode` fast-path guards in `MonitorInterceptor` to bypass stack trace analysis and payload cloning in production builds.
* **Bug Fixes**: Fixed recursive timer frame scheduling loop that caused FPS oscillation and resolved `RenderFlex` overflow in the API details header bar.

## 2.5.1

* **Reset Confirmation Dialog Redesign**: Added a modern styled confirmation dialog (`MonitorConfirmDialog`) for DevMonitor reset actions with gradient icon badge, dual-layer elevation, and dark/light mode support.
* **Extracted Dialog Widget**: Separated confirmation dialog into its own dedicated widget file (`lib/src/presentation/ui/widgets/monitor_confirm_dialog.dart`).
* **Balanced Button Alignment**: Equalized height (`44.0px`) and alignment of cancel and confirm buttons for responsive dialogs.
* **Exclude Internal Reset Dialog Logging**: Added `MonitorConstants.resetConfirmDialog` to bypass `MonitorNavigatorObserver` route logging, preventing dev monitor's own dialogs from leaking into host app route logs.
* **Tablet Layout Optimization**: Constrained confirmation dialog max-width (400px) and responsive padding on tablet and desktop displays for improved UX.

## 2.5.0

* **Overlay Configuration Options**: Added `enableSnapToEdge`, `tuckedByDefault`, and `alwaysHideToEdge` configuration options to `DevMonitor.builder()`.
* **Compact Badge UI & Device/OS Display**: Enhanced `FpsOverlayPillBadge` to display device model and indented OS version sub-line with inline `WidgetSpan` icon alignment.
* **Fix iOS Bundle ID Auto-Signing**: Updated package identifier format to `com.flutterdevmonitor.vn` (removing underscores) for seamless Xcode automatic signing on Apple Developer Portal.

## 2.4.2

* **Dashboard & Metric UX Refinements**: Polish performance console views, flow trace timeline, route map visualization, and analytics dashboard layout.

## 2.4.0

* **Minimize Overlay HUD**: Added ability to tuck or minimize the floating overlay HUD into a small edge handle, persisting the overlay configuration and visibility state across app launches.
* **Interactive Flow Map & Minimap UX**: Added an interactive flow map with zoom controls, dot grid, minimap navigation, and HTML export capability.
* **Route Flow Tree Representation**: Enabled tree-based visualization for route navigation flows.
* **Deduplicate API Logs**: Preserves unique API logs when they have different request payloads.
* **Isolate Monitor Internal Events**: Prevent monitor-internal screens, bottom sheets (like search and copy actions), and fullscreen flow map from being logged in flow/map by assigning proper `RouteSettings`.
* **Fix Monitor Error Leaks**: Implemented `actualTopRoute` tracking in `MonitorNavigatorObserver` to safely ignore layout overflows or other UI errors occurring within the monitor itself instead of attributing them to host app screens.
* **Fix Title Render Overflow**: Wrapped dashboard title in `Flexible` to prevent `RenderFlex` overflow errors when host app screen titles are long.
* **Performance & UI Polish**: Optimized JSON serialization, tab routing performance, and tablet layout dialog sizes.

## 2.3.3

* **Auto-Dismiss Virtual Keyboard**: Automatically unfocuses the search text field and dismisses the keyboard when the user taps anywhere outside the search bar on the dashboard.

## 2.3.2

* **Remove `device_info_plus` Dependency**: Implemented native platform channel calls (`getDeviceModel`) on Android and iOS to retrieve hardware details directly, resolving potential dependency conflicts and reducing the package weight.

## 2.3.1

* **Broaden SDK Compatibility**: Downgraded Dart SDK constraint to `>=3.0.0 <4.0.0` (matching Flutter versions from 2023 and 2024 onwards) and renamed duplicate wildcard parameters to avoid analyzer errors on older Dart versions.

## 2.3.0

* **Fix Offline Boot Hang**: Shlipped native storage scans to background threads (JVM Thread on Android, GCD queue on iOS), isolated ping sockets inside a background `Isolate.run` with 2-second timeout, and delayed monitoring controllers to prevent splash screen freezes when offline.
* **Default Light Mode Theme**: Configured the performance console dashboard and overlay HUD to start in light mode by default.
* **Example App Premium Redesign**: Restructured the single-file codebase into a clean modular package under `screens/` and `services/`, and redesigned all views featuring macOS-style virtual console outputs, colored method badge cards, and pixel alignment blueprints.
* **Updated pub.dev Screenshots**: Updated all 6 store screenshots with generic clean status bar configurations.

## 2.2.1

* **API Search Bar**: Added a search bar in the API tab to filter logs by URL, method, or status code.
* **FormData & Binary Payload Support**: Added detailed formatting for `FormData` payloads (showing fields and file metadata like filename, length, and content type) and custom labels for `Uint8List` and `Stream` data.
* **Custom AppBar Title Extraction**: Fixed auto-captured screen names when using custom AppBar wrappers (e.g. `BaseAppBar` with `AppText.title`) by recursively searching the title's element subtree for `Text` or `RichText` widgets.

## 2.2.0

* **Auto-captured Screen Names**: Dynamic runtime extraction of `AppBar.title` (if it's a `Text` widget) using Element tree post-frame traversal in `MonitorNavigatorObserver`, mapping route paths to user-friendly titles automatically. Fallback formatting converts camelCase/underscores and path variables (e.g. `/post_detail/123` ➔ `Post Detail (/123)`).
* **All Screens Filter**: Added "ALL" option in the screen route picker, merging logs, global RAM/FPS histories, and aggregate counts chronologically.
* **FPS Overlay Alerting & HUD Warning**: Visual indicators (blinking red/orange borders, exclamation warning badge `!`, and detailed inline error/slow API counts) on `FpsOverlay` when any screen encounters an API error, slow request, or uncaught exception. Automatically resets when opening the dashboard.
* **Errors Route Filter**: Associated caught Flutter/Dart exceptions to active route names and filtered exception logs on the ERRORS tab by the active screen route.
* **Reordered Log Tabs**: Shifted the `ERRORS` tab to the middle (API ➔ ERRORS ➔ ROUTES) for faster developer access.
* **List Header & Order Badge Toggles**: Added a `_HeaderToggleButton` to show/hide group list headers (`OPEN #X`/`ACTION #Y`) and hide the order badge (`#X`) in API logs.

## 2.1.0

* **Widget Alignment Grid & Crosshairs**: Added layout alignment guides. Cycle through Off ➔ Margins (Safe Area 16px/24px) ➔ 8px Grid ➔ 16px Grid ➔ Center Crosshairs directly from FpsOverlay. High-contrast cyan/blue colors for visibility.
* **Copy Error Details**: Added inline copy button to error tiles in the dashboard to copy error message + stacktrace to clipboard.
* **Simulated Error Triggers in Example**: Added buttons in the example app to synchronously trigger Flutter UI errors or asynchronously trigger Dart errors.
* **Fix Overlay Re-opening & Route Restoring**: Fixed an issue where the overlay dashboard button became unresponsive after popping `/MonitorDashboardPage` because the route observer did not restore `currentRoute` when the previous route was unnamed.
* **Fix Rebuild Overlay State Resets**: Ensured that the `builder(showOverlay: false)` parameter preserves the user's runtime toggle state on rebuilds.
* **Fix API Grouping on Rapid On-Refresh**: Switched log grouping calculations to use Request Start Time instead of Response Arrival Time, preventing incorrect API counts when pulling pull-to-refresh quickly.

## 2.0.0

* **Major release** — consolidates all 1.x improvements into a stable, versioned API.
* Floating overlay: tap → open dashboard directly; long press → expand details panel.
* `DevMonitor.builder({bool showOverlay, bool expandedByDefault})` — configure initial overlay visibility and state.
* `DevMonitor.hideOverlay()` / `showOverlay()` / `toggleOverlay()` — runtime control.
* `DevMonitor.tapToToggle(...)` — secret N-tap trigger to toggle overlay.
* OPEN / ACTION phase detection with per-visit grouping and `#N` labels.
* MetricsBar shows per-screen stats for the selected dashboard screen.
* Chronological API list sort; FPS HISTORY collapsed by default.
* Consistent reset icon (`Icons.restart_alt`) across dashboard and overlay.
* pub.dev screenshots added.

## 1.3.9

* **`DevMonitor.builder(expandedByDefault)`**: new parameter to choose whether the overlay starts as the details panel (`true`) or the collapsed pill (`false`, default).

## 1.3.8

* **Tap overlay pill → open dashboard directly**: single tap now opens `MonitorDashboardPage`; long press expands the details panel.
* **Hide overlay permanently**: added X button (`Icons.close`) in the details panel that calls `DevMonitor.hideOverlay()` — overlay stays hidden until `DevMonitor.showOverlay()` is called. Collapses back to pill state when hidden.
* **Fixed ticker crash on re-show**: `SingleTickerProviderStateMixin` ticker is now stopped/started instead of disposed/recreated, preventing the "multiple tickers" assertion.
* **Consistent reset icon**: both dashboard AppBar and overlay panel now use `Icons.restart_alt` with `MonitorColors.statusError`.
* **FPS HISTORY collapsed by default**: chart starts collapsed to reduce visual noise on open.

## 1.3.7

* **`DevMonitor.builder({bool showOverlay})`**: new method replacing `appBuilder` — pass `showOverlay: false` to start the overlay hidden (e.g. production builds). `appBuilder` kept as a backwards-compatible alias.
* **Updated README**: documents `builder()`, overlay visibility controls, `tapToToggle`, and OPEN/ACTION phase terminology.

## 1.3.6

* Added pub.dev screenshots: dashboard (light & dark), home with charts, API Lab, and overlay pill.

## 1.3.5

* **Renamed INIT → OPEN**: all labels (`phaseInit`, MetricsBar, section headers, tile badges) now say `OPEN` — more accurate since it reflects APIs that ran when the screen was opened, not only `initState`.
* **Fixed phase mis-classification for delayed first API**: if the first API on a screen is triggered after `refreshGapMs` (e.g. user reads the screen then taps a button), it is now classified as `ACTION` instead of `OPEN`. Uses `_sessionStartTime` recorded at `startSession`.
* **Per-visit OPEN entries**: each navigation to a screen creates a new `OPEN #N` group in the API list instead of accumulating call counts across visits. Section headers show `OPEN #1`, `OPEN #2`, etc.
* **MetricsBar shows per-screen stats**: OPEN and ACTION metrics now always reflect the dashboard's selected screen, even when the app has navigated to a different screen in the background.
* **MetricsBar OPEN and ACTION both show latest occurrence only**: ACTION now shows the latest action cycle's stats (previously showed totals across all cycles), consistent with OPEN showing the latest visit. Label includes `#N` so the visit/action number is always visible.
* **MetricsBar reduced to one row**: removed redundant ERRORS and RAM pills (already visible in the tab header and hardware grid). Row now shows `OPEN · ACTION · JANK`.
* **Removed duplicate screen name from tab header**: screen name is already in the AppBar; the tab bar now shows only the API / ROUTES / ERRORS tabs.
* **Chronological API list sort**: API log list now sorts strictly by timestamp (newest first) across all OPEN and ACTION groups.

## 1.3.4

* **Fixed API phase mis-classification on re-navigation**: re-entering a screen (e.g. pressing back then forward) now correctly classifies its init APIs as INIT instead of ACTION. Root cause: `startSession` now always resets `_lastApiTime` and `_screenInRefreshMode` on entry, so the elapsed time since the previous visit no longer triggers the refresh-gap heuristic.
* **Fixed overlay showing stale API count after pop**: the `FpsOverlay` pill now immediately reflects the API count of the screen being returned to. `MonitorNavigatorObserver` calls `updateDashboardView` on `didPop` and `didRemove` so the count refreshes without waiting for the next API call.

## 1.3.3

* **Refactored `MonitorDashboardPage`**: split 1300-line file into 6 focused part files (`dashboard_header`, `log_tab_section`, `api_log_section`, `error_log_section`, `route_log_section`) using Dart `part`/`part of`.
* **Fixed API history lost on re-navigation**: `startSession` now uses `putIfAbsent` — logs are preserved when a screen is re-pushed via replace navigation (e.g. GetX `offNamed`). Data only clears on explicit user action.
* **LRU screen eviction**: `ApiLogController` now caps tracked screens at 50. When exceeded, the oldest screen's data is evicted automatically.
* **Removed `clearSessionByAnchor`**: auto-clearing on pop/replace is gone. Navigation no longer resets API history — data accumulates until the user taps the clear button.
* **Cleaned up `MonitorNavigatorObserver`**: removed `pageToSessionMap` and `_activeAnchor` fields.

## 1.3.2

* **`FpsOverlay` pill redesign**: more compact layout, colored mini-labels (API/MEM/NET), animated one-time "hold to open" hint fades in on first appearance.
* **Tap `_DetailsPanel` to collapse**: tapping anywhere on the expanded panel now collapses it back to the pill (in addition to the existing collapse button).
* **Removed route arguments tracking**: `RouteLogItem.arguments` and related encoding removed — custom Dart classes cannot be reliably serialized without a `toJson()` method, making the feature unreliable.
* **Fixed `startSession` data wipe**: API logs are now preserved when a screen is re-pushed (e.g. via GetX `offNamed`/replace navigation). Data is only cleared when the user explicitly taps the clear button.

## 1.3.1

* Fixed repository URL in pubspec.yaml (was `tunglv`, now `MinhTung263`).

## 1.3.0

* **Full response body**: removed all truncation limits — response data (arrays, maps, strings) now displayed in full regardless of size.
* **Route arguments tracking**: `RouteLogItem` now captures `route.settings.arguments` (JSON-encoded for Map/List, toString otherwise). Shown as an expandable `arguments ▾` row in the ROUTES tab tile.
* **Network ping**: live TCP ping to `1.1.1.1:80`, refreshed every 5 s. Displayed as `NET Xms` in the FpsOverlay pill (3rd row) and as a `NET` metric row in the details panel. Color-coded: green < 50 ms, yellow < 150 ms, red ≥ 150 ms.
* **`DevMonitor.tapToToggle`**: wrap any widget with a secret N-tap trigger (default 7) to toggle the overlay. Optional `clipboardKey` is copied to the clipboard on each trigger — useful as a passphrase for testers. Overlay is now visible by default (`isShowing: true`).
* **`MonitorTextStyle` + text widgets**: added `MonitorTextStyle.mono/label/body` factories and `MonoText`, `LabelText`, `BodyText` widgets (exported publicly) — applied across all UI files to eliminate repeated `TextStyle` boilerplate.
* **`_ScreenPickerSheet` redesign**: card-style items with left accent border for selected screen, numeric index badge (1 = newest), route name split into screen title + sub-path, count badge. Screens ordered newest-first.
* **Small-screen layout fixes**: `MetricsBar` split into two rows (INIT+ACTION / ERRORS+JANK+RAM); screen name in tab header wrapped in `Flexible`; section summary text ellipsis; `_HardwareStat` value overflow ellipsis.
* **FpsOverlay navigation**: long-press on pill opens `MonitorDashboardPage` directly; opening dashboard from details panel collapses overlay to pill; guard prevents opening a duplicate dashboard when already on that page.

## 1.2.0

* **API log — tabbed expanded view** (TIMELINE | REQUEST | RESPONSE | HEADERS): interceptor now captures query params, request/response headers, and bodies (pretty-printed JSON, capped to prevent OOM). `url` changed to full URI via `options.uri.toString()`.
* **Copy actions**: cURL generation (`>_ Copy cURL` chip in REQUEST tab), per-section inline copy buttons for URL/params/headers, copy-all bottom sheet (`⧉` button in tile tab bar) listing every copyable item.
* **LOCAL tab** (`DevMonitor.trackLocal` / `DevMonitor.trackSingleton`): log reads from SharedPreferences, Hive, SQLite, SecureStorage, or any in-memory singleton. `value` accepts `dynamic` (Map/List auto-serialized to indented JSON). Tiles expand to show full JSON with copy button.
* **Dashboard scroll**: `NestedScrollView` — hardware grid + charts collapse when scrolling the log list; MetricsBar + TabHeader + FilterBar stay pinned.
* **Light/dark theme persistence** via native channels (Android `SharedPreferences`, iOS `UserDefaults`) — no external package required. Theme restores automatically on app restart without any `init()` call in `main()`.
* **Overlay `_DetailsPanel` theme-aware**: follows light/dark toggle via merged `Listenable`; light mode uses slate palette with shadow for panel depth; metric accent colors darkened for readability on light backgrounds. Restored physical screen resolution (`physW×physH`) to device info row.
* **Example app**: added `ApiLabScreen` with 9 API test cases (GET with query params, POST with body, PUT, PATCH, DELETE, 404) and `LocalLabScreen` with mock `AppState` / `AuthService` singletons plus simulated SharedPreferences, Hive, and SQLite reads.
* Fixed: `ApiLogController` was dropping captured fields (headers, body, params) when creating new log entries — all fields now propagated correctly.
* Fixed: `Container(color + decoration)` assertion crash when expanding API log tiles.
* Fixed: `_SparklinePainter` and chart painters now include `isDark` in `shouldRepaint` to force canvas redraw on theme toggle.

## 1.1.1

* **RAM chart auto-scale** — chart Y-axis now scales to actual app usage (ceiling = `maxVal × 1.4`, min 256 MB) instead of total device RAM; fixes chart appearing flat near zero on devices with 8+ GB RAM.
* **RAM pill in metrics bar** — added live RAM usage pill (`currentRam`) alongside ERRORS and JANK; turns red when usage exceeds 80% of device RAM.
* **RAM chart stat cards** — added second row with USAGE (current % of device RAM) and DEVICE (total device RAM in GB) below the existing Avg/Min/Max cards.
* **Overlay panel compact** — reduced `_DetailsPanel` height by ~50px: device info merged into one row, metric font/spacing tightened, sparkline reduced to 28px; fixes overflow on small screens (iPhone SE etc.).

## 1.1.0

* **Dashboard redesign** — dark theme by default (GitHub dark palette) with reactive light/dark toggle via `ValueNotifier`; theme switch updates all widgets instantly without hot reload.
* **Screen selector in AppBar** — tappable dropdown in AppBar title; title updates to reflect the selected screen route.
* **Jank frame counter** — counts frames where `buildDuration + rasterDuration > 16.67ms`; displayed as `⚡N` pill in the overlay and a JANK pill in the metrics bar.
* **Response payload size tracking** — reads `content-length` header or falls back to string body length; shown in the API log tile and section header summary (`N calls · XX.XKB · NNNms`).
* **Flutter/Dart runtime error capture** — hooks `FlutterError.onError` and `PlatformDispatcher.instance.onError`; stores up to 50 errors with type badge (`FLUTTER`/`DART`), timestamp, message, and expandable stack trace (first 20 lines).
* **RAM history chart** — per-screen RAM chart (pink) with Avg/Min/Max stat cards and Y-axis; collapsible alongside the FPS history chart.
* **API log filter bar** — chips to filter by ALL / SLOW / ERR / GET / POST; chips only appear when their count > 0.
* **API / ERRORS tab toggle** — switch between API call list and Flutter error list within the dashboard.
* Fixed: overlay dashboard button now hides reactively when already on `MonitorDashboardPage` (moved check inside `ListenableBuilder`).
* Fixed: `CustomPainter` canvases (FPS and RAM charts) now repaint on theme toggle (`isDark` added to `shouldRepaint`).
* Fixed: `const _HBorder()` now creates a new instance per build to prevent Flutter's const-identity optimization from skipping theme color updates.

## 1.0.1

* Add complete README with setup guide and API reference.
* Add example app demonstrating all features.

## 1.0.0

* Initial release.
* Floating overlay showing FPS, RAM, and disk usage.
* Full developer dashboard with API log, FPS chart, and hardware metrics.
* Dio interceptor for automatic API call tracking.
* Navigator observer for route tracking.
* Framework-agnostic: works with GetX, Provider, Riverpod, or plain Flutter.
