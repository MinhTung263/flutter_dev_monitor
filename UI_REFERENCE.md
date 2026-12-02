# UI Reference — flutter_dev_monitor

What every element on screen shows and how it is measured. Labels follow the device language (English / Vietnamese); English labels are used below.

---

## 1. Floating HUD

Added by `DevMonitor.builder()`. It floats above the whole app and has three states:

| State | How to get there |
|---|---|
| **Pill** (compact, 120 pt wide) | Long-press the panel, or `expandedByDefault: false` |
| **Panel** (250 pt wide) | Long-press the pill, or `expandedByDefault: true` (default) |
| **Edge handle** | Drag against the left/right edge (or `tuckedByDefault` / `alwaysHideToEdge`); tap the handle to bring it back |

- **Tap** the pill or the panel → opens the dashboard.
- **Drag** to move; with `enableSnapToEdge` it snaps to the nearest edge on release.
- The HUD hides itself while the dashboard or one of its dialogs is open.

### 1.1 Pill

| Line | Example | Meaning |
|---|---|---|
| Device · OS | `iPhone 17 Pro · 26.1` | Marketing name and OS version. Simulators show `Sim`. |
| FPS · jank | `58 FPS   jank 38·3` | Current FPS (green ≥ 90 % of the refresh rate, orange ≥ 60 %, red below); `— FPS idle` when the screen is static and nothing is drawn. `jank 38·3` = janky frames **on the current screen**, the red number after `·` = severe ones (≥ 100 ms). |
| API | `API load 4 · action 1` | APIs of the current screen: when it opened (Init + Ready) · during the latest user action. |
| RAM · ping | `RAM 412M / 6G  ping 32ms` | App memory / limit (iOS device: the per-app limit; Android: device RAM; simulator: used only, the Mac's RAM is not a limit). Ping = TCP handshake to `1.1.1.1:80`, best of 3, measured off the UI thread; green < 50 ms, orange < 150 ms, red above. |

A red/orange **badge** in the corner counts errors, UI freezes, slow APIs or duplicate APIs that you have not looked at yet (opening the dashboard clears it).

Text never shows `…`: long lines scale down to fit.

### 1.2 Panel

**Header** — screen name, route, device, resolution · pixel ratio · refresh rate.

**FPS** — current FPS (big number), range and target Hz, **Build** / **GPU** (raster) time of the last frames against the frame budget, and a sparkline.

| Row | Meaning |
|---|---|
| Jank | Frames over budget (`build` or `raster` longer than one vsync) · severe ones (≥ 100 ms) — current screen |
| Stutter | Time spent in janky frames / total frame time · dropped frames — current screen |
| API | `Load N · Action M` for the current screen (Load = Init + Ready) |
| Freezes | Main isolate blocked ≥ 700 ms · longest |
| Duplicate API | Same method + URL + body again within 2 s |
| Cold start | Process start → first frame (shown when measured) |
| Network | Ping |
| RAM | Used / total; red `· leak?` when a screen is suspected of leaking |
| Images | Image cache size · cached · live images |
| Storage | App data on disk |

**Buttons**

| Button | Action |
|---|---|
| Collapse | Switch to the pill |
| Grid | Cycle the layout overlay: off → page margins → 4 pt grid → 8 pt grid → centre lines → off |
| Dash | Open the dashboard |
| Reset | Clear all data (asks for confirmation) |
| Hide | Hide the HUD (`DevMonitor.showOverlay()` brings it back) |

### 1.3 Grid overlay

| Mode | Draws |
|---|---|
| Page margins | 12 pt page margin, 28 pt card content edge, 64 pt row-divider inset, safe-area lines |
| 4 pt / 8 pt grid | Grid lines (strong every 16 pt) and top/left rulers in points. On apps using `flutter_screenutil` the grid follows the same `.r` scale. |
| Centre | Centre lines plus ¼ and ¾ guides |

---

## 2. Dashboard

Opened by tapping the HUD or `DevMonitor.openDashboard()`. Full screen on phones, a centred sheet on tablets.

**Navigation bar** — back, screen-map button (with the number of screens), light/dark switch, clear. The large title is the selected screen; tap it to pick another screen or *All screens*.

### 2.1 Hardware

| Tile | Meaning |
|---|---|
| RAM | Memory used by the app, excluding what the monitor itself holds (noted under the value) |
| App storage | App data on disk · free space on the device |
| Image cache | Size / limit · number of images |

**FPS / RAM charts** — tap a capsule to open. Average and target line, min / max. With many samples the chart shows an average line plus a min–max band; bad points (FPS < 60 % of target, RAM > 80 % of the limit) are red dots. Drag across the chart to read a point.

### 2.2 App health (collapsible)

| Row | How it is measured |
|---|---|
| Cold start | Native process start time → first rasterized frame. Green < 2 s, orange < 4 s, red above. Not available if the monitor starts after the first frame. |
| UI freezes | A 100 ms heartbeat on the main isolate; a beat that arrives ≥ 700 ms late means the isolate was blocked (heavy synchronous work, sync I/O). Ignored while the app is in the background and while the monitor itself is busy. |
| Duplicate API calls | Same method + URL (incl. query) + body started again within 2 s. Lists the most duplicated endpoints. |
| RAM leak suspicion | RAM is sampled each time a screen is entered. ≥ 3 consecutive visits with RAM rising by ≥ 15 MB in total flags the screen. |

### 2.3 Load time

Tap **Init**, **Ready** or **Action** to filter the API list.

| Cell | Meaning |
|---|---|
| INIT | APIs called while the screen was being set up: from `onInit`, `initState`, `didChangeDependencies` or while building widgets. Wall-clock time (overlapping requests merged) · count |
| READY | APIs called after the first frame, before the user touched the screen: `onReady`, `addPostFrameCallback` |
| ACTION | APIs of the latest user action (tap / scroll / pull to refresh); `#N` = number of actions |
| Jank | Janky frames on the selected screen (all screens: the whole session) · stutter % |

Below the cells: total screen load (Init + Ready) and the visit number.

How an API is placed: Dio records the call stack at the moment the app calls `dio.get/post…` (`RequestOptions.sourceStackTrace`), including the chain of `async` callers. The monitor reads it, closest frame first:

1. a lifecycle method: `onInit` / `initState` / `didChangeDependencies` → Init, `onReady` → Ready;
2. otherwise the frame phase: called while Flutter was building a frame → Init, from a post-frame callback → Ready. At start-up the monitor learns the two exact frames of `SchedulerBinding.handleDrawFrame` that mark these phases (from a stack taken in its own callbacks), so this also works in builds made with `--obfuscate --split-debug-info`, where the stack has addresses instead of names, and whatever position the monitor's interceptor has in Dio;
3. otherwise (a Bloc event, a stream, `.then()`, a `Timer`, or after another `await`) the time of the call decides. Async work started while the screen was being built runs right after its first frame (e.g. `BlocProvider(create: (_) => MyBloc()..add(Load()))`), so the first few event-loop turns after the first frame still count as Init; later → Ready (e.g. after waiting for storage or network). These rows are marked **≈**, and the card shows how many were placed this way.

Checked with GetX-style controllers, `StatefulWidget`, Bloc / Cubit, Provider and Riverpod (tests use the real libraries).

Everything is decided when the request **starts**, so a slow Init API stays in Init. Taps are tracked separately, so APIs started after a user action are always Action.

Each API row shows its stage; the expanded row and the detail page show the call chain, e.g. `ProductsController.onInit → loadProducts → ProductRepository.fetch`.

### 2.4 API list

Filters (*All, Slow, Errors, GET, POST…*), sort (newest / oldest first) and a search field at the bottom (URL, method, status).

Requests made by a page inside a WebView are listed with the **Web** label (see README › WebView requests); their status is `—` when the browser could not report it.

Each row: method (colour), endpoint, **non-empty** params (`null`, `""`, `{}`, `[]` are hidden), status · call index (`2/3` when the same endpoint was called 3 times) · screen · size · stage (Init / Ready / Action #N), duration (orange > 1 s, red for errors), time. When the same endpoint is called several times with different params, the differing params are highlighted with the other calls' values.

Tap a row to expand it:

| Tab | Content |
|---|---|
| Timeline | Request steps with timing |
| Request | Params, body, headers; comparison table across calls to the same endpoint |
| Response | Status, headers, JSON viewer with search and jump to top/bottom |
| Headers | Request and response headers |

Footer: **Copy** (opens a sheet to choose what to copy), **cURL**, **Details** (full-page view).

---

## 3. Screen map

Opened from the map button in the dashboard.

- **Cards** — screen type icon (page / sheet / dialog), name, visits, `N APIs · slow · errors`, a thin bar with the share of OK / slow / failed APIs. The current screen has a blue dot; screens with errors have a red outline.
- **Lines** — solid with an arrow: opened; dashed: opened as a sheet/dialog; faint dotted: went back. `×N` = taken N times.
- **Tap** a card to select it (its lines are highlighted), tap again to open the *Screen logs* sheet (APIs and errors of that screen, with search).

Toolbar:

| Button | Action |
|---|---|
| Layout | Tree → Grid → Stream → Circular. All keep the same order: a screen's parent is the screen that first opened it. |
| Lines | Curved → Orthogonal → Arc |
| Recenter | Fit the whole map |
| Search | Find a screen and focus it |
| Share | Export an interactive HTML map |
| Reset | Restore the layout (undo dragged cards) and fit |
| Full screen | Open / close full screen |

Bottom: zoom − / % / + (zooms around the visible centre; double-tap zooms around the tap) and a minimap with the visible area.
