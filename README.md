# flutter_dev_monitor

An in-app developer monitor for Flutter apps. A floating HUD and a dashboard show **FPS, jank, RAM, storage, network latency, every Dio request, a map of the screens the user visited and app-health problems** (slow cold start, UI freezes, duplicate API calls, RAM leaks) — while you use the app, on a real device.

Framework-agnostic: works with GetX, Provider, Riverpod, Bloc or plain Flutter. Android and iOS.

## Screenshots

| Dashboard | API details | Screen map | Dark mode |
| :---: | :---: | :---: | :---: |
| <img src="screenshots/dashboard.png" width="200"/> | <img src="screenshots/api_details.png" width="200"/> | <img src="screenshots/screen_map.png" width="200"/> | <img src="screenshots/dashboard_dark.png" width="200"/> |

## Features

**Floating HUD**
- Compact pill: device · OS, FPS (colour-coded) + jank, API calls `open · action`, ping and `RAM used / total`. A badge appears when there are errors, slow or duplicate APIs, or UI freezes.
- Panel: FPS with range and sparkline, build / raster ms, jank & stutter, API counts, freezes, duplicate APIs, cold start, network, RAM (+ leak suspicion), image cache and storage.
- **Long-press** switches pill ⇄ panel, **tap** opens the dashboard, drag to move, push against an edge to tuck it away.
- Layout **grid / ruler overlay** (4 / 8 pt grid, page & card margins, centre lines) for checking alignment.

**Dashboard**
- RAM, app storage and image cache; FPS and RAM charts (dense histories are bucketed, bad points are marked, drag across a chart to read each point).
- **App health**: cold start time, UI freezes (main isolate blocked ≥ 700 ms), duplicate API calls (same request within 2 s) and RAM-leak suspicion (RAM keeps growing each time the same screen is re-opened).
- Load time per screen split into **Init** (`onInit` / `initState` / while building), **Ready** (`onReady` / after the first frame) and **Action** (after a tap or scroll), measured as the wall-clock time of overlapping requests. While you scroll inside the API list, new requests wait behind a *N new · tap to show* button instead of pushing the rows you are reading. API time is the **network time** (sending → last byte received, read from Dio's `onReceiveProgress`, independent of where the monitor sits among your interceptors); JSON decoding and other interceptors after the download are shown separately as *App processing*. Detected from the call stack Dio records at the call site (also in obfuscated builds); no code changes in your app. Each API also shows the chain that called it (`onInit → loadProducts → fetch`).
- API list per screen with filters (slow, errors, method), search and sort. Each row shows the endpoint, non-empty params, status, call index, size and duration; repeated calls to the same endpoint highlight **which params differ**.
- API details: timeline, request (params, body, headers), response with a JSON viewer and search, copy as text / JSON / **cURL** (form-data and url-encoded bodies are exported correctly).
- **WebView APIs**: requests a web page makes by itself (`fetch`, `XMLHttpRequest`, `sendBeacon`, WebSocket, EventSource — including iframes) inside any WebView (`webview_flutter`, `flutter_inappwebview`…) appear in the same list with a **Web** label — no code changes. See [WebView requests](#webview-requests).

**Screen map**
- Every screen the user visited, how they got there (a screen's parent is the screen that first opened it) and the APIs / errors of each screen.
- Tree, grid, stream (file-tree) and circular (hub & spoke) layouts. Opens zoomed to fit; pinch or ± zoom, minimap, search, and **share as an interactive HTML file**.

**Accurate by design**
- FPS from vsync timestamps (`FrameTiming`) at the real refresh rate (60 / 90 / 120 Hz).
- RAM: `phys_footprint` and the per-app memory limit on iOS (what Xcode shows), `Debug.getMemoryInfo` on Android.
- The monitor does not measure itself: frames drawn while you use the HUD or dashboard, freezes it causes, its own work inside API timings and the memory held by its logs are excluded.
- Screen names are detected automatically (see [Screen names](#screen-names)).

**Light on the host app**
- No backdrop blur in the HUD, lazy stack traces and body encoding, cached parsing, repaint boundaries.
- While the HUD and dashboard are hidden (e.g. production) logging continues in a compact mode: request bodies are encoded only when read and only the 20 most recent requests keep their bodies.

## Installation

```yaml
dependencies:
  flutter_dev_monitor: ^2.10.1
  dio: ^5.9.0
```

## Setup

### 1. Add the Dio interceptor

```dart
final dio = Dio()..interceptors.add(DevMonitor.interceptor);
```

Add it to every `Dio` instance whose requests you want to see. If you have other interceptors, add this one **first** so its timing covers them.

### 2. Configure `MaterialApp`

```dart
MaterialApp(
  navigatorObservers: [DevMonitor.observer],
  builder: DevMonitor.builder(),
  home: const HomeScreen(),
)
```

- `DevMonitor.observer` tracks routes, so APIs, FPS and RAM are grouped by screen.
- `DevMonitor.builder()` adds the floating HUD. If you already use `builder`, call it inside yours:

```dart
builder: (context, child) =>
    DevMonitor.builder()(context, MyWrapper(child: child)),
```

#### HUD options

```dart
builder: DevMonitor.builder(
  showOverlay: true,        // initial visibility
  expandedByDefault: true,  // start as the panel (false = pill)
  enableSnapToEdge: true,   // snap to the nearest edge after dragging
  tuckedByDefault: false,   // start tucked as a small edge handle
  alwaysHideToEdge: false,  // tuck into the edge handle after every drag
),
```

Show or hide it at runtime:

```dart
DevMonitor.showOverlay();
DevMonitor.hideOverlay();
DevMonitor.toggleOverlay();
```

Or put it behind a secret N-tap gesture (e.g. on your logo or version label) for QA builds:

```dart
DevMonitor.tapToToggle(
  tapCount: 7,          // default
  clipboardKey: 'dev',  // optional: copied to the clipboard on trigger
  child: myLogoWidget,
)
```

### 3. Open the dashboard

Tap the HUD, or open it from code:

```dart
DevMonitor.openDashboard(context);
```

## Screen names

Usually nothing to configure. For each route the observer uses, in order:

1. `MonitorNavigatorObserver.routeTitleMapper`, if you set one;
2. `RouteSettings.arguments` — a `String`, or a `Map` with `title` / `headerTitle` / `name` / `label`;
3. the visible AppBar / page title, and the selected tab of a `BottomNavigationBar`, `NavigationBar`, `TabBar` or `PageView`;
4. the label of the button that opened the screen (for screens without a visible title);
5. the route name.

Optional hooks:

```dart
// Map route names to titles yourself.
MonitorNavigatorObserver.routeTitleMapper =
    (route, settings) => route == '/order' ? 'Sales' : null;

// Translate localization keys that end up as titles (easy_localization, GetX...).
MonitorNavigatorObserver.stringTranslator = (key) => key.tr;

// Name in-page content that is not a route (custom tabs, steps...).
DevMonitor.setCurrentScreen('Orders · Open');
```

## Using the state in your own UI

`MonitorController.instance` is a singleton `ChangeNotifier`:

```dart
final c = MonitorController.instance;
c.currentFps;               // double
c.currentRam;               // MB used by the app (the monitor's own memory excluded)
c.health.coldStartMs;       // int? — process start → first frame
c.health.stalls.total;      // UI freezes
c.health.duplicates.total;  // duplicate API calls
```

```dart
// Provider
ChangeNotifierProvider.value(value: MonitorController.instance);
// Riverpod
final monitorProvider = ChangeNotifierProvider((_) => MonitorController.instance);
// GetX
Get.put(MonitorController.instance);
```

## API reference

| Member | Description |
|---|---|
| `DevMonitor.interceptor` | `MonitorInterceptor` to add to your `Dio` |
| `DevMonitor.observer` | `MonitorNavigatorObserver` for `navigatorObservers` |
| `DevMonitor.builder({...})` | `TransitionBuilder` for `MaterialApp.builder` (options above) |
| `DevMonitor.appBuilder` | Same, with default options |
| `DevMonitor.showOverlay()` · `hideOverlay()` · `toggleOverlay()` · `isOverlayVisible` | Control the HUD |
| `DevMonitor.tapToToggle({child, tapCount, clipboardKey})` | Secret N-tap trigger |
| `DevMonitor.openDashboard([context])` | Open the dashboard |
| `DevMonitor.setCurrentScreen(name)` · `trackScreen(name)` | Name the current screen manually |
| `MonitorController.instance` | All observable state |
| `MonitorDashboardPage(initialScreen: ...)` | The dashboard widget, if you prefer to push it yourself |

## WebView requests

While the HUD or dashboard is visible, the monitor adds a small recording script to every WebView, without any change in the app:

- **from the start of each page, in every frame including iframes**: iOS adds a `WKUserScript` at document start (WebViews created while the monitor is on get it at creation, so even the first page is complete); Android uses `WebViewCompat.addDocumentStartJavaScript` (needs an up-to-date Android System WebView) and attaches as soon as a WebView is added to the window;
- it wraps `fetch`, `XMLHttpRequest`, `navigator.sendBeacon`, `WebSocket` (connect + the last 50 messages when it closes) and `EventSource` to **record** method, URL, status, timing, headers and bodies (text only, cut at 512 KB; a cut JSON response is still indented) — requests and responses are passed through unchanged;
- records are **pushed** to the app in batches every 250 ms through a script message handler (iOS) / web message listener (Android), and immediately when the page is about to be left, so requests made right before a navigation are not lost.

**How web requests are shown**

- **Web screens.** Each request records the page it was sent from, so different pages inside one WebView are told apart, including single-page apps that change screens with `history.pushState` or `#/route`. A web screen is named from the page title, then `og:title`, then the first `<h1>`, and falls back to its path. Query strings are dropped and ids in the path become `:id`. Rows show `Web · <screen>`, and the API list has a filter per web screen.
- **Ready / Action.** The page counts the user's taps, key presses and scrolls inside it. Requests the page makes on its own count as **Ready**; requests after the n-th interaction count as **Action #n**. A page opened by a tap (same origin) keeps the count, so the data it loads belongs to that tap.
- **What is not an API.** Analytics (Google Analytics, Tag Manager, Facebook Pixel, Clarity, Hotjar, Sentry…), static files (translation files such as `i18n/vi.json`, `.js`, `.css`, images, fonts), connections (WebSocket, EventSource) and page loads are labelled as such. The API list opens on **API only**; *All* and *Not API* show the rest. Only real APIs count toward load time and action cycles.
- When a response has no body, the Response tab says why (analytics request, `204` / `304`, or non-text content).

WebViews that were already open before the monitor was turned on, and Android devices without these WebView features, fall back to reading every 0.7 s; requests that started before the script was installed then come from the browser's Resource Timing (URL, timing, size; status where the browser provides it, otherwise `—`).

**Cost for the app.** The script runs in the page's own JavaScript thread. Native code only forwards each batch as one string; batches over 32 KB are decoded in a background isolate. Nothing is injected and nothing is read while the HUD and dashboard are hidden: hiding them removes the message handler, so the scripts in open pages become plain pass-through.

Limits: requests made inside Web Workers / Service Workers are not seen; headers the browser adds itself (cookies, `User-Agent`) are not visible to page scripts; WebSocket messages are shown when the socket closes.

## Privacy & network

- Everything stays on the device; nothing is uploaded.
- Ping is measured by opening a TCP connection to `1.1.1.1:80`, only while the HUD or dashboard is visible.
- On a real iPhone / iPad, the marketing name of a model the package does not know yet (e.g. a brand-new iPhone) is looked up once from `api.ipsw.me` — only the model code (e.g. `iPhone18,1`) is sent, only while the monitor is visible.
- Sharing the screen map writes an HTML file to the temporary directory and opens the system share sheet.

## Notes

- Meant for debug, profile and internal QA builds. In production, start hidden with `DevMonitor.builder(showOverlay: false)` or leave it out.
- Native code (Kotlin / Swift) provides RAM, storage, device name and process start time. Android and iOS only.
- The UI follows the device language (English or Vietnamese).
- A runnable demo with an API lab and app-health triggers is in [`example/`](example/).
